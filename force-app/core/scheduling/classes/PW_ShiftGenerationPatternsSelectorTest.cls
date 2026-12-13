/**
 * Tests for PW_ShiftGenerationPatternsSelector: each query returns what the Patterns service plans
 * shifts from, and nothing it should not.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationPatternsSelector')
private class PW_ShiftGenerationPatternsSelectorTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void readsTheRoleLocationEventAndPattern() {
        System.runAs(runner()) {
            PW_Location__c warehouse = PW_TestDataFactoryPrograms.location()
                .put('PW_Time_Zone__c', 'America/Denver')
                .insertOne();
            PW_Role__c role = PW_TestDataFactoryPrograms.role().put('PW_Location__c', warehouse.Id).insertOne();
            PW_Event__c drive = PW_TestDataFactoryEvents.event().put('PW_Program__c', role.PW_Program__c).insertOne();
            PW_Shift_Pattern__c pattern = PW_TestDataFactoryScheduling.shiftPattern()
                .put('PW_Role__c', role.Id)
                .insertOne();
            PW_ShiftGenerationPatternsSelector selector = new PW_ShiftGenerationPatternsSelector();

            Test.startTest();
            PW_Role__c found = selector.selectRole(role.Id);
            PW_Location__c location = selector.selectLocation(warehouse.Id);
            Set<Id> events = selector.selectEventIds(new Set<Id>{ drive.Id, role.Id });
            List<PW_Shift_Pattern__c> patterns = selector.selectPatterns(new Set<Id>{ pattern.Id });
            Test.stopTest();

            Assert.areEqual('America/Denver', found.PW_Location__r.PW_Time_Zone__c, 'The role location time zone');
            Assert.areEqual(role.PW_Program__c, found.PW_Program__c, 'The role program');
            Assert.areEqual('America/Denver', location.PW_Time_Zone__c, 'The location time zone');
            Assert.areEqual(new Set<Id>{ drive.Id }, events, 'Only the event is found');
            Assert.areEqual(1, patterns.size(), 'The pattern');
            Assert.areEqual(role.Id, patterns[0].PW_Role__c, 'With its role');
        }
    }

    @IsTest
    static void missingRecordsReadAsNull() {
        System.runAs(runner()) {
            PW_Location__c gone = PW_TestDataFactoryPrograms.location().insertOne();
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            delete gone;
            delete role;
            PW_ShiftGenerationPatternsSelector selector = new PW_ShiftGenerationPatternsSelector();

            Assert.isNull(selector.selectRole(role.Id), 'No role');
            Assert.isNull(selector.selectLocation(gone.Id), 'No location');
        }
    }

    @IsTest
    static void readsOnlyTheClosedDatesThatApply() {
        System.runAs(runner()) {
            PW_Location__c here = PW_TestDataFactoryPrograms.location().insertOne();
            PW_Location__c elsewhere = PW_TestDataFactoryPrograms.location().insertOne();
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            PW_Role__c otherRole = PW_TestDataFactoryPrograms.role().insertOne();
            Date day = Date.today().addDays(10);
            List<Map<SObjectField, Object>> closed = new List<Map<SObjectField, Object>>{
                closedRow('Everywhere', day, null),
                closedRow('Here', day, here.Id),
                closedRow('This program', day, role.PW_Program__c),
                closedRow('Elsewhere', day, elsewhere.Id),
                closedRow('Other program', day, otherRole.PW_Program__c),
                closedRow('Too late', day.addDays(30), null)
            };
            PW_TestDataFactoryPrograms.closedDate().insertRows(closed);
            PW_ShiftGenerationPatternsSelector selector = new PW_ShiftGenerationPatternsSelector();

            List<PW_Closed_Date__c> found = selector.selectClosedDates(
                day.addDays(-1),
                day.addDays(1),
                new Set<Id>{ here.Id, role.PW_Program__c }
            );

            Set<String> names = new Set<String>();
            for (PW_Closed_Date__c row : found) {
                names.add(row.Name);
            }
            Assert.areEqual(
                new Set<String>{ 'Everywhere', 'Here', 'This program' },
                names,
                'Only the dates that apply'
            );
        }
    }

    // A closed date for everything, or for the location or program scopeId names.
    private static Map<SObjectField, Object> closedRow(String name, Date day, Id scopeId) {
        Map<SObjectField, Object> row = new Map<SObjectField, Object>{
            PW_Closed_Date__c.Name => name,
            PW_Closed_Date__c.PW_Date__c => day
        };
        if (scopeId?.getSobjectType() == PW_Location__c.SObjectType) {
            row.put(PW_Closed_Date__c.PW_Location__c, scopeId);
        } else if (scopeId != null) {
            row.put(PW_Closed_Date__c.PW_Program__c, scopeId);
        }
        return row;
    }
}
