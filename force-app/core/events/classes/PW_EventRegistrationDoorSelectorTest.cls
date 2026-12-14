/**
 * Tests for PW_EventRegistrationDoorSelector: the door's reads, in user mode.
 */
@IsTest(testFor='ApexClass:PW_EventRegistrationDoorSelector')
private class PW_EventRegistrationDoorSelectorTest {
    @IsTest
    static void readsTicketsEventsAndPeople() {
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Event_Staff' }
        )) {
            PW_Event__c run = PW_TestDataFactoryEvents.event().withStatus('Published').insertOne();
            PW_Ticket_Type__c adult = PW_TestDataFactoryEvents.ticketType().withEvent(run.Id).insertOne();
            PW_Registration__c party = PW_TestDataFactoryEvents.registration()
                .withEvent(run.Id)
                .withPartySize(3)
                .put('PW_Ticket_Type__c', adult.Id)
                .put('PW_Check_In_Ref__c', 'PARTY003')
                .insertOne();
            PW_TestDataFactoryEvents.registration()
                .withEvent(run.Id)
                .withPartySize(2)
                .put('PW_Ticket_Type__c', adult.Id)
                .insertOne();
            PW_TestDataFactoryEvents.attendee()
                .withRegistration(party.Id)
                .put('PW_Ticket_Type__c', adult.Id)
                .insertOne();
            Contact ana = PW_TestDataFactory.contact().put('Email', 'ana.ruiz@example.org').insertOne();

            PW_EventRegistrationDoorSelector selector = new PW_EventRegistrationDoorSelector();
            Assert.areEqual(party.Id, selector.selectByTicketCode('PARTY003').Id, 'A ticket is found by its code');
            Assert.isNull(selector.selectByTicketCode('NOPE0000'), 'An unknown code finds nothing');
            Assert.areEqual(
                1,
                selector.selectEventWithTickets(run.Id, new Set<Id>{ adult.Id }).PW_Ticket_Types__r.size(),
                'The ticket type is read'
            );
            Assert.isNull(selector.selectEventWithTickets(adult.Id, new Set<Id>()), 'A wrong Id finds no event');
            Assert.areEqual(
                3,
                selector.countHeld(new Set<Id>{ adult.Id }).get(adult.Id),
                'One attendee plus a party of two hold spots'
            );
            Assert.areEqual(
                ana.Id,
                selector.selectContactByEmail('ana.ruiz@example.org').Id,
                'A person is found by email'
            );
            Assert.isNull(selector.selectContactByEmail('nobody@example.org'), 'An unknown email finds no one');
        }
    }
}
