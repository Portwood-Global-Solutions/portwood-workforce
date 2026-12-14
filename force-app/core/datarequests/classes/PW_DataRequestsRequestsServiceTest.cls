/**
 * Tests for the staff operations of the Requests part of the DataRequests service (DRQ-001,
 * score/acceptance/drq.feature): listing data requests, deciding them, and anonymizing people.
 * Staff run as an admin or a coordinator made by the factory; a coordinator decides requests a
 * second coordinator or the portal made, because Data Requests are never shared. Emails go to a
 * recording double.
 */
@IsTest(
    testFor='ApexClass:PW_DataRequestsRequestsService, ApexClass:PW_DataRequestsDecisions, ApexClass:PW_DataRequestsDecisionEmails, ApexClass:PW_DataRequestsAnonymizeSystem'
)
private class PW_DataRequestsRequestsServiceTest {
    private static final String COPY = 'Copy of My Data';
    private static final String CORRECT = 'Correct My Data';
    private static final String DELETION = 'Delete My Data';
    private static final String RECEIVED = 'Received';
    private static final String PORTAL = 'https://example.org/portal/';

    /** Records the emails the service asks for. */
    private class Outbox implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Keeps the sends.
         * @param sends the emails
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used.
         * @param asOf ignored
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    private static Outbox recordEmails() {
        Outbox box = new Outbox();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', box);
        PW_DataRequestsDecisionEmails.portalOverride = PORTAL;
        return box;
    }

    private static PW_IDataRequestsRequestsService service() {
        return PW_DataRequestsServices.requests();
    }

