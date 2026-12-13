/**
 * Tests for the staff side of PW_ScreeningReferencesService (Screening.requestReferences, SCR-002)
 * and the emails it queues (PW_ScreeningReferenceEmails). The coordinator makes the people, the
 * plan, and the screening steps while running as themselves, so they own them. Emails go to a
 * recording double, and the portal has a fixed address.
 */
@IsTest(testFor='ApexClass:PW_ScreeningReferencesService, ApexClass:PW_ScreeningReferenceEmails')
private class PW_ScreeningReferencesServiceTest {
    private static final String PORTAL = 'https://portal.example.org/volunteer/';
    private static final String FORM_LINK_START = 'https://portal.example.org/volunteer/#/reference/';

    /** Keeps every email the service hands to Messaging. */
    private class Mailbox implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> letters = new List<PW_TemplatedSendDto>();

        /**
         * Keeps the emails.
         * @param sends the emails
         * @return an empty list
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            letters.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used here.
         * @param asOf ignored
         * @return always 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    private static Mailbox mailbox() {
        Mailbox box = new Mailbox();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', box);
        PW_ScreeningReferenceEmails.portalOverride = PORTAL;
        return box;
    }

    private static User staff(String access) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ access });
    }

    // People on "Mentor Screening" with their "Two references" step in the given status.
    private static List<Contact> waitingOnReferences(Integer count, String stepStatus) {
        List<Contact> people = PW_TestDataFactory.createContacts(count);
        PW_Screening_Plan__c plan = PW_TestDataFactoryScreening.screeningPlan()
            .put('Name', 'Mentor Screening')
            .insertOne();
        PW_Screening_Step__c step = PW_TestDataFactoryScreening.screeningStep()
            .withScreeningPlan(plan.Id)
            .put('Name', 'Two references')
            .put('PW_Step_Type__c', 'Reference')
            .put('PW_References_Needed__c', 2)
            .insertOne();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Volunteer_Screening__c.PW_Contact__c => person.Id,
                    PW_Volunteer_Screening__c.PW_Screening_Step__c => step.Id,
                    PW_Volunteer_Screening__c.PW_Status__c => stepStatus
                }
            );
        }
        PW_TestDataFactoryScreening.volunteerScreening().insertRows(rows);
        return people;
    }

    private static PW_ReferenceRequestDto ask(Id contactId, String refereeName, String refereeEmail) {
        PW_ReferenceRequestDto request = new PW_ReferenceRequestDto();
        request.contactId = contactId;
        request.refereeName = refereeName;
        request.refereeEmail = refereeEmail;
        return request;
    }

    private static String refusalOf(List<PW_ReferenceRequestDto> requests) {
        try {
            PW_ScreeningServices.references().requestReferences(requests);
        } catch (PW_Exception refusal) {
            return refusal.getLabelKey();
        }
        return null;
    }

    private static List<PW_Reference__c> savedReferences() {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Volunteer_Screening__c,
                PW_Referee_Name__c,
                PW_Referee_Email__c,
                PW_Status__c,
                PW_Requested_On__c,
                PW_Form_Link_Digest__c,
                PW_Link_Expires_At__c
            FROM PW_Reference__c
            WITH SYSTEM_MODE
            ORDER BY PW_Referee_Name__c
            LIMIT 1000
        ];
    }

    @IsTest
    static void emailsRefereesASingleUseLinkToTheReferenceForm() {
        System.runAs(staff('PW_Coordinator')) {
            Contact ana = waitingOnReferences(1, 'Not Started')[0];
            Id anaStep = [
                SELECT Id
                FROM PW_Volunteer_Screening__c
                WHERE PW_Contact__c = :ana.Id
                WITH SYSTEM_MODE
                LIMIT 1
            ]
            .Id;
            mailbox();

            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            List<PW_RecordResultDto> results = PW_ScreeningServices.references()
                .requestReferences(
                    new List<PW_ReferenceRequestDto>{
                        ask(ana.Id, 'Pat Lane', 'pat.lane@example.org'),
                        ask(ana.Id, 'Sam Ortiz', 'sam.ortiz@example.org')
                    }
                );
            Assert.isTrue(Limits.getQueries() - queries <= 2, 'Within 2 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() - statements <= 2, 'Within 2 DML statements');
            Assert.isTrue(Limits.getCpuTime() - cpu <= 1500, 'Within 1500 ms of CPU');
            Test.stopTest();

            Assert.areEqual(2, results.size(), 'One result per request');
            Map<Id, PW_Reference__c> byId = new Map<Id, PW_Reference__c>(savedReferences());
            Assert.areEqual(2, byId.size(), 'Ana has 2 References');
            for (PW_RecordResultDto result : results) {
                Assert.isTrue(result.success, 'Each request succeeds');
                Assert.isNull(result.errorKey, 'A success has no error');
                PW_Reference__c reference = byId.get(result.recordId);
                Assert.areEqual('Requested', reference.PW_Status__c, 'The Reference waits for its referee');
                Assert.areEqual(anaStep, reference.PW_Volunteer_Screening__c, 'It counts toward her Reference step');
                Assert.isTrue(reference.PW_Requested_On__c <= Datetime.now(), 'Requested On is now');
                Assert.isTrue(
                    reference.PW_Requested_On__c > Datetime.now().addMinutes(-5),
                    'Requested On is not in the past'
                );
                Assert.isTrue(
                    reference.PW_Link_Expires_At__c >
                    Datetime.now().addDays(PW_ScreeningReferencesSystem.linkDays() - 1),
                    'The link lasts Reference Link Lifetime (Days)'
                );
                Assert.areEqual(64, reference.PW_Form_Link_Digest__c.length(), 'Only a SHA-256 digest is kept');
            }
        }
    }

    @IsTest
    static void eachRefereeGetsALinkOnlyItsReferenceMatches() {
        System.runAs(staff('PW_Coordinator')) {
            Contact ana = waitingOnReferences(1, 'Not Started')[0];
            String anaName = [SELECT Name FROM Contact WHERE Id = :ana.Id WITH SYSTEM_MODE LIMIT 1].Name;
            Mailbox box = mailbox();

            Test.startTest();
            PW_ScreeningServices.references()
                .requestReferences(
                    new List<PW_ReferenceRequestDto>{
                        ask(ana.Id, 'Pat Lane', 'pat.lane@example.org'),
                        ask(ana.Id, 'Sam Ortiz', 'sam.ortiz@example.org')
                    }
                );
            Assert.areEqual(0, box.letters.size(), 'The emails wait for the References to save');
            Test.stopTest();

            Map<Id, PW_Reference__c> byId = new Map<Id, PW_Reference__c>(savedReferences());
            Assert.areEqual(2, box.letters.size(), 'One email per referee');
            for (PW_TemplatedSendDto letter : box.letters) {
                PW_Reference__c reference = byId.get(letter.relatedRecordId);
                Assert.areEqual('PW_Reference_Request', letter.templateKey, 'The Reference request email');
                Assert.areEqual(reference.PW_Referee_Email__c, letter.emailAddress, 'Sent to the referee address');
                Assert.isNull(letter.contactId, 'A referee is not a Contact');
                Assert.areEqual(
                    reference.PW_Referee_Name__c,
                    letter.mergeValues.get('refereeName'),
                    'Greets the referee'
                );
                Assert.areEqual(anaName, letter.mergeValues.get('volunteerName'), 'Names the volunteer');
                Assert.areEqual(
                    PW_ScreeningReferencesSystem.organizationName(),
                    letter.mergeValues.get('organizationName'),
                    'Names the organization'
                );
                Assert.isTrue(String.isNotBlank(letter.mergeValues.get('expiresOn')), 'Says when the link ends');
                String link = letter.mergeValues.get('formLink');
                Assert.isTrue(link.startsWith(FORM_LINK_START), 'The link opens the portal reference form');
                String key = link.substringAfter('#/reference/');
                Assert.isTrue(PW_Digest.isUrlValue(key), 'The key follows "#"');
                Assert.areEqual(
                    reference.PW_Form_Link_Digest__c,
                    PW_Digest.sha256Hex(key),
                    'The Reference keeps the digest of exactly this key'
                );
                Assert.isFalse(JSON.serialize(reference).contains(key), 'The key itself is never stored');
            }
        }
    }

    @IsTest
    static void aBadReferenceRequestIsRefusedAndChangesNothing() {
        System.runAs(staff('PW_Coordinator')) {
            Contact ana = waitingOnReferences(1, 'Not Started')[0];
            Mailbox box = mailbox();
            List<PW_ReferenceRequestDto> bad = new List<PW_ReferenceRequestDto>{
                ask(ana.Id, 'Pat Lane', 'not-an-email'),
                ask(ana.Id, '  ', 'pat.lane@example.org'),
                ask(ana.Id, 'Pat Lane', null),
                ask(ana.Id, 'P'.repeat(121), 'pat.lane@example.org'),
                ask(ana.Id, 'Pat Lane', 'p'.repeat(70) + '@example.org'),
                ask(null, 'Pat Lane', 'pat.lane@example.org'),
                null
            };

            Test.startTest();
            for (PW_ReferenceRequestDto request : bad) {
                Assert.areEqual(
                    'PW_Error_Validation',
                    refusalOf(
                        new List<PW_ReferenceRequestDto>{ ask(ana.Id, 'Sam Ortiz', 'sam.ortiz@example.org'), request }
                    ),
                    'A malformed request refuses the whole call: ' + JSON.serialize(request)
                );
            }
            Test.stopTest();

            Assert.areEqual(0, savedReferences().size(), 'No Reference is created');
            Assert.areEqual(0, box.letters.size(), 'No email is queued');
        }
    }

    @IsTest
    static void moreThan200ReferenceRequestsAreRefused() {
        System.runAs(staff('PW_Coordinator')) {
            Contact ana = waitingOnReferences(1, 'Not Started')[0];
            List<PW_ReferenceRequestDto> requests = new List<PW_ReferenceRequestDto>();
            for (Integer i = 0; i < PW_ScreeningReferencesService.MAX_ITEMS + 1; i++) {
                requests.add(ask(ana.Id, 'Referee ' + i, 'referee' + i + '@example.org'));
            }

            Assert.areEqual('PW_Error_Too_Many', refusalOf(requests), 'At most 200 in one call');
            Assert.areEqual(0, savedReferences().size(), 'No Reference is created');
            Assert.areEqual(
                0,
                PW_ScreeningServices.references().requestReferences(null).size(),
                'No requests, no results'
            );
        }
    }

    @IsTest
    static void aUserWithoutAPortwoodPermissionSetChangesNothing() {
        Contact ana = PW_TestDataFactory.createContacts(1)[0];
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            Mailbox box = mailbox();

            Test.startTest();
            String refusal = refusalOf(
                new List<PW_ReferenceRequestDto>{ ask(ana.Id, 'Pat Lane', 'pat.lane@example.org') }
            );
            Test.stopTest();

            Assert.areEqual('PW_Error_Not_Authorized', refusal, 'The call is refused');
            Assert.areEqual(0, box.letters.size(), 'No email is queued');
        }
        Assert.areEqual(0, savedReferences().size(), 'No Reference is created');
    }

    @IsTest
    static void sends200ReferenceRequestsInOneCall() {
        System.runAs(staff('PW_Coordinator')) {
            List<Contact> volunteers = waitingOnReferences(100, 'In Progress');
            List<PW_ReferenceRequestDto> requests = new List<PW_ReferenceRequestDto>();
            for (Contact volunteer : volunteers) {
                requests.add(ask(volunteer.Id, 'Pat Lane', 'pat.lane@example.org'));
                requests.add(ask(volunteer.Id, 'Sam Ortiz', 'sam.ortiz@example.org'));
            }
            Mailbox box = mailbox();

            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            List<PW_RecordResultDto> results = PW_ScreeningServices.references().requestReferences(requests);
            Assert.isTrue(Limits.getQueries() - queries <= 2, 'Within 2 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() - statements <= 2, 'Within 2 DML statements');
            Assert.isTrue(Limits.getCpuTime() - cpu <= 1500, 'Within 1500 ms of CPU');
            Test.stopTest();

            Set<String> digests = new Set<String>();
            for (PW_Reference__c reference : savedReferences()) {
                Assert.areEqual('Requested', reference.PW_Status__c, 'Each Reference waits for its referee');
                Assert.isNotNull(reference.PW_Volunteer_Screening__c, 'Each counts toward a Reference step');
                digests.add(reference.PW_Form_Link_Digest__c);
            }
            Assert.areEqual(200, digests.size(), '200 References, each with its own link digest');
            Assert.areEqual(200, results.size(), 'One result per request');
            Assert.areEqual(200, box.letters.size(), '200 Reference request emails are queued');
        }
    }

    @IsTest
    static void onlyTheRowForSomeoneUnseenFails() {
        System.runAs(staff('PW_Coordinator')) {
            List<Contact> people = waitingOnReferences(1, 'Passed');
            Contact cal = PW_TestDataFactory.createContacts(1)[0];
            Mailbox box = mailbox();

            Test.startTest();
            List<PW_RecordResultDto> results = PW_ScreeningServices.references()
                .requestReferences(
                    new List<PW_ReferenceRequestDto>{
                        ask(UserInfo.getUserId(), 'Pat Lane', 'pat.lane@example.org'),
                        ask(people[0].Id, 'Sam Ortiz', ' sam.ortiz@example.org '),
                        ask(cal.Id, 'Lee Park', 'lee.park@example.org')
                    }
                );
            Test.stopTest();

            Assert.isFalse(results[0].success, 'An Id that is not a person the caller can see fails');
            Assert.areEqual('PW_Error_Not_Found', results[0].errorKey, 'It is not found');
            Assert.isNull(results[0].recordId, 'Nothing is saved for it');
            Assert.isTrue(results[1].success, 'The other rows still go');
            Assert.isTrue(results[2].success, 'Someone on no plan can still have a reference');
            for (PW_Reference__c reference : savedReferences()) {
                Assert.isNull(reference.PW_Volunteer_Screening__c, 'A finished or missing step is not linked');
            }
            Assert.areEqual(
                'sam.ortiz@example.org',
                savedReferences()[1].PW_Referee_Email__c,
                'The address is trimmed'
            );
            Assert.areEqual(2, box.letters.size(), 'Emails go only for saved References');
        }
    }

    @IsTest
    static void noEmailGoesWhenThePortalHasNoAddress() {
        System.runAs(staff('PW_Coordinator')) {
            Contact ana = waitingOnReferences(1, 'Not Started')[0];
            Mailbox box = mailbox();
            PW_ScreeningReferenceEmails.portalOverride = '';

            Test.startTest();
            List<PW_RecordResultDto> results = PW_ScreeningServices.references()
                .requestReferences(new List<PW_ReferenceRequestDto>{ ask(ana.Id, 'Pat Lane', 'pat.lane@example.org') });
            Test.stopTest();

            Assert.isTrue(results[0].success, 'The Reference is still saved');
            Assert.areEqual(1, savedReferences().size(), 'One Reference');
            Assert.areEqual(0, box.letters.size(), 'A link with no portal address is never sent');
        }
    }
}
