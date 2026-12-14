/**
 * Tests for PW_ProviderSlotsOutboxService and PW_ProviderSlotsOutboxSystem: each unsent
 * Application Submitted row becomes one event and gets Sent On, within budget; sent rows and
 * Provider Request rows are skipped, and publishProviderRequests skips event rows; 200 rows from
 * one change event go out in one publish call, and a second change event publishes nothing; a
 * refused publish leaves its row unsent and logs once.
 *
 * Change Data Capture: where it is selected for the outbox in the org, its change-event trigger
 * runs inside Apex tests at Test.stopTest and at deliver, and would publish the rows first. Tests
 * that call the service themselves hold the rows with
 * PW_TriggerHandler.bypass('PW_Provider_Outbox__ChangeEvent').
 */
@IsTest(
    testFor='ApexClass:PW_ProviderSlotsOutboxService, ApexClass:PW_ProviderSlotsOutboxSystem, ApexClass:PW_ProviderOutboxChangeHandler, ApexClass:PW_ProviderSlotsRequestsSelector'
)
private class PW_ProviderSlotsOutboxServiceTest {
    private static final PW_IProviderSlotsOutboxService SERVICE = new PW_ProviderSlotsOutboxService();
    private static final String CHANGE_EVENT = 'PW_Provider_Outbox__ChangeEvent';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    // One event row per person, each about the person, with the person as Person ID.
    private static List<Id> eventRows(List<Contact> people) {
        Map<Id, Map<String, Object>> byRecord = new Map<Id, Map<String, Object>>();
        for (Contact person : people) {
            byRecord.put(person.Id, new Map<String, Object>{ PW_OutboxEvents.PERSON_ID => person.Id });
        }
        return new List<Id>(
            new Map<Id, PW_Provider_Outbox__c>(
                    PW_OutboxEvents.queueAll(PW_OutboxEvents.APPLICATION_SUBMITTED, byRecord)
                )
                .keySet()
        );
    }

    private static Map<Id, PW_Provider_Outbox__c> rows() {
        return new Map<Id, PW_Provider_Outbox__c>(
            [SELECT Id, PW_Kind__c, PW_Sent_On__c FROM PW_Provider_Outbox__c WITH SYSTEM_MODE LIMIT 1000]
        );
    }

