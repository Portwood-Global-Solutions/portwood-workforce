/**
 * Tests for PW_SwapsSwapsSelector (card SWP-001): the staff reads run in user mode and come back in
 * shift order.
 */
@IsTest(testFor='ApexClass:PW_SwapsSwapsSelector')
private class PW_SwapsSwapsSelectorTest {
    private static List<PW_Shift_Swap__c> swaps(List<String> statuses) {
        List<Contact> people = PW_TestDataFactory.createContacts(statuses.size());
        List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < statuses.size(); i++) {
            Datetime startsAt = Datetime.now().addDays(statuses.size() - i);
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .withStart(startsAt)
                .withEnd(startsAt.addHours(2))
                .insertOne();
            bookings.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shift.Id,
                    PW_Assignment__c.PW_Contact__c => people[i].Id
                }
            );
        }
        List<PW_Assignment__c> booked = PW_TestDataFactoryScheduling.assignment().insertRows(bookings);
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < statuses.size(); i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Shift_Swap__c.PW_Offered_Booking__c => booked[i].Id,
                    PW_Shift_Swap__c.PW_Status__c => statuses[i],
                    PW_Shift_Swap__c.PW_Claimant__c => people[0].Id
                }
            );
        }
        return PW_TestDataFactoryScheduling.shiftSwap().insertRows(rows);
    }

    @IsTest
    static void claimedReadsOnlyClaimedSwapsSoonestFirst() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            List<PW_Shift_Swap__c> saved = swaps(new List<String>{ 'Claimed', 'Offered', 'Claimed' });

            Test.startTest();
            List<PW_Shift_Swap__c> found = new PW_SwapsSwapsSelector().claimed();
            Test.stopTest();

            Assert.areEqual(2, found.size(), 'only the claimed swaps');
            Assert.areEqual(saved[2].Id, found[0].Id, 'the sooner shift comes first');
            Assert.isNotNull(found[0].PW_Offered_Booking__r.PW_Shift__r.PW_Start__c, 'with the shift time');
            Assert.isNotNull(found[0].PW_Claimant__r.Name, 'and who claimed it');
        }
    }

    @IsTest
    static void byIdReadsTheSwapsAsked() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            List<PW_Shift_Swap__c> saved = swaps(new List<String>{ 'Offered', 'Withdrawn' });

            Test.startTest();
            List<PW_Shift_Swap__c> found = new PW_SwapsSwapsSelector().byId(new Set<Id>{ saved[1].Id });
            Test.stopTest();

            Assert.areEqual(1, found.size(), 'one swap');
            Assert.areEqual('Withdrawn', found[0].PW_Status__c, 'the one asked for');
        }
    }

    @IsTest
    static void aUserWithoutAccessReadsNothing() {
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(new User(Id = UserInfo.getUserId())) {
            swaps(new List<String>{ 'Claimed' });
        }
        Integer seen = 0;
        Boolean refused = false;

        System.runAs(outsider) {
            try {
                seen = new PW_SwapsSwapsSelector().claimed().size();
            } catch (QueryException error) {
                refused = true;
            }
        }

        Assert.areEqual(0, seen, 'no swaps are read');
        Assert.isTrue(refused, 'user mode refuses the read');
    }
}
