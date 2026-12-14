/**
 * Tests for PW_EventRegistrationSetupSelector: filters, children, and the user-mode lookups.
 */
@IsTest(testFor='ApexClass:PW_EventRegistrationSetupSelector')
private class PW_EventRegistrationSetupSelectorTest {
    @IsTest
    static void filtersEventsByTimeStatusAndProgram() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Datetime start = Datetime.now().addDays(5);
            PW_Event__c kept = PW_TestDataFactoryEvents.event()
                .withStart(start)
                .withEnd(start.addHours(2))
                .withStatus('Published')
                .insertOne();
            PW_TestDataFactoryEvents.event().withStart(start).withEnd(start.addHours(2)).insertOne();
            PW_TestDataFactoryEvents.ticketType().withEvent(kept.Id).insertOne();
            PW_TestDataFactoryEvents.registration().withEvent(kept.Id).withStatus('Cancelled').insertOne();
            PW_TestDataFactoryEvents.registration().withEvent(kept.Id).withStatus('Waitlisted').insertOne();
            PW_EventRegistrationSetupSelector selector = new PW_EventRegistrationSetupSelector();

            PW_EventQueryDto query = new PW_EventQueryDto();
            query.statuses = new List<String>{ 'Published' };
            query.programIds = new List<Id>{ kept.PW_Program__c };
            List<PW_Event__c> rows = selector.selectStartingBetween(start.addDays(-1), start.addDays(1), query);
            Assert.areEqual(1, rows.size(), 'Only the published event in the program');
            Assert.areEqual(1, rows[0].PW_Ticket_Types__r.size(), 'Ticket types come along');
            Assert.areEqual(1, rows[0].PW_Registrations__r.size(), 'Only counted registrations come along');
            Assert.areEqual(
                2,
                selector.selectStartingBetween(start.addDays(-1), start.addDays(1), new PW_EventQueryDto()).size(),
                'Empty filters match all'
            );
            Assert.areEqual(
                0,
                selector.selectStartingBetween(start.addDays(1), start.addDays(2), new PW_EventQueryDto()).size(),
                'The window applies'
            );
            Assert.areEqual(1, selector.selectWithChildren(new Set<Id>{ kept.Id }).size(), 'Found by Id');
        }
    }

    @IsTest
    static void lookupsAnswerNothingForUnknownRecords() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
            PW_EventRegistrationSetupSelector selector = new PW_EventRegistrationSetupSelector();
            Assert.isTrue(selector.programVisible(program.Id), 'A program is visible to its owner');
            Assert.isNull(selector.selectLocation(program.Id), 'No location with that Id');
            Assert.isNull(selector.selectLocation(null), 'No location without an Id');
        }
    }
}
