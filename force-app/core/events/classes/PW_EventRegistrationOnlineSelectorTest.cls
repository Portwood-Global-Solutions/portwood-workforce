/**
 * Tests for PW_EventRegistrationOnlineSelector: user-mode reads of published events and the
 * registrations that hold a spot or wait in line.
 */
@IsTest(testFor='ApexClass:PW_EventRegistrationOnlineSelector')
private class PW_EventRegistrationOnlineSelectorTest {
    @IsTest
    static void readsPublishedEventsAndLiveRegistrations() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_Event__c run = PW_TestDataFactoryEvents.event().withStatus('Published').insertOne();
            PW_Event__c draft = PW_TestDataFactoryEvents.event().withStatus('Draft').insertOne();
            PW_TestDataFactoryEvents.registration().withEvent(run.Id).withStatus('Registered').insertOne();
            PW_TestDataFactoryEvents.registration()
                .withEvent(run.Id)
                .withStatus('Waitlisted')
                .put('PW_Waitlist_Position__c', 1)
                .insertOne();
            PW_TestDataFactoryEvents.registration().withEvent(run.Id).withStatus('Cancelled').insertOne();
            PW_EventRegistrationOnlineSelector selector = new PW_EventRegistrationOnlineSelector();
            List<PW_Event__c> events = selector.selectPublishedEvents(new Set<Id>{ run.Id, draft.Id });
            Assert.areEqual(1, events.size(), 'Only the published event is read');
            List<PW_Registration__c> live = selector.selectLiveRegistrations(new Set<Id>{ run.Id });
            Assert.areEqual(2, live.size(), 'Cancelled registrations are left out');
            Assert.areEqual(
                'Registered',
                live[1].PW_Status__c,
                'Waitlist places come first in line order, then the rest'
            );
        }
    }

    @IsTest
    static void aUserWithNoAccessCannotRead() {
        PW_Event__c run = PW_TestDataFactoryEvents.event().withStatus('Published').insertOne();
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            try {
                new PW_EventRegistrationOnlineSelector().selectPublishedEvents(new Set<Id>{ run.Id });
                Assert.fail('A user with no Event access is refused');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'User mode refuses the read');
            }
        }
    }
}
