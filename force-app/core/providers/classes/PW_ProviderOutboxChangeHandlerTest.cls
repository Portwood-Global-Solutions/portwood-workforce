/**
 * Tests for PW_ProviderOutboxChangeTrigger and PW_ProviderOutboxChangeHandler: a saved request is
 * sent from its change event, a retried one is sent when the hourly retry touches it, other updates
 * send nothing, an overflow event sweeps every unsent row, and more than 200 go out in groups.
 */
@IsTest(testFor='ApexClass:PW_ProviderOutboxChangeHandler, ApexTrigger:PW_ProviderOutboxChangeTrigger')
private class PW_ProviderOutboxChangeHandlerTest {
    private static final String CHANGE_EVENT = 'PW_Provider_Outbox__ChangeEvent';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static List<PW_Provider_Outbox__c> requests() {
        return [
            SELECT Id, PW_Sent_On__c, PW_Attempts__c
            FROM PW_Provider_Outbox__c
            WITH SYSTEM_MODE
            ORDER BY Name
            LIMIT 1000
        ];
    }

    private static void saveTests(Integer count) {
        List<PW_ProviderRequestOutbox.Request> built = new List<PW_ProviderRequestOutbox.Request>();
        for (Integer i = 0; i < count; i++) {
            built.add(PW_ProviderRequestOutbox.request('Donation', 'Test', null));
        }
        PW_ProviderRequestOutbox.save(built);
    }

    private static PW_Provider_Outbox__ChangeEvent change(String changeType, Id requestId, String changedField) {
        EventBus.ChangeEventHeader header = new EventBus.ChangeEventHeader();
        header.changeType = changeType;
        header.recordIds = requestId == null ? new List<String>() : new List<String>{ requestId };
        header.changedFields = changedField == null ? new List<String>() : new List<String>{ changedField };
        return new PW_Provider_Outbox__ChangeEvent(ChangeEventHeader = header);
    }

    @IsTest
    static void aSavedRequestIsSentFromItsChangeEvent() {
        System.runAs(runner()) {
            Test.enableChangeDataCapture();
            saveTests(1);
            Test.getEventBus().deliver();
            Assert.isNotNull(requests()[0].PW_Sent_On__c, 'Sent');
            Assert.areEqual(1, PW_ProviderSlotsRequestsSystem.lastPublished.size(), 'One event');
            Test.getEventBus().deliver();
            Assert.areEqual(1, requests().size(), 'The update that marks it sent wakes nothing');
        }
    }

    @IsTest
    static void onlyARetryWakesAnUnsentRequest() {
        System.runAs(runner()) {
            Test.enableChangeDataCapture();
            PW_TriggerHandler.bypass(CHANGE_EVENT);
            saveTests(1);
            Test.getEventBus().deliver();
            PW_TriggerHandler.clearBypass(CHANGE_EVENT);
            PW_Provider_Outbox__c missed = requests()[0];
            Assert.isNull(missed.PW_Sent_On__c, 'Missed while the handler was off');

            PW_Provider_Outbox__ChangeEvent other = change('UPDATE', missed.Id, 'PW_Payload_Json__c');
            Integer sentNow = new PW_ProviderOutboxChangeHandler()
                .handle(new List<PW_Provider_Outbox__ChangeEvent>{ other });
            Assert.areEqual(0, sentNow, 'Another change sends nothing');
            Assert.isNull(requests()[0].PW_Sent_On__c, 'Still unsent');

            Test.setCreatedDate(missed.Id, Datetime.now().addMinutes(-20));
            Assert.areEqual(1, new PW_ProviderSlotsRequestsService().retryProviderRequests(15), 'The retry wakes it');
            Test.getEventBus().deliver();
            PW_Provider_Outbox__c sent = requests()[0];
            Assert.areEqual(1, sent.PW_Attempts__c, 'One attempt');
            Assert.isNotNull(sent.PW_Sent_On__c, 'Sent from the retry');
        }
    }

    @IsTest
    static void moreThan200GoOutInGroups() {
        System.runAs(runner()) {
            Test.enableChangeDataCapture();
            saveTests(250);
            Test.getEventBus().deliver();
            Integer unsent = 0;
            for (PW_Provider_Outbox__c request : requests()) {
                unsent += request.PW_Sent_On__c == null ? 1 : 0;
            }
            Assert.areEqual(0, unsent, 'All 250 sent');
        }
    }

    @IsTest
    static void anOverflowEventSweepsEveryUnsentRequest() {
        System.runAs(runner()) {
            saveTests(3);
            PW_Provider_Outbox__ChangeEvent overflow = change('GAP_OVERFLOW', null, null);
            Integer sent = new PW_ProviderOutboxChangeHandler()
                .handle(new List<PW_Provider_Outbox__ChangeEvent>{ overflow });
            Assert.areEqual(3, sent, 'Every unsent request is swept');
        }
    }

    @IsTest
    static void aGapEventTriesTheRowsItNames() {
        System.runAs(runner()) {
            saveTests(2);
            List<PW_Provider_Outbox__c> saved = requests();
            PW_Provider_Outbox__ChangeEvent gap = change('GAP_UPDATE', saved[0].Id, null);
            Assert.areEqual(
                1,
                new PW_ProviderOutboxChangeHandler().handle(new List<PW_Provider_Outbox__ChangeEvent>{ gap }),
                'Only the named row'
            );
            Assert.isNull(requests()[1].PW_Sent_On__c, 'The other waits');
        }
    }
}