    @IsTest
    static void eachUnsentEventRowIsPublishedOnceAndProviderRequestsAreLeft() {
        PW_TriggerHandler.bypass(CHANGE_EVENT);
        List<Contact> people = PW_TestDataFactory.createContacts(1);
        Id eventRow = eventRows(people)[0];
        PW_ProviderRequestOutbox.Request donation = PW_ProviderRequestOutbox.request('Donation', 'Test', null);
        PW_ProviderRequestOutbox.save(new List<PW_ProviderRequestOutbox.Request>{ donation });
        Id requestRow = [SELECT Id FROM PW_Provider_Outbox__c WHERE PW_Kind__c = 'Provider Request' WITH SYSTEM_MODE]
        .Id;
        List<Id> both = new List<Id>{ eventRow, requestRow };
        Integer published;
        Integer queries;
        Integer statements;
        System.runAs(runner()) {
            Test.startTest();
            published = SERVICE.publishOutboxEvents(both);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(1, published, 'One event');
        Assert.isTrue(queries <= 1, 'At most 1 query: ' + queries);
        Assert.isTrue(statements <= 2, 'At most 2 DML statements: ' + statements);
        PW_Application_Submitted__e event = PW_ProviderSlotsOutboxSystem.lastPublished[0];
        Assert.areEqual(String.valueOf(people[0].Id), event.PW_Record_Id__c, 'The application');
        Assert.areEqual(String.valueOf(people[0].Id), event.PW_Contact_Id__c, 'The person, from the details');
        Assert.isNull(event.PW_Intake_Form_Id__c, 'No form given');
        Map<Id, PW_Provider_Outbox__c> after = rows();
        Assert.isNotNull(after.get(eventRow).PW_Sent_On__c, 'Sent On set');
        Assert.isNull(after.get(requestRow).PW_Sent_On__c, 'A provider request is not this part\'s');
        Assert.areEqual(0, SERVICE.publishOutboxEvents(both), 'A sent row is never published again');
    }

    @IsTest
    static void publishProviderRequestsSkipsEventRows() {
        PW_TriggerHandler.bypass(CHANGE_EVENT);
        List<Id> eventRow = eventRows(PW_TestDataFactory.createContacts(1));
        Integer sent;
        System.runAs(runner()) {
            sent = PW_ProviderSlotsServices.requests().publishProviderRequests(eventRow);
        }
        Assert.areEqual(0, sent, 'Nothing sent');
        Assert.areEqual(0, PW_ProviderSlotsRequestsSystem.lastPublished.size(), 'No Provider Request event');
        Assert.isNull(rows().get(eventRow[0]).PW_Sent_On__c, 'Still unsent');
    }

    @IsTest
    static void twoHundredRowsFromOneChangeEventGoOutInOnePublishCall() {
        List<Contact> people = PW_TestDataFactory.createContacts(200);
        System.runAs(runner()) {
            Test.enableChangeDataCapture();
            eventRows(people);
            Test.getEventBus().deliver();
            Assert.areEqual(200, PW_ProviderSlotsOutboxSystem.lastPublished.size(), 'One publish call for all 200');
            Assert.areEqual(0, PW_ProviderSlotsRequestsSystem.lastPublished.size(), 'No Provider Request event');
            PW_ProviderSlotsOutboxSystem.lastPublished = new List<PW_Application_Submitted__e>();
            Test.getEventBus().deliver();
        }
        Assert.areEqual(0, PW_ProviderSlotsOutboxSystem.lastPublished.size(), 'The Sent On change publishes nothing');
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Provider_Outbox__c WHERE PW_Sent_On__c != NULL WITH SYSTEM_MODE],
            'All sent'
        );
    }

    @IsTest
    static void aRefusedPublishLeavesItsRowUnsentAndLogsOnce() {
        PW_TriggerHandler.bypass(CHANGE_EVENT);
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        // A Person ID longer than the event's field (18) is refused by the platform.
        PW_Provider_Outbox__c refused = PW_OutboxEvents.queueAll(
            PW_OutboxEvents.APPLICATION_SUBMITTED,
            new Map<Id, Map<String, Object>>{ people[0].Id => new Map<String, Object>{ 'personId' => 'x'.repeat(30) } }
        )[0];
        Id fine = eventRows(new List<Contact>{ people[1] })[0];
        Integer published;
        System.runAs(runner()) {
            Test.startTest();
            published = SERVICE.publishOutboxEvents(new List<Id>{ refused.Id, fine });
            Test.stopTest();
        }
        Assert.areEqual(1, published, 'Only the good row');
        Map<Id, PW_Provider_Outbox__c> after = rows();
        Assert.isNull(after.get(refused.Id).PW_Sent_On__c, 'Left unsent for the hourly retry');
        Assert.isNotNull(after.get(fine).PW_Sent_On__c, 'The good row is sent');
        Test.getEventBus().deliver();
        Assert.areEqual(
            1,
            [
                SELECT COUNT()
                FROM PW_Error_Log__c
                WHERE PW_Source__c = 'PW_ProviderSlotsOutboxSystem' AND PW_Severity__c = :PW_ErrorLog.SEVERITY_ERROR
                WITH SYSTEM_MODE
            ],
            'Logged once'
        );
    }

    @IsTest
    static void refusesMoreThan200AndAnswersZeroForNone() {
        String refused;
        List<Integer> none = new List<Integer>();
        System.runAs(runner()) {
            try {
                SERVICE.publishOutboxEvents(new Id[201]);
            } catch (PW_Exception error) {
                refused = error.getLabelKey();
            }
            none.add(SERVICE.publishOutboxEvents(null));
            none.add(SERVICE.publishOutboxEvents(new List<Id>()));
        }
        Assert.areEqual('PW_Error_Too_Many', refused, 'More than 200');
        Assert.areEqual(new List<Integer>{ 0, 0 }, none, 'None given, or an empty list, publishes nothing');
        Assert.isInstanceOfType(PW_ProviderSlotsServices.outbox(), PW_ProviderSlotsOutboxService.class, 'Registered');
    }

    @IsTest
    static void theGeneratedStubSaysItIsNotBuilt() {
        String refused;
        System.runAs(runner()) {
            try {
                new PW_ProviderSlotsOutboxServiceStub().publishOutboxEvents(new List<Id>());
            } catch (PW_Exception error) {
                refused = error.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Not_Implemented', refused, 'Callers get a plain error before the part is built');
    }
}