    private static User staff(String access) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ access });
    }

    private static User noAccess() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    // People by name, with an email and a phone.
    private static List<Contact> people(List<String> names) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (String name : names) {
            rows.add(
                new Map<SObjectField, Object>{
                    Contact.FirstName => name.substringBefore(' '),
                    Contact.LastName => name.substringAfter(' '),
                    Contact.Email => name.replace(' ', '.').toLowerCase() + '@example.org',
                    Contact.Phone => '555-0100'
                }
            );
        }
        return PW_TestDataFactory.createContacts(rows);
    }

    // Ana Ruiz, with her Lifetime Hours.
    private static Contact anaWithHours(Decimal hours) {
        return PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{
                    Contact.FirstName => 'Ana',
                    Contact.LastName => 'Ruiz',
                    Contact.Email => 'ana.ruiz@example.org',
                    Contact.PW_Lifetime_Hours__c => hours
                }
            }
        )[0];
    }

    // The same Id 201 times: one more than a call takes.
    private static List<Id> tooMany(Id recordId) {
        List<Id> many = new List<Id>();
        for (Integer i = 0; i <= 200; i++) {
            many.add(recordId);
        }
        return many;
    }

    // One request per person, of a kind and status.
    private static List<PW_Data_Request__c> requests(List<Contact> forWhom, String kind, String status) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : forWhom) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Data_Request__c.PW_Contact__c => person.Id,
                    PW_Data_Request__c.PW_Request_Type__c => kind,
                    PW_Data_Request__c.PW_Status__c => status,
                    PW_Data_Request__c.PW_Requester_Email__c => person.Email,
                    PW_Data_Request__c.PW_Due_On__c => Date.today().addDays(30)
                }
            );
        }
        return PW_TestDataFactoryOperations.dataRequest().insertRows(rows);
    }

    private static PW_DataRequestDecisionDto decision(List<Id> requestIds, String outcome, String note) {
        PW_DataRequestDecisionDto decision = new PW_DataRequestDecisionDto();
        decision.requestIds = requestIds;
        decision.outcome = outcome;
        decision.note = note;
        return decision;
    }

    private static String refusalOf(PW_DataRequestDecisionDto decision) {
        try {
            service().decideDataRequests(decision);
        } catch (PW_Exception refusal) {
            return refusal.getLabelKey();
        }
        return null;
    }

    private static PW_Data_Request__c saved(Id requestId) {
        return [
            SELECT PW_Status__c, PW_Completed_On__c, PW_Handled_By__c, PW_Notes__c, PW_Requester_Email__c
            FROM PW_Data_Request__c
            WHERE Id = :requestId
            WITH SYSTEM_MODE
        ];
    }

    private static Contact contactNow(Id contactId) {
        return [
            SELECT
                FirstName,
                LastName,
                Email,
                Phone,
                Birthdate,
                MailingCity,
                PW_Emergency_Contact_Name__c,
                PW_Emergency_Contact_Phone__c,
                PW_Anonymized_On__c,
                PW_Lifetime_Hours__c
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
        ];
    }

    private static void assertPlaceholders(Contact person, String why) {
        Assert.areEqual('Anonymized', person.FirstName, why + ': placeholder first name');
        Assert.areEqual('Person', person.LastName, why + ': placeholder last name');
        Assert.isNull(person.Email, why + ': no email');
        Assert.isNull(person.Phone, why + ': no phone');
        Assert.areEqual(Date.today(), person.PW_Anonymized_On__c?.date(), why + ': anonymized today');
    }

    // The note a request gets when signed waivers were kept: the label, or its key without one.
    private static String waiverHoldNote() {
        String label = PW_Exception.labelOrNull('PW_Error_Drq_Waiver_Hold');
        return label == null ? 'PW_Error_Drq_Waiver_Hold' : label;
    }

    @IsTest
    static void receivedRequestsListOldestFirstWithinBudget() {
        System.runAs(staff('PW_Admin')) {
            List<Contact> crew = people(new List<String>{ 'Ana Ruiz', 'Ben Cole', 'Cara Diaz' });
            PW_Data_Request__c ana = requests(new List<Contact>{ crew[0] }, DELETION, RECEIVED)[0];
            requests(new List<Contact>{ crew[1] }, COPY, RECEIVED);
            requests(new List<Contact>{ crew[2] }, COPY, 'Completed');
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            List<PW_DataRequestViewDto> views = service().listDataRequests(new List<String>{ RECEIVED });
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
            Assert.areEqual(2, views.size(), 'Ana\'s and Ben\'s, not Cara\'s');
            Assert.areEqual(ana.Id, views[0].requestId, 'Oldest first');
            Assert.areEqual('Ana Ruiz', views[0].contactName, 'With her name');
            Assert.areEqual(DELETION, views[0].kind, 'Her kind');
            Assert.areEqual(RECEIVED, views[0].status, 'Her status');
            Assert.isNotNull(views[0].requestedOn, 'When she asked');
            Assert.areEqual(Date.today().addDays(30), views[0].dueOn, 'When it is due');
            Assert.areEqual(COPY, views[1].kind, 'Then Ben\'s copy');
            Assert.isTrue(usedQueries <= 1, 'Budget is 1 SOQL; used ' + usedQueries);
            Assert.isTrue(usedCpu <= 300, 'Budget is 300 ms CPU; used ' + usedCpu);
        }
    }

    @IsTest
    static void listingNeedsDataRequestAccessAndKnownStatuses() {
        List<Contact> crew = people(new List<String>{ 'Ana Ruiz', 'Ben Cole' });
        requests(crew, COPY, RECEIVED);
        System.runAs(noAccess()) {
            Test.startTest();
            try {
                service().listDataRequests(new List<String>{ RECEIVED });
                Assert.fail('No data requests without access');
            } catch (PW_Exception refusal) {
                Assert.areEqual('PW_Error_Not_Authorized', refusal.getLabelKey(), 'Not authorized');
            }
            Test.stopTest();
        }
        System.runAs(staff('PW_Admin')) {
            try {
                service().listDataRequests(new List<String>{ 'Sold' });
                Assert.fail('An unknown status is refused');
            } catch (PW_Exception refusal) {
                Assert.areEqual('PW_Error_Validation', refusal.getLabelKey(), 'Validation');
            }
            Assert.areEqual(2, service().listDataRequests(null).size(), 'No statuses means every status');
        }
    }

    @IsTest
    static void twoHundredRequestsListInOneCallWithinBudget() {
        System.runAs(staff('PW_Admin')) {
            requests(PW_TestDataFactory.createContacts(200), COPY, RECEIVED);
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            List<PW_DataRequestViewDto> views = service().listDataRequests(new List<String>{ RECEIVED });
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
            Assert.areEqual(200, views.size(), 'Every request');
            Assert.isTrue(usedQueries <= 1, 'Budget is 1 SOQL; used ' + usedQueries);
            Assert.isTrue(usedCpu <= 300, 'Budget is 300 ms CPU; used ' + usedCpu);
        }
    }

    @IsTest
    static void approvingADeletionAnonymizesAndDecliningKeepsThePerson() {
        User admin = staff('PW_Admin');
        System.runAs(admin) {
            List<Contact> pair = new List<Contact>{ anaWithHours(12.5), people(new List<String>{ 'Ben Cole' })[0] };
            List<PW_Data_Request__c> asks = requests(pair, DELETION, RECEIVED);
            PW_Portal_Session__c session = PW_TestDataFactoryPlatform.portalSession()
                .withContact(pair[0].Id)
                .insertOne();
            Outbox box = recordEmails();
            Test.startTest();
            List<PW_RecordResultDto> approved = service()
                .decideDataRequests(decision(new List<Id>{ asks[0].Id }, 'Approved', null));
            List<PW_RecordResultDto> declined = service()
                .decideDataRequests(decision(new List<Id>{ asks[1].Id }, 'Declined', 'Still on an open placement'));
            Test.stopTest();
            Assert.isTrue(approved[0].success, 'Ana\'s request is approved');
            Assert.isNull(approved[0].errorKey, 'With nothing to add');
            Assert.isTrue(declined[0].success, 'Ben\'s request is declined');
            PW_Data_Request__c anaRequest = saved(asks[0].Id);
            Assert.areEqual('Completed', anaRequest.PW_Status__c, 'Ana\'s request is Completed');
            Assert.areEqual(Date.today(), anaRequest.PW_Completed_On__c, 'Today');
            Assert.areEqual(admin.Id, anaRequest.PW_Handled_By__c, 'By the admin');
            Assert.isNull(anaRequest.PW_Requester_Email__c, 'Her address is gone from the request too');
            Contact ana = contactNow(pair[0].Id);
            assertPlaceholders(ana, 'Ana');
            Assert.isTrue(ana.PW_Lifetime_Hours__c == 12.5, 'Her hours stay');
            Assert.isTrue(
                [SELECT PW_Revoked__c FROM PW_Portal_Session__c WHERE Id = :session.Id WITH SYSTEM_MODE].PW_Revoked__c,
                'Her session is revoked'
            );
            PW_Data_Request__c benRequest = saved(asks[1].Id);
            Assert.areEqual('Declined', benRequest.PW_Status__c, 'Ben\'s request is Declined');
            Assert.isTrue(benRequest.PW_Notes__c.contains('Still on an open placement'), 'With the note');
            Assert.areEqual('Ben', contactNow(pair[1].Id).FirstName, 'Ben is unchanged');
            Assert.areEqual(1, box.sent.size(), 'Only Ben is emailed; Ana\'s address is gone');
            Assert.areEqual('PW_Data_Request_Declined', box.sent[0].templateKey, 'Declined');
            Assert.areEqual(pair[1].Id, box.sent[0].contactId, 'To Ben');
            Assert.areEqual('Still on an open placement', box.sent[0].mergeValues.get('note'), 'With the note');
        }
    }

    @IsTest
    static void aDecisionThatFailsACheckChangesNothing() {
        System.runAs(staff('PW_Admin')) {
            List<PW_Data_Request__c> asks = requests(people(new List<String>{ 'Ben Cole' }), DELETION, RECEIVED);
            List<Id> many = tooMany(asks[0].Id);
            Test.startTest();
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(decision(new List<Id>{ asks[0].Id }, 'Declined', '  ')),
                'Declining needs a note'
            );
            Assert.areEqual('PW_Error_Too_Many', refusalOf(decision(many, 'Approved', null)), 'At most 200');
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(decision(new List<Id>{ asks[0].Id }, 'Maybe', null)),
                'Approved or Declined only'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(decision(new List<Id>{ asks[0].Id }, 'Declined', 'x'.repeat(1001))),
                'A note fits 1000 characters'
            );
            Assert.areEqual('PW_Error_Validation', refusalOf(null), 'No decision');
            Test.stopTest();
            Assert.areEqual(RECEIVED, saved(asks[0].Id).PW_Status__c, 'Ben\'s request is still Received');
        }
    }

    @IsTest
    static void approvingACopyOrACorrectionCompletesItAndTellsThePerson() {
        User admin = staff('PW_Admin');
        System.runAs(admin) {
            List<Contact> pair = people(new List<String>{ 'Ana Ruiz', 'Ben Cole' });
            PW_Data_Request__c copyAsk = requests(new List<Contact>{ pair[0] }, COPY, RECEIVED)[0];
            PW_Data_Request__c fix = requests(new List<Contact>{ pair[1] }, CORRECT, 'In Progress')[0];
            Outbox box = recordEmails();
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .decideDataRequests(decision(new List<Id>{ copyAsk.Id, fix.Id }, 'Approved', null));
            Test.stopTest();
            Assert.isTrue(results[0].success, 'The copy is approved');
            Assert.isTrue(results[1].success, 'The correction is approved');
            for (Id requestId : new List<Id>{ copyAsk.Id, fix.Id }) {
                PW_Data_Request__c done = saved(requestId);
                Assert.areEqual('Completed', done.PW_Status__c, 'Completed');
                Assert.areEqual(Date.today(), done.PW_Completed_On__c, 'Today');
                Assert.areEqual(admin.Id, done.PW_Handled_By__c, 'By the admin');
            }
            Map<String, PW_TemplatedSendDto> byTemplate = new Map<String, PW_TemplatedSendDto>();
            for (PW_TemplatedSendDto email : box.sent) {
                byTemplate.put(email.templateKey, email);
            }
            Assert.areEqual(2, box.sent.size(), 'Two emails');
            Assert.areEqual(pair[0].Id, byTemplate.get('PW_Data_Ready').contactId, 'Ana hears her data is ready');
            Assert.areEqual(
                PORTAL + '#/my-data',
                byTemplate.get('PW_Data_Ready').mergeValues.get('myDataLink'),
                'With the way to My data, and no data'
            );
            Assert.areEqual(pair[1].Id, byTemplate.get('PW_Data_Corrected').contactId, 'Ben hears the fix is made');
            Assert.areEqual(
                PORTAL + '#/profile',
                byTemplate.get('PW_Data_Corrected').mergeValues.get('profileLink'),
                'With the way to his profile'
            );
        }
    }

    @IsTest
    static void linkEmailsWaitForThePortalAddressButDecisionsAreSaved() {
        System.runAs(staff('PW_Admin')) {
            PW_Data_Request__c copyAsk = requests(people(new List<String>{ 'Ana Ruiz' }), COPY, RECEIVED)[0];
            Outbox box = recordEmails();
            PW_DataRequestsDecisionEmails.portalOverride = '';
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .decideDataRequests(decision(new List<Id>{ copyAsk.Id }, 'Approved', null));
            Test.stopTest();
            Assert.isTrue(results[0].success, 'Approved');
            Assert.areEqual('Completed', saved(copyAsk.Id).PW_Status__c, 'Completed');
            Assert.isTrue(box.sent.isEmpty(), 'With no portal address the link cannot work, so nothing is sent');
        }
    }

    @IsTest
    static void aDeletionKeepsSignedWaiversOnHoldAndSaysSo() {
        System.runAs(staff('PW_Admin')) {
            Contact ana = people(new List<String>{ 'Ana Ruiz' })[0];
            PW_Data_Request__c ask = requests(new List<Contact>{ ana }, DELETION, RECEIVED)[0];
            Datetime signedOn = Datetime.newInstance(Date.today().addDays(-30), Time.newInstance(9, 0, 0, 0));
            PW_Waiver_Acceptance__c waiver = PW_TestDataFactoryCompliance.waiverAcceptance()
                .withContact(ana.Id)
                .withStatus('Valid')
                .withExpiresOn(Date.today().addDays(335))
                .put('PW_Typed_Name__c', 'Ana Ruiz')
                .put('PW_Accepted_On__c', signedOn)
                .put('PW_Text_Digest__c', 'd'.repeat(64))
                .insertOne();
            Outbox box = recordEmails();
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .decideDataRequests(decision(new List<Id>{ ask.Id }, 'Approved', null));
            Test.stopTest();
            Assert.isTrue(results[0].success, 'The request is approved');
            Assert.areEqual('PW_Error_Drq_Waiver_Hold', results[0].errorKey, 'And says the waivers were kept');
            assertPlaceholders(contactNow(ana.Id), 'Ana');
            PW_Waiver_Acceptance__c kept = [
                SELECT PW_Typed_Name__c, PW_Accepted_On__c, PW_Text_Digest__c
                FROM PW_Waiver_Acceptance__c
                WHERE Id = :waiver.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Ana Ruiz', kept.PW_Typed_Name__c, 'The signed name is kept');
            Assert.areEqual(signedOn, kept.PW_Accepted_On__c, 'And when she signed');
            Assert.areEqual('d'.repeat(64), kept.PW_Text_Digest__c, 'And the text hash');
            PW_Data_Request__c done = saved(ask.Id);
            Assert.areEqual('Completed', done.PW_Status__c, 'Completed');
            Assert.isTrue(done.PW_Notes__c.contains(waiverHoldNote()), 'With a note that signed waivers were kept');
            Assert.isTrue(box.sent.isEmpty(), 'No email after a deletion');
        }
    }

    @IsTest
    static void aCoordinatorDecidesRequestsTheyDoNotOwn() {
        User coordinator = staff('PW_Coordinator');
        User otherCoordinator = staff('PW_Coordinator');
        List<Contact> pair = people(new List<String>{ 'Ana Ruiz', 'Ben Cole' });
        PW_Data_Request__c fromPortal = requests(new List<Contact>{ pair[0] }, DELETION, RECEIVED)[0];
        PW_Data_Request__c fromColleague;
        System.runAs(otherCoordinator) {
            fromColleague = requests(new List<Contact>{ pair[1] }, COPY, RECEIVED)[0];
        }
        List<PW_RecordResultDto> results;
        System.runAs(coordinator) {
            recordEmails();
            Test.startTest();
            results = service()
                .decideDataRequests(decision(new List<Id>{ fromPortal.Id, fromColleague.Id }, 'Approved', null));
            Test.stopTest();
        }
        Assert.isTrue(results[0].success, 'The request made in the portal is decided');
        Assert.isTrue(results[1].success, 'So is the one a colleague owns');
        Assert.areEqual(coordinator.Id, saved(fromColleague.Id).PW_Handled_By__c, 'Handled by the coordinator');
        Assert.areEqual('Anonymized', contactNow(pair[0].Id).FirstName, 'Ana is anonymized');
        PW_DataRequestDecisionDto decline = decision(new List<Id>{ fromColleague.Id }, 'Declined', 'No');
        System.runAs(staff('PW_Safety_Officer')) {
            Assert.areEqual(
                'PW_Error_Not_Authorized',
                refusalOf(decline),
                'A safety officer may read data requests but not decide them'
            );
        }
        System.runAs(noAccess()) {
            Assert.areEqual('PW_Error_Not_Authorized', refusalOf(decline), 'Nor may a user without access');
        }
    }

    @IsTest
    static void unknownOrFinishedRequestsFailOnlyTheirOwnRow() {
        System.runAs(staff('PW_Admin')) {
            List<Contact> pair = people(new List<String>{ 'Ana Ruiz', 'Ben Cole' });
            PW_Data_Request__c done = requests(new List<Contact>{ pair[0] }, COPY, 'Completed')[0];
            PW_Data_Request__c open = requests(new List<Contact>{ pair[1] }, COPY, RECEIVED)[0];
            recordEmails();
            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .decideDataRequests(decision(new List<Id>{ done.Id, pair[0].Id, open.Id }, 'Approved', null));
            Test.stopTest();
            Assert.areEqual('PW_Error_Validation', results[0].errorKey, 'A finished request is not decided again');
            Assert.areEqual('PW_Error_Not_Found', results[1].errorKey, 'An Id that is not a request is not found');
            Assert.isTrue(results[2].success, 'The open request is approved');
        }
    }
}
