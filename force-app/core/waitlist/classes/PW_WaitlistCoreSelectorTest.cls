/**
 * Tests the waitlist's user-mode reads, and reorderWaitlist, the staff operation built only on them
 * (card WTL-001, score/acceptance/wtl.feature).
 */
@IsTest(testFor='ApexClass:PW_WaitlistCoreSelector, ApexClass:PW_WaitlistCoreService')
private class PW_WaitlistCoreSelectorTest {
    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    // Puts count new people in line, the first saved at the back.
    private static List<PW_Assignment__c> line(Id shiftId, Integer count, Boolean backwards) {
        List<Contact> people = PW_TestDataFactory.createContacts(count);
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shiftId,
                    PW_Assignment__c.PW_Contact__c => people[i].Id,
                    PW_Assignment__c.PW_Status__c => 'Waitlisted',
                    PW_Assignment__c.PW_Waitlist_Position__c => backwards ? count - i : i + 1
                }
            );
        }
        return PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    private static List<Decimal> positions(List<PW_Assignment__c> rows) {
        Map<Id, PW_Assignment__c> saved = new Map<Id, PW_Assignment__c>(
            [SELECT Id, PW_Waitlist_Position__c FROM PW_Assignment__c WHERE Id IN :rows WITH SYSTEM_MODE]
        );
        List<Decimal> answer = new List<Decimal>();
        for (PW_Assignment__c row : rows) {
            answer.add(saved.get(row.Id).PW_Waitlist_Position__c);
        }
        return answer;
    }

    private static String reorderRefusal(Id shiftId, List<Id> ordered) {
        try {
            new PW_WaitlistCoreService().reorderWaitlist(shiftId, ordered);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void readsShiftsLinesAndAssignments() {
        System.runAs(admin()) {
            PW_Shift__c food = PW_TestDataFactoryScheduling.shift().withCapacity(3).insertOne();
            PW_TestDataFactoryScheduling.assignment().withShift(food.Id).withStatus('Confirmed').insertOne();
            List<PW_Assignment__c> rows = line(food.Id, 200, true);
            PW_WaitlistCoreSelector selector = new PW_WaitlistCoreSelector();
            Test.startTest();
            List<PW_Shift__c> shifts = selector.selectShifts(new Set<Id>{ food.Id });
            List<PW_Assignment__c> ordered = selector.selectLines(new Set<Id>{ food.Id });
            List<PW_Assignment__c> found = selector.selectAssignments(new Set<Id>{ rows[0].Id });
            Assert.areEqual(3, Limits.getQueries(), 'One query each');
            Test.stopTest();
            Assert.areEqual(2, shifts[0].PW_Open_Spots__c, 'One booked of three');
            Assert.areEqual(200, ordered.size(), 'Only the waitlisted, all 200');
            Assert.areEqual(rows[199].Id, ordered[0].Id, 'Position 1 first');
            Assert.isNotNull(ordered[0].PW_Contact__r.Name, 'The name is read');
            Assert.areEqual('Waitlisted', found[0].PW_Status__c, 'Status is read');
        }
    }

    @IsTest
    static void readsNothingForAUserWithoutAccess() {
        PW_Shift__c food = PW_TestDataFactoryScheduling.shift().insertOne();
        System.runAs(PW_TestDataFactory.user().insertOne()) {
            Assert.isTrue(
                new PW_WaitlistCoreSelector().selectShifts(new Set<Id>{ food.Id }).isEmpty(),
                'An outsider sees no shift'
            );
        }
    }

    @IsTest
    static void staffPutTheLineInANewOrder() {
        System.runAs(admin()) {
            List<PW_Assignment__c> rows = line(PW_TestDataFactoryScheduling.shift().insertOne().Id, 3, false);
            Test.startTest();
            List<PW_WaitlistEntryDto> entries = new PW_WaitlistCoreService()
                .reorderWaitlist(rows[0].PW_Shift__c, new List<Id>{ rows[2].Id, rows[0].Id, rows[1].Id });
            Test.stopTest();
            Assert.areEqual(new List<Decimal>{ 2, 3, 1 }, positions(rows), 'Cara, Ana, Ben');
            Assert.areEqual(rows[2].Id, entries[0].assignmentId, 'Answer in the new order');
            Assert.areEqual(3, entries[2].position, 'Ben is third');
        }
    }

    @IsTest
    static void refusesAnOrderThatDoesNotMatchTheLine() {
        System.runAs(admin()) {
            List<PW_Assignment__c> rows = line(PW_TestDataFactoryScheduling.shift().insertOne().Id, 4, false);
            List<PW_Assignment__c> sunday = line(PW_TestDataFactoryScheduling.shift().insertOne().Id, 1, false);
            Id food = rows[0].PW_Shift__c;
            Assert.areEqual(
                'PW_Error_Wtl_Order_Mismatch',
                reorderRefusal(food, new List<Id>{ rows[2].Id, rows[0].Id, rows[1].Id }),
                'Dev was left out'
            );
            Assert.areEqual(
                'PW_Error_Wtl_Order_Mismatch',
                reorderRefusal(food, new List<Id>{ sunday[0].Id, rows[1].Id, rows[0].Id, rows[3].Id, rows[2].Id }),
                'Someone from another shift'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                reorderRefusal(food, new List<Id>{ rows[1].Id, rows[1].Id, rows[0].Id }),
                'Ben twice'
            );
            Assert.areEqual('PW_Error_Validation', reorderRefusal(null, new List<Id>{ rows[0].Id }), 'No shift');
            Assert.areEqual('PW_Error_Validation', reorderRefusal(food, null), 'No order');
            Assert.areEqual(new List<Decimal>{ 1, 2, 3, 4 }, positions(rows), 'No position changes');
        }
    }

    @IsTest
    static void reordersALineOf200() {
        System.runAs(admin()) {
            List<PW_Assignment__c> rows = line(PW_TestDataFactoryScheduling.shift().insertOne().Id, 200, false);
            List<Id> reversed = new List<Id>();
            for (Integer i = 199; i >= 0; i--) {
                reversed.add(rows[i].Id);
            }
            PW_WaitlistCoreService waitlist = new PW_WaitlistCoreService();
            Test.startTest();
            waitlist.reorderWaitlist(rows[0].PW_Shift__c, reversed);
            List<Integer> used = new List<Integer>{
                Limits.getQueries(),
                Limits.getDmlStatements(),
                Limits.getCpuTime()
            };
            Test.stopTest();
            Assert.isTrue(used[0] <= 2 && used[1] <= 1 && used[2] <= 800, 'Within 2 SOQL, 1 DML, 800 ms CPU: ' + used);
            List<Decimal> after = positions(rows);
            Assert.areEqual(200, after[0], 'First is last');
            Assert.areEqual(1, after[199], 'Last is first');
        }
    }
}
