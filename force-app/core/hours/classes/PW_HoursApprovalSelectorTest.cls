/**
 * Tests the staff queries of the Approval part of the Hours service. Every record comes from
 * PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_HoursApprovalSelector')
private class PW_HoursApprovalSelectorTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    @IsTest
    static void waitingHoursKeepToTheShiftAndTheDays() {
        System.runAs(coordinator()) {
            PW_Shift__c foodSort = PW_HoursApprovalServiceTest.shiftOn(Date.today().addDays(-2), null);
            PW_Shift__c older = PW_HoursApprovalServiceTest.shiftOn(Date.today().addDays(-20), null);
            PW_HoursApprovalServiceTest.pendingHours(foodSort.Id, PW_TestDataFactory.createContacts(2), 3);
            PW_HoursApprovalServiceTest.pendingHours(older.Id, PW_TestDataFactory.createContacts(1), 3);
            PW_TestDataFactoryScheduling.timeEntry().insertOne();
            PW_HoursQueueFilterDto oneShift = new PW_HoursQueueFilterDto();
            oneShift.shiftId = foodSort.Id;
            PW_HoursQueueFilterDto lastWeek = new PW_HoursQueueFilterDto();
            lastWeek.range = new PW_DateRangeDto();
            lastWeek.range.startDate = Date.today().addDays(-7);
            lastWeek.range.endDate = Date.today();
            PW_HoursApprovalSelector selector = new PW_HoursApprovalSelector();

            Assert.areEqual(2, selector.selectWaitingShiftHours(oneShift).size(), 'Only the shift asked');
            Assert.isTrue(selector.selectWaitingTimeEntries(oneShift).isEmpty(), 'Time Entries are on no shift');
            Assert.areEqual(2, selector.selectWaitingShiftHours(lastWeek).size(), 'Only last week\'s shift');
            Assert.areEqual(1, selector.selectWaitingTimeEntries(lastWeek).size(), 'Yesterday\'s entry');
        }
    }

    @IsTest
    static void linesToDecideAreReadById() {
        System.runAs(coordinator()) {
            PW_Shift__c foodSort = PW_HoursApprovalServiceTest.shiftOn(Date.today().addDays(-2), null);
            PW_Assignment__c hours = PW_HoursApprovalServiceTest.pendingHours(
                foodSort.Id,
                PW_TestDataFactory.createContacts(1),
                3
            )[0];
            PW_Time_Entry__c entry = PW_TestDataFactoryScheduling.timeEntry().insertOne();
            PW_HoursApprovalSelector selector = new PW_HoursApprovalSelector();

            Assert.areEqual(
                3,
                selector.selectShiftHoursToDecide(new Set<Id>{ hours.Id })[0].PW_Hours__c,
                'The shift hours are read'
            );
            Assert.areEqual(
                'Pending',
                selector.selectTimeEntriesToDecide(new Set<Id>{ entry.Id })[0].PW_Status__c,
                'The entry is read'
            );
        }
    }
}
