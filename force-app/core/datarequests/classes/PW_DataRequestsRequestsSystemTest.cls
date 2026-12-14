/**
 * Tests for the portal operations of the Requests part of the DataRequests service (DRQ-001,
 * score/acceptance/drq.feature): a signed-in volunteer filing a data request
 * (requestMyDataAction) and downloading their data (downloadMyData). Both run as a user with no
 * Portwood access, as the site guest user does, with an identity made the way the resolver makes
 * one. Emails go to a recording double.
 */
@IsTest(
    testFor='ApexClass:PW_DataRequestsRequestsSystem, ApexClass:PW_DataRequestsMyDataSystem, ApexClass:PW_DataRequestsRequestsService'
)
private class PW_DataRequestsRequestsSystemTest {
    private static final String COPY = 'Copy of My Data';
    private static final String CORRECT = 'Correct My Data';
    private static final String DELETION = 'Delete My Data';
    private static final String STAFF_NOTE = 'Checked her photo ID at the desk';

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
        return box;
    }

    private static PW_IDataRequestsRequestsService service() {
        return PW_DataRequestsServices.requests();
    }

    private static User portalGuest() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static Contact person(String name) {
        return PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{
                    Contact.FirstName => name.substringBefore(' '),
                    Contact.LastName => name.substringAfter(' '),
                    Contact.Email => name.replace(' ', '.').toLowerCase() + '@example.org'
                }
            }
        )[0];
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static PW_DataRequestInputDto ask(String kind, String details) {
        PW_DataRequestInputDto input = new PW_DataRequestInputDto();
        input.kind = kind;
        input.details = details;
        return input;
    }

    private static String refusalOf(PW_Identity identity, PW_DataRequestInputDto input) {
        try {
            service().requestMyDataAction(identity, input);
        } catch (PW_Exception refusal) {
            return refusal.getLabelKey();
        }
        return null;
    }

    private static List<PW_Data_Request__c> requestsOf(Id contactId) {
        return [
            SELECT
                PW_Request_Type__c,
                PW_Status__c,
                PW_Requester_Email__c,
                PW_Received_On__c,
                PW_Due_On__c,
                PW_Completed_On__c,
                PW_Notes__c
            FROM PW_Data_Request__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Id
        ];
    }

    @IsTest
    static void aSignedInVolunteerAsksForDeletionWithinBudget() {
        Contact ana = person('Ana Ruiz');
        Outbox box = recordEmails();
        PW_SubmitResultDto result;
        Integer usedQueries;
        Integer usedStatements;
        Integer usedCpu;
        System.runAs(portalGuest()) {
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            result = service().requestMyDataAction(signedIn(ana.Id), ask(DELETION, null));
            usedQueries = Limits.getQueries() - queries;
            usedStatements = Limits.getDmlStatements() - statements;
            usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
        }
        List<PW_Data_Request__c> filed = requestsOf(ana.Id);
        Assert.areEqual(1, filed.size(), 'One request');
        Assert.areEqual(DELETION, filed[0].PW_Request_Type__c, 'For deletion');
        Assert.areEqual('Received', filed[0].PW_Status__c, 'Received');
        Assert.areEqual('ana.ruiz@example.org', filed[0].PW_Requester_Email__c, 'From her own email');
        Assert.areEqual(Date.today(), filed[0].PW_Received_On__c, 'Received today');
        Assert.areEqual(Date.today().addDays(30), filed[0].PW_Due_On__c, 'Due in 30 days');
        Assert.isTrue(result.accepted, 'Accepted');
        Assert.areEqual('myData.request.received', result.messageKey, 'With a message to show');
        Assert.areEqual(1, box.sent.size(), 'One email');
        Assert.areEqual('PW_Data_Request_Received', box.sent[0].templateKey, 'Request received');
        Assert.areEqual(ana.Id, box.sent[0].contactId, 'To Ana');
        Assert.areEqual(DELETION, box.sent[0].mergeValues.get('requestKind'), 'Naming what she asked for');
        Assert.isTrue(String.isNotBlank(box.sent[0].mergeValues.get('dueDate')), 'And when it is due');
        Assert.isTrue(usedQueries <= 3, 'Budget is 3 SOQL; used ' + usedQueries);
        Assert.isTrue(usedStatements <= 2, 'Budget is 2 DML; used ' + usedStatements);
        Assert.isTrue(usedCpu <= 300, 'Budget is 300 ms CPU; used ' + usedCpu);
    }

    @IsTest
    static void aCorrectionSavesWhatToFixAndNeedsDetails() {
        Contact ana = person('Ana Ruiz');
        Outbox box = recordEmails();
        System.runAs(portalGuest()) {
            Test.startTest();
            Assert.areEqual(
                'PW_Error_Drq_Details_Needed',
                refusalOf(signedIn(ana.Id), ask(CORRECT, '   ')),
                'A correction says what is wrong'
            );
            Assert.isTrue(box.sent.isEmpty(), 'Nothing is filed, so nothing is sent');
            PW_SubmitResultDto result = service()
                .requestMyDataAction(signedIn(ana.Id), ask(CORRECT, ' My last name is Ruiz-Soto '));
            Test.stopTest();
            Assert.isTrue(result.accepted, 'Accepted');
        }
        List<PW_Data_Request__c> filed = requestsOf(ana.Id);
        Assert.areEqual(1, filed.size(), 'Only the correction that says what to fix is filed');
        Assert.areEqual(CORRECT, filed[0].PW_Request_Type__c, 'For a correction');
        Assert.areEqual('Received', filed[0].PW_Status__c, 'Received');
        Assert.areEqual('My last name is Ruiz-Soto', filed[0].PW_Notes__c, 'What to fix is in Notes');
        Assert.areEqual(1, box.sent.size(), 'One email, for the request that was filed');
    }

    @IsTest
    static void oneOpenRequestOfEachKindAtATime() {
        Contact ana = person('Ana Ruiz');
        PW_TestDataFactoryOperations.dataRequest()
            .put('PW_Contact__c', ana.Id)
            .put('PW_Request_Type__c', COPY)
            .put('PW_Status__c', 'Received')
            .insertOne();
        Outbox box = recordEmails();
        System.runAs(portalGuest()) {
            Test.startTest();
            Assert.areEqual(
                'PW_Error_Drq_Already_Requested',
                refusalOf(signedIn(ana.Id), ask(COPY, null)),
                'She already asked for a copy'
            );
            Assert.isTrue(box.sent.isEmpty(), 'No email');
            Assert.isTrue(
                service().requestMyDataAction(signedIn(ana.Id), ask(DELETION, null)).accepted,
                'Another kind is fine'
            );
            Test.stopTest();
        }
        Assert.areEqual(2, requestsOf(ana.Id).size(), 'Still one copy request, and the deletion');
    }

    @IsTest
    static void aNewRequestIsAllowedOnceTheEarlierOneIsCompleted() {
        Contact ana = person('Ana Ruiz');
        PW_TestDataFactoryOperations.dataRequest()
            .put('PW_Contact__c', ana.Id)
            .put('PW_Request_Type__c', COPY)
            .put('PW_Status__c', 'Completed')
            .insertOne();
        recordEmails();
        System.runAs(portalGuest()) {
            Test.startTest();
            PW_SubmitResultDto result = service().requestMyDataAction(signedIn(ana.Id), ask(COPY, null));
            Test.stopTest();
            Assert.isTrue(result.accepted, 'Accepted');
        }
        List<PW_Data_Request__c> filed = requestsOf(ana.Id);
        Assert.areEqual(2, filed.size(), 'A new request');
        Assert.areEqual('Received', filed[1].PW_Status__c, 'The new one is Received');
    }

    @IsTest
    static void aRequestThatFailsACheckIsRefused() {
        Contact ana = person('Ana Ruiz');
        recordEmails();
        System.runAs(portalGuest()) {
            Test.startTest();
            Assert.areEqual('PW_Error_Validation', refusalOf(signedIn(ana.Id), null), 'No request');
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(signedIn(ana.Id), ask('Sell My Data', null)),
                'An unknown kind'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(signedIn(ana.Id), ask(CORRECT, 'x'.repeat(1001))),
                'Details past 1000 characters'
            );
            Test.stopTest();
        }
        Assert.areEqual(0, requestsOf(ana.Id).size(), 'Nothing is filed');
    }

    @IsTest
    static void anyCallWithoutASignedInVolunteerIsRefusedBeforeAnyQuery() {
        Contact ana = person('Ana Ruiz');
        List<PW_Identity> refused = new List<PW_Identity>{
            null,
            new PW_Identity(ana.Id, PW_Identity.MODE_KIOSK, null)
        };
        Outbox box = recordEmails();
        System.runAs(portalGuest()) {
            Test.startTest();
            for (PW_Identity identity : refused) {
                Integer queries = Limits.getQueries();
                Assert.areEqual(
                    'PW_Error_Not_Authorized',
                    refusalOf(identity, ask(DELETION, null)),
                    'No request without the self scope'
                );
                try {
                    service().downloadMyData(identity);
                    Assert.fail('No download without the self scope');
                } catch (PW_Exception refusal) {
                    Assert.areEqual('PW_Error_Not_Authorized', refusal.getLabelKey(), 'Not authorized');
                }
                Assert.areEqual(queries, Limits.getQueries(), 'Before any query');
            }
            Test.stopTest();
        }
        Assert.areEqual(0, requestsOf(ana.Id).size(), 'Nothing is filed');
        Assert.isTrue(box.sent.isEmpty(), 'No email');
    }

    // Ana: an Application with 2 answers, 3 Assignments, 2 Time Entries, 1 Registration, 1 Waiver
    // Signature, 4 Messages, and an open Copy of My Data request, with staff-only values set.
    // Ben: an Application, 2 Assignments, and 1 Time Entry.
    private static List<Contact> anaAndBenWithData() {
        Contact ana = person('Ana Ruiz');
        Contact ben = person('Ben Cole');
        Database.update(
            new Contact(
                Id = ana.Id,
                PW_Status_Reason__c = 'Talked to her about lateness',
                PW_Calendar_Feed_Digest__c = 'f'.repeat(64)
            ),
            AccessLevel.SYSTEM_MODE
        );
        PW_Application__c application = PW_TestDataFactoryIntake.application()
            .withContact(ana.Id)
            .put('PW_Decision_Note__c', STAFF_NOTE)
            .insertOne();
        PW_TestDataFactoryIntake.applicationAnswer()
            .withApplication(application.Id)
            .put('PW_Question_Text__c', 'Why do you want to help?')
            .put('PW_Answer_Text__c', 'I like working with kids')
            .insertMany(2);
        PW_TestDataFactoryScheduling.assignment().withContact(ana.Id).put('PW_Staff_Rating__c', 2).insertMany(3);
        PW_TestDataFactoryScheduling.timeEntry().withContact(ana.Id).insertMany(2);
        PW_TestDataFactoryEvents.registration()
            .withRegistrant(ana.Id)
            .put('PW_Payment_Ref__c', 'pay_ref_secret')
            .insertOne();
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .withContact(ana.Id)
            .put('PW_Typed_Name__c', 'Ana Ruiz')
            .put('PW_Text_Digest__c', 'd'.repeat(64))
            .insertOne();
        PW_TestDataFactoryEngagement.message()
            .withContact(ana.Id)
            .put('PW_Subject__c', 'See you Saturday')
            .put('PW_Error_Detail__c', 'Mailbox full')
            .insertMany(3);
        // A link digest is unique, so only one of her messages carries one.
        PW_TestDataFactoryEngagement.message()
            .withContact(ana.Id)
            .put('PW_Subject__c', 'Your sign-in link')
            .put('PW_Link_Digest__c', 'e'.repeat(64))
            .insertOne();
        PW_TestDataFactoryPlatform.portalSession()
            .withContact(ana.Id)
            .put('PW_Session_Digest__c', 'a'.repeat(64))
            .insertOne();
        PW_TestDataFactoryOperations.dataRequest()
            .put('PW_Contact__c', ana.Id)
            .put('PW_Request_Type__c', COPY)
            .put('PW_Notes__c', STAFF_NOTE)
            .insertOne();
        PW_TestDataFactoryIntake.application().withContact(ben.Id).insertOne();
        PW_TestDataFactoryScheduling.assignment().withContact(ben.Id).insertMany(2);
        PW_TestDataFactoryScheduling.timeEntry()
            .withContact(ben.Id)
            .put('PW_Description__c', 'Ben sorted cans')
            .insertOne();
        return new List<Contact>{ ana, ben };
    }

    // The file holds Ana's own answers, nothing about Ben, and no digest, session field,
    // staff-only field, or record Id.
    private static void assertOnlyHerOwnData(String content, Id anaId) {
        Assert.isTrue(content.contains('I like working with kids'), 'Her own answers are there');
        Assert.isFalse(content.contains('Ben sorted cans'), 'Nothing about Ben\'s hours');
        Assert.isFalse(content.contains('ben.cole'), 'Nor his details');
        for (
            String hidden : new List<String>{
                STAFF_NOTE,
                'Talked to her about lateness',
                'pay_ref_secret',
                'Mailbox full',
                'PW_Staff_Rating__c',
                'PW_Session_Digest__c',
                'PW_Text_Digest__c',
                'PW_Link_Digest__c',
                'PW_Calendar_Feed_Digest__c',
                'a'.repeat(64),
                'd'.repeat(64),
                'e'.repeat(64),
                'f'.repeat(64),
                String.valueOf(anaId)
            }
        ) {
            Assert.isFalse(content.contains(hidden), 'No digest, session, staff-only field, or Id: ' + hidden);
        }
    }

    @IsTest
    static void aVolunteerDownloadsEverythingHeldAboutThemAsJson() {
        List<Contact> pair = anaAndBenWithData();
        PW_MyDataFileDto file;
        Integer usedQueries;
        Integer usedStatements;
        Integer usedHeap;
        System.runAs(portalGuest()) {
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer heap = Limits.getHeapSize();
            file = service().downloadMyData(signedIn(pair[0].Id));
            usedQueries = Limits.getQueries() - queries;
            usedStatements = Limits.getDmlStatements() - statements;
            usedHeap = Limits.getHeapSize() - heap;
            Test.stopTest();
        }
        Assert.isTrue(file.fileName.endsWith('.json'), 'A JSON file name');
        Assert.areEqual('application/json', file.mimeType, 'A JSON file');
        Map<String, Object> data = (Map<String, Object>) JSON.deserializeUntyped(file.content);
        Map<String, Object> details = (Map<String, Object>) data.get('contact');
        Assert.areEqual('Ana', details.get('FirstName'), 'Her Contact details');
        Assert.areEqual('ana.ruiz@example.org', details.get('Email'), 'With her email');
        List<Object> applications = (List<Object>) data.get('applications');
        Assert.areEqual(1, applications.size(), 'Her Application');
        Assert.areEqual(
            2,
            ((List<Object>) ((Map<String, Object>) applications[0]).get('answers')).size(),
            'With its answers'
        );
        Assert.areEqual(3, ((List<Object>) data.get('assignments')).size(), 'Her 3 Assignments');
        Assert.areEqual(2, ((List<Object>) data.get('timeEntries')).size(), 'Her 2 Time Entries');
        Assert.areEqual(1, ((List<Object>) data.get('registrations')).size(), 'Her Registration');
        Assert.areEqual(1, ((List<Object>) data.get('waiverSignatures')).size(), 'Her Waiver Signature');
        Assert.areEqual(4, ((List<Object>) data.get('messages')).size(), 'Her 4 Messages');
        Assert.areEqual(1, ((List<Object>) data.get('dataRequests')).size(), 'Her data request');
        assertOnlyHerOwnData(file.content, pair[0].Id);
        Assert.areEqual(
            'Completed',
            [SELECT PW_Status__c FROM PW_Data_Request__c WHERE PW_Contact__c = :pair[0].Id WITH SYSTEM_MODE]
            .PW_Status__c,
            'Her open copy request is Completed'
        );
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion WITH SYSTEM_MODE], 'No file is stored');
        Assert.isTrue(usedQueries <= 12, 'Budget is 12 SOQL; used ' + usedQueries);
        Assert.isTrue(usedStatements <= 2, 'Budget is 2 DML; used ' + usedStatements);
        Assert.isTrue(usedHeap <= 6000 * 1024, 'Budget is 6000 KB of heap; used ' + usedHeap);
    }

    @IsTest
    static void downloadsPastTheHourlyLimitAreRefusedWithNoData() {
        Contact ana = person('Ana Ruiz');
        PW_TestDataFactoryOperations.dataRequest()
            .put('PW_Contact__c', ana.Id)
            .put('PW_Request_Type__c', COPY)
            .insertOne();
        String key = PW_DataRequestsMyDataSystem.LIMIT_PREFIX + ana.Id + ':' + PW_SourceNetwork.subject(null);
        PW_TestDataFactoryPlatform.rateLimitBucket()
            .put('PW_Bucket_Digest__c', PW_Digest.sha256Hex(key))
            .put('PW_Count__c', 999999)
            .put('PW_Window_Start__c', Datetime.now())
            .insertOne();
        PW_MyDataFileDto file;
        String refusal;
        System.runAs(portalGuest()) {
            Test.startTest();
            try {
                file = service().downloadMyData(signedIn(ana.Id));
            } catch (PW_Exception limited) {
                refusal = limited.getLabelKey();
            }
            Test.stopTest();
        }
        Assert.areEqual('PW_Error_Rate_Limited', refusal, 'Too many tries');
        Assert.isNull(file, 'No data');
        Assert.areEqual('Received', requestsOf(ana.Id)[0].PW_Status__c, 'The copy request stays open');
    }
}
