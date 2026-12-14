/**
 * Tests for PW_ProviderSlotsChecksService: ordering checks with their own consent first and saving
 * an Outgoing Provider Request for each (never publishing), storing provider
 * results through Correlation IDs of open requests only and for holders of the PW_Provider_Intake
 * custom permission only, the safety officer's list, and the review with its adverse-action
 * waiting period. The Slots part and Messaging are test doubles.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsChecksService, ApexClass:PW_ProviderSlotsChecksSystem')
private class PW_ProviderSlotsChecksServiceTest {
    private static final String NEEDS_REVIEW = 'Needs Review';
    private static final List<PW_TemplatedSendDto> SENT = new List<PW_TemplatedSendDto>();
    private static Boolean slotReady = true;
    private static Boolean sendsFail = false;
    /** Checks are saved as this user, so they own them: safety officers see every check but edit their own. */
    private static User owner = new User(Id = UserInfo.getUserId());
    /** The signed Authorization Form the waiting checks point at. */
    private static Id consentForm;

    private static void install(Boolean ready) {
        slotReady = ready;
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsSlotsService', new SlotsDouble());
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', new MessagingDouble());
    }

    private static User safetyOfficer() {
        owner = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Safety_Officer' });
        return owner;
    }

    // The user an adapter runs as: an admin holds the PW_Provider_Intake custom permission.
    private static User adapter() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static PW_IProviderSlotsChecksService service() {
        return new PW_ProviderSlotsChecksService();
    }

    // Checks in a later status are set up as Portwood code would save them: with the guard on.
    private static List<PW_Background_Check__c> checks(List<Map<SObjectField, Object>> rows) {
        List<PW_Background_Check__c> saved;
        PW_ProviderSlotsGuard.turnOn();
        try {
            System.runAs(owner) {
                saved = PW_TestDataFactoryProviderSlots.backgroundCheck().insertRows(rows);
            }
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
        return saved;
    }

    // A check waiting on consent for a package, with its own Authorization Form signed some days
    // ago (one form, signed once per test). When Change Data Capture is on for the outbox, its
    // change-event trigger would send saved requests at Test.stopTest(); tests that order checks
    // hold it here so the requests stay unsent.
    private static Map<SObjectField, Object> waiting(Id contactId, String packageName, Integer daysAgo) {
        consentForm = consentForm ?? PW_TestDataFactoryCompliance.waiverAcceptance().insertMany(1)[0].Id;
        PW_TriggerHandler.bypass('PW_Provider_Outbox__ChangeEvent');
        return new Map<SObjectField, Object>{
            PW_Background_Check__c.PW_Contact__c => contactId,
            PW_Background_Check__c.PW_Status__c => 'Consent Needed',
            PW_Background_Check__c.PW_Package_Name__c => packageName,
            PW_Background_Check__c.PW_Consent_Given_On__c => Datetime.now().addDays(-daysAgo),
            PW_Background_Check__c.PW_Consent_Waiver__c => consentForm
        };
    }

    private static List<PW_Background_Check__c> requested(Integer count) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Background_Check__c.PW_Status__c => 'Requested',
                    PW_Background_Check__c.PW_Request_Id__c => 'key-' + i
                }
            );
        }
        return checks(rows);
    }

    private static PW_BackgroundCheckResultDto clearResult(String key) {
        PW_BackgroundCheckResultDto result = new PW_BackgroundCheckResultDto();
        result.requestKey = key;
        result.status = 'Clear';
        result.completedOn = Date.today();
        result.expiresOn = Date.today().addYears(2);
        result.providerReference = 'DEMO-BC-0001';
        return result;
    }

    private static PW_BackgroundCheckRequestDto request(List<Id> contactIds) {
        PW_BackgroundCheckRequestDto request = new PW_BackgroundCheckRequestDto();
        request.contactIds = contactIds;
        request.packageName = 'Standard County';
        return request;
    }

    private static PW_CheckReviewDto review(Id checkId, String outcome, String note) {
        PW_CheckReviewDto review = new PW_CheckReviewDto();
        review.checkId = checkId;
        review.outcome = outcome;
        review.note = note;
        return review;
    }

    private static String refusalOf(Call call) {
        try {
            call.run();
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static Integer waitDays() {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance('Default');
        return (settings?.PW_Adverse_Wait_Days__c ?? 5).intValue();
    }

    @IsTest
    static void ordersChecksForPeopleWithConsentAndAsksTheOthersFirst() {
        install(true);
        User officer = safetyOfficer();
        List<Contact> people;
        System.runAs(officer) {
            people = PW_TestDataFactory.createContacts(2);
        }
        Contact ben = people[0];
        Contact ava = people[1];
        PW_Background_Check__c signed = checks(
            new List<Map<SObjectField, Object>>{ waiting(ben.Id, 'Standard County', 1) }
        )[0];
        List<PW_ProviderRequestResultDto> results;
        System.runAs(officer) {
            Test.startTest();
            results = service().requestBackgroundChecks(request(new List<Id>{ ben.Id, ava.Id }));
            Test.stopTest();
        }
        Assert.areEqual(2, results.size(), 'One result per person');
        PW_Background_Check__c benCheck = [
            SELECT PW_Status__c, PW_Package_Name__c, PW_Requested_On__c, PW_Request_Id__c, PW_Provider__c
            FROM PW_Background_Check__c
            WHERE Id = :signed.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Requested', benCheck.PW_Status__c, 'Consent on file: the check is ordered');
        Assert.areEqual('Standard County', benCheck.PW_Package_Name__c, 'Package kept');
        Assert.isNull(benCheck.PW_Requested_On__c, 'Requested On waits until the request is sent');
        Assert.areEqual('Demo', benCheck.PW_Provider__c, 'Provider is the active adapter');
        Assert.areEqual(results[0].requestKey, benCheck.PW_Request_Id__c, 'Request ID is the Correlation ID');
        Assert.isFalse(results[0].published, 'Nothing is published here');
        Assert.areEqual('Background Check', results[0].slot, 'Slot');
        List<PW_Provider_Outbox__c> orders = [
            SELECT PW_Record_Id__c, PW_Correlation_Id__c, PW_Sent_On__c, PW_Payload_Json__c
            FROM PW_Provider_Outbox__c
            WHERE PW_Slot__c = 'Background Check' AND PW_Action__c = 'Order'
            WITH SYSTEM_MODE
            LIMIT 1000
        ];
        Assert.areEqual(1, orders.size(), 'One Outgoing Provider Request, for the person with consent');
        Assert.areEqual(signed.Id, orders[0].PW_Record_Id__c, 'About the ordered check');
        Assert.areEqual(benCheck.PW_Request_Id__c, orders[0].PW_Correlation_Id__c, 'Same Correlation ID');
        Assert.isNull(orders[0].PW_Sent_On__c, 'Not sent yet');
        Assert.isTrue(orders[0].PW_Payload_Json__c.contains('Standard County'), 'Carries the package');
        PW_Background_Check__c avaCheck = [
            SELECT PW_Status__c, PW_Request_Id__c, PW_Package_Name__c, PW_Provider__c
            FROM PW_Background_Check__c
            WHERE PW_Contact__c = :ava.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Consent Needed', avaCheck.PW_Status__c, 'No consent: the check waits for it');
        Assert.areEqual('Standard County', avaCheck.PW_Package_Name__c, 'Package written by Portwood');
        Assert.areEqual('Demo', avaCheck.PW_Provider__c, 'Provider written by Portwood');
        Assert.isNull(avaCheck.PW_Request_Id__c, 'Nothing was sent for it');
        Assert.isFalse(results[1].published, 'No event without consent');
        Assert.areEqual(1, SENT.size(), 'One consent email');
        Assert.areEqual('PW_Check_Consent_Request', SENT[0].templateKey, 'Consent template');
        Assert.areEqual(ava.Id, SENT[0].contactId, 'Sent to the person without consent');
        Assert.isTrue(SENT[0].mergeValues.containsKey('link'), 'Carries the form link');
    }

    @IsTest
    static void ordersTwoHundredChecksWithinBudget() {
        install(true);
        User officer = safetyOfficer();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        List<Id> contactIds = new List<Id>();
        for (Contact person : PW_TestDataFactory.createContacts(200)) {
            contactIds.add(person.Id);
            rows.add(waiting(person.Id, 'Standard County', 1));
        }
        checks(rows);
        List<PW_ProviderRequestResultDto> results;
        Integer queries;
        Integer statements;
        System.runAs(officer) {
            Test.startTest();
            results = service().requestBackgroundChecks(request(contactIds));
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(200, results.size(), 'One result per person');
        Assert.isNotNull(results[0].requestKey, 'The first check ordered');
        Assert.isNotNull(results[199].requestKey, 'The last check ordered');
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Provider_Outbox__c WHERE PW_Action__c = 'Order' WITH SYSTEM_MODE],
            'One Outgoing Provider Request per check'
        );
        Assert.isTrue(queries <= 4, 'At most 4 SOQL, used ' + queries);
        Assert.isTrue(statements <= 3, 'At most 3 DML, used ' + statements);
        Assert.isTrue(SENT.isEmpty(), 'Everyone consented: no consent email');
    }

    @IsTest
    static void aCheckAlreadyOutIsReturnedNotOrderedAgain() {
        install(true);
        User officer = safetyOfficer();
        PW_Background_Check__c open = requested(1)[0];
        List<PW_ProviderRequestResultDto> results;
        System.runAs(officer) {
            results = service()
                .requestBackgroundChecks(request(new List<Id>{ open.PW_Contact__c, open.PW_Contact__c }));
        }
        Assert.areEqual(1, results.size(), 'A repeated person counts once');
        Assert.areEqual(open.Id, results[0].recordId, 'The open check comes back');
        Assert.areEqual('key-0', results[0].requestKey, 'With its Correlation ID');
        Assert.isFalse(results[0].published, 'Nothing new is published');
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Background_Check__c WITH SYSTEM_MODE], 'No second check');
    }

    @IsTest
    static void consentCountsOnlyForItsOwnCheckAndPackageFor30Days() {
        install(true);
        User officer = safetyOfficer();
        List<Contact> people;
        System.runAs(officer) {
            people = PW_TestDataFactory.createContacts(4);
        }
        Integer limitDays = PW_ProviderSlotsChecksService.CONSENT_DAYS;
        Map<SObjectField, Object> unsigned = waiting(people[2].Id, 'Driving Record', 2);
        unsigned.remove(PW_Background_Check__c.PW_Consent_Waiver__c);
        List<PW_Background_Check__c> given = checks(
            new List<Map<SObjectField, Object>>{
                waiting(people[0].Id, 'Driving Record', limitDays + 1),
                waiting(people[1].Id, 'Standard County', 2),
                unsigned,
                waiting(people[3].Id, 'Driving Record', limitDays - 1)
            }
        );
        PW_BackgroundCheckRequestDto driving = request(
            new List<Id>{ people[0].Id, people[1].Id, people[2].Id, people[3].Id }
        );
        driving.packageName = 'Driving Record';
        List<PW_ProviderRequestResultDto> results;
        System.runAs(officer) {
            Test.startTest();
            results = service().requestBackgroundChecks(driving);
            Test.stopTest();
        }
        Map<Id, PW_Background_Check__c> saved = new Map<Id, PW_Background_Check__c>(
            [SELECT PW_Status__c FROM PW_Background_Check__c WITH SYSTEM_MODE LIMIT 20]
        );
        Assert.areEqual(5, saved.size(), 'One new check, for the other package');
        Assert.areEqual(
            'Consent Needed',
            saved.get(given[0].Id).PW_Status__c,
            'Consent older than 30 days does not count'
        );
        Assert.areEqual(given[0].Id, results[0].recordId, 'The waiting check is asked again, not a new one');
        Assert.areNotEqual(given[1].Id, results[1].recordId, 'Consent for another package: a new check');
        Assert.areEqual(
            'Consent Needed',
            saved.get(results[1].recordId).PW_Status__c,
            'The new check waits for consent'
        );
        Assert.areEqual(
            'Consent Needed',
            saved.get(given[2].Id).PW_Status__c,
            'A date with no signed form does not count'
        );
        Assert.areEqual('Requested', saved.get(given[3].Id).PW_Status__c, 'Its own form, within 30 days: ordered');
        List<PW_Provider_Outbox__c> orders = [
            SELECT PW_Record_Id__c, PW_Correlation_Id__c, PW_Sent_On__c, PW_Payload_Json__c
            FROM PW_Provider_Outbox__c
            WHERE PW_Slot__c = 'Background Check' AND PW_Action__c = 'Order'
            WITH SYSTEM_MODE
            LIMIT 1000
        ];
        Assert.areEqual(1, orders.size(), 'Only the check with its own consent is ordered');
        Assert.areEqual(given[3].Id, orders[0].PW_Record_Id__c, 'For that check');
        Assert.areEqual(3, SENT.size(), 'The consent form goes again to the other three, not to the fourth');
        Assert.areEqual('PW_Check_Consent_Request', SENT[2].templateKey, 'Consent template');
        Assert.areEqual(people[0].Id, SENT[0].contactId, 'To the person whose consent is too old');
        Assert.areEqual(people[1].Id, SENT[1].contactId, 'To the person who consented to another package');
        Assert.areEqual(people[2].Id, SENT[2].contactId, 'To the person with no signed form');
    }

    @IsTest
    static void requestRefusesTooManyBadInputAndAnUnreadySlot() {
        install(false);
        User officer = safetyOfficer();
        Contact person = PW_TestDataFactory.createContacts(1)[0];
        List<Id> tooMany = new List<Id>();
        for (Integer i = 0; i <= PW_ProviderSlotsChecksService.MAX_ITEMS; i++) {
            tooMany.add(person.Id);
        }
        PW_BackgroundCheckRequestDto noPackage = request(new List<Id>{ person.Id });
        noPackage.packageName = ' ';
        System.runAs(officer) {
            Assert.areEqual('PW_Error_Too_Many', refusalOf(new RequestCall(request(tooMany))), '201 people');
            Assert.areEqual('PW_Error_Validation', refusalOf(new RequestCall(noPackage)), 'No package');
            Assert.areEqual('PW_Error_Validation', refusalOf(new RequestCall(null)), 'No request');
            Assert.areEqual(
                'PW_Error_Not_Authorized',
                refusalOf(new RequestCall(request(new List<Id>{ officer.Id }))),
                'Only Contacts'
            );
            Assert.areEqual(
                'PW_Error_Prv_Slot_Not_Ready',
                refusalOf(new RequestCall(request(new List<Id>{ person.Id }))),
                'Slot not ready'
            );
            Assert.areEqual(0, service().requestBackgroundChecks(request(new List<Id>())).size(), 'Nobody, nothing');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Background_Check__c WITH SYSTEM_MODE], 'No check saved');
    }

    @IsTest
    static void aUserWithoutCheckAccessIsRefusedAndSeesNothing() {
        install(true);
        User coordinator = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        );
        Contact person = PW_TestDataFactory.createContacts(1)[0];
        PW_Background_Check__c check = requested(1)[0];
        System.runAs(coordinator) {
            Assert.areEqual(
                'PW_Error_Not_Authorized',
                refusalOf(new RequestCall(request(new List<Id>{ person.Id }))),
                'A coordinator cannot order checks'
            );
            Assert.areEqual(0, service().listBackgroundChecks(null).size(), 'A coordinator sees no checks');
            Assert.areEqual(
                'PW_Error_Not_Authorized',
                refusalOf(new ReviewCall(review(check.Id, 'Clear', null))),
                'A coordinator cannot review'
            );
            Assert.areEqual(
                'PW_Error_Not_Authorized',
                refusalOf(new RecordCall(new List<PW_BackgroundCheckResultDto>{ clearResult('key-0') })),
                'Without the intake permission no result is stored'
            );
        }
        Assert.areEqual(
            'Requested',
            [SELECT PW_Status__c FROM PW_Background_Check__c WHERE Id = :check.Id WITH SYSTEM_MODE].PW_Status__c,
            'The check is unchanged'
        );
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Background_Check__c WITH SYSTEM_MODE], 'No check saved');
    }

    @IsTest
    static void storesAResultFromTheAdapter() {
        install(true);
        safetyOfficer();
        PW_Background_Check__c check = requested(1)[0];
        PW_BackgroundCheckResultDto result = clearResult('key-0');
        result.checkId = check.Id;
        List<PW_RecordResultDto> outcomes;
        System.runAs(adapter()) {
            outcomes = service().recordBackgroundCheckResults(new List<PW_BackgroundCheckResultDto>{ result });
        }
        Assert.isTrue(outcomes[0].success, 'Stored');
        Assert.areEqual(check.Id, outcomes[0].recordId, 'On its check');
        PW_Background_Check__c saved = [
            SELECT PW_Status__c, PW_Completed_On__c, PW_Expires_On__c, PW_Provider_Ref__c
            FROM PW_Background_Check__c
            WHERE Id = :check.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Clear', saved.PW_Status__c, 'Status');
        Assert.areEqual(Date.today(), saved.PW_Completed_On__c.date(), 'Completed On');
        Assert.areEqual(Date.today().addYears(2), saved.PW_Expires_On__c, 'Expires On');
        Assert.areEqual('DEMO-BC-0001', saved.PW_Provider_Ref__c, 'Provider Reference');
    }

    @IsTest
    static void refusesUnknownReplayedAndUnconsentedResultsWithoutStoppingTheOthers() {
        install(true);
        safetyOfficer();
        List<PW_Background_Check__c> open = requested(2);
        PW_Background_Check__c done = checks(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{
                    PW_Background_Check__c.PW_Status__c => 'Clear',
                    PW_Background_Check__c.PW_Request_Id__c => 'key-done'
                },
                new Map<SObjectField, Object>{
                    PW_Background_Check__c.PW_Status__c => 'Consent Needed',
                    PW_Background_Check__c.PW_Request_Id__c => 'key-consent'
                }
            }
        )[0];
        PW_BackgroundCheckResultDto wrongCheck = clearResult('key-1');
        wrongCheck.checkId = done.Id;
        PW_BackgroundCheckResultDto badStatus = clearResult('key-1');
        badStatus.status = 'Lost';
        PW_BackgroundCheckResultDto backwards = clearResult('key-1');
        backwards.status = 'Requested';
        PW_BackgroundCheckResultDto reopened = clearResult('key-done');
        reopened.status = 'Requested';
        List<PW_BackgroundCheckResultDto> results = new List<PW_BackgroundCheckResultDto>{
            clearResult('key-0'),
            clearResult('not-a-real-request'),
            clearResult('key-done'),
            clearResult('key-consent'),
            clearResult('key-0'),
            wrongCheck,
            badStatus,
            null,
            backwards,
            reopened
        };
        List<PW_RecordResultDto> outcomes;
        String tooMany;
        Integer none;
        System.runAs(adapter()) {
            outcomes = service().recordBackgroundCheckResults(results);
            tooMany = refusalOf(
                new RecordCall(new List<PW_BackgroundCheckResultDto>(new PW_BackgroundCheckResultDto[201]))
            );
            none = service().recordBackgroundCheckResults(null).size();
        }
        Assert.isTrue(outcomes[0].success, 'A good result is stored');
        Assert.areEqual('PW_Error_Prv_Unknown_Request', outcomes[1].errorKey, 'Unknown Correlation ID');
        Assert.areEqual('PW_Error_Prv_Replayed_Result', outcomes[2].errorKey, 'Already recorded');
        Assert.areEqual('PW_Error_Prv_Consent_Missing', outcomes[3].errorKey, 'No consent');
        Assert.areEqual('PW_Error_Prv_Replayed_Result', outcomes[4].errorKey, 'The same result twice in one call');
        Assert.areEqual('PW_Error_Prv_Unknown_Request', outcomes[5].errorKey, 'Correlation ID for another check');
        Assert.areEqual('PW_Error_Prv_Bad_Status_Change', outcomes[6].errorKey, 'Unknown status');
        Assert.areEqual('PW_Error_Prv_Unknown_Request', outcomes[7].errorKey, 'An empty row');
        Assert.areEqual(
            'Requested',
            [SELECT PW_Status__c FROM PW_Background_Check__c WHERE Id = :open[1].Id WITH SYSTEM_MODE].PW_Status__c,
            'A refused result changes nothing'
        );
        Assert.areEqual('PW_Error_Prv_Bad_Status_Change', outcomes[8].errorKey, 'Requested is not a next step');
        Assert.areEqual('PW_Error_Prv_Bad_Status_Change', outcomes[9].errorKey, 'A cleared check is not reopened');
        Assert.areEqual('PW_Error_Too_Many', tooMany, '201 results');
        Assert.areEqual(0, none, 'No results, nothing');
    }

    @IsTest
    static void storesTwoHundredResultsWithinBudget() {
        install(true);
        safetyOfficer();
        requested(200);
        List<PW_BackgroundCheckResultDto> results = new List<PW_BackgroundCheckResultDto>();
        for (Integer i = 0; i < 200; i++) {
            results.add(clearResult('key-' + i));
        }
        List<PW_RecordResultDto> outcomes;
        Integer queries;
        Integer statements;
        System.runAs(adapter()) {
            Test.startTest();
            outcomes = service().recordBackgroundCheckResults(results);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        for (PW_RecordResultDto outcome : outcomes) {
            Assert.isTrue(outcome.success, 'Every result stored');
        }
        Assert.isTrue(queries <= 2, 'At most 2 SOQL, used ' + queries);
        Assert.isTrue(statements <= 2, 'At most 2 DML, used ' + statements);
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Background_Check__c WHERE PW_Status__c = 'Clear' WITH SYSTEM_MODE],
            'All Clear'
        );
    }

    @IsTest
    static void aNeedsReviewResultTellsTheSafetyOfficers() {
        install(true);
        User officer = PW_TestDataFactory.createUser('System Administrator', new List<String>{ 'PW_Safety_Officer' });
        PW_Background_Check__c check = requested(1)[0];
        PW_BackgroundCheckResultDto result = clearResult('key-0');
        result.status = NEEDS_REVIEW;
        System.runAs(adapter()) {
            service().recordBackgroundCheckResults(new List<PW_BackgroundCheckResultDto>{ result });
        }
        Assert.isFalse(SENT.isEmpty(), 'The safety officers are told');
        Set<Id> told = new Set<Id>();
        for (PW_TemplatedSendDto send : SENT) {
            Assert.areEqual('PW_Check_Needs_Review', send.templateKey, 'Needs review template');
            Assert.areEqual(check.Id, send.relatedRecordId, 'About the check');
            told.add(send.userId);
        }
        Assert.isTrue(told.contains(officer.Id), 'Sent to the safety officer, whoever the adapter runs as');
    }

    @IsTest
    static void aFailedNoticeDoesNotUndoTheResult() {
        install(true);
        sendsFail = true;
        PW_TestDataFactory.createUser('System Administrator', new List<String>{ 'PW_Safety_Officer' });
        PW_Background_Check__c check = requested(1)[0];
        PW_BackgroundCheckResultDto result = clearResult('key-0');
        result.status = NEEDS_REVIEW;
        List<PW_RecordResultDto> outcomes;
        System.runAs(adapter()) {
            outcomes = service().recordBackgroundCheckResults(new List<PW_BackgroundCheckResultDto>{ result });
        }
        Assert.isTrue(outcomes[0].success, 'Still stored');
        Assert.areEqual(
            NEEDS_REVIEW,
            [SELECT PW_Status__c FROM PW_Background_Check__c WHERE Id = :check.Id WITH SYSTEM_MODE].PW_Status__c,
            'The result stays'
        );
    }

    @IsTest
    static void listsChecksNeedingReviewFirst() {
        install(true);
        User officer = safetyOfficer();
        checks(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{ PW_Background_Check__c.PW_Status__c => 'Clear' },
                new Map<SObjectField, Object>{
                    PW_Background_Check__c.PW_Status__c => NEEDS_REVIEW,
                    PW_Background_Check__c.PW_Notice_Sent_On__c => Date.today()
                },
                new Map<SObjectField, Object>{ PW_Background_Check__c.PW_Status__c => 'In Progress' }
            }
        );
        List<PW_BackgroundCheckViewDto> views;
        List<PW_BackgroundCheckViewDto> clearOnly;
        System.runAs(officer) {
            views = service().listBackgroundChecks(new List<String>());
            clearOnly = service().listBackgroundChecks(new List<String>{ 'Clear' });
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(new ListCall(new List<String>{ 'Lost' })),
                'An unknown status is refused'
            );
        }
        Assert.areEqual(3, views.size(), 'Every check');
        Assert.areEqual(NEEDS_REVIEW, views[0].status, 'Needs Review first');
        Assert.isNotNull(views[0].contactName, 'With the person name');
        Assert.areEqual(Date.today().addDays(waitDays()), views[0].nextStepDue, 'Next step due after the wait');
        Assert.areEqual(1, clearOnly.size(), 'The status filter applies');
    }

    @IsTest
    static void listsTwoHundredChecksWithinBudget() {
        install(true);
        User officer = safetyOfficer();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Background_Check__c.PW_Status__c => Math.mod(i, 4) == 0 ? NEEDS_REVIEW : 'Clear'
                }
            );
        }
        checks(rows);
        List<PW_BackgroundCheckViewDto> views;
        Integer queries;
        System.runAs(officer) {
            Test.startTest();
            views = service().listBackgroundChecks(null);
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.areEqual(200, views.size(), 'Every check');
        for (Integer i = 0; i < 50; i++) {
            Assert.areEqual(NEEDS_REVIEW, views[i].status, 'Needs Review before the others');
        }
        Assert.areEqual(2, queries, 'Two SOQL: the checks, then which people the caller may open');
    }

    @IsTest
    static void aPreAdverseNoticeStartsTheWaitingPeriod() {
        install(true);
        User officer = safetyOfficer();
        PW_Background_Check__c check = checks(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{
                    PW_Background_Check__c.PW_Status__c => NEEDS_REVIEW,
                    PW_Background_Check__c.PW_Provider__c => 'Demo'
                }
            }
        )[0];
        String note = 'Record from another county needs a second look.';
        PW_BackgroundCheckViewDto view;
        System.runAs(officer) {
            view = service().reviewBackgroundCheck(review(check.Id, 'Pre-Adverse Notice', note));
            Assert.areEqual(
                'PW_Error_Prv_Waiting_Period',
                refusalOf(new ReviewCall(review(check.Id, 'Adverse Action', note))),
                'Adverse action waits'
            );
        }
        Assert.areEqual(Date.today(), view.noticeSentOn, 'Notice sent today');
        Assert.areEqual(Date.today().addDays(waitDays()), view.nextStepDue, 'Next step after the wait');
        Assert.areEqual(NEEDS_REVIEW, view.status, 'Still needs review');
        PW_Background_Check__c saved = [
            SELECT PW_Status__c, PW_Notice_Sent_On__c, PW_Reviewed_By__c, PW_Decision_Note__c
            FROM PW_Background_Check__c
            WHERE Id = :check.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(Date.today(), saved.PW_Notice_Sent_On__c, 'Notice Sent On saved');
        Assert.areEqual(officer.Id, saved.PW_Reviewed_By__c, 'Reviewed By');
        Assert.areEqual(note, saved.PW_Decision_Note__c, 'Decision Note');
        Assert.areEqual(NEEDS_REVIEW, saved.PW_Status__c, 'Status kept after the refused adverse action');
        Assert.areEqual('PW_Check_Pre_Adverse_Notice', SENT[0].templateKey, 'Notice email');
        Assert.areEqual(check.PW_Contact__c, SENT[0].contactId, 'To the person');
        Assert.areEqual(String.valueOf(waitDays()), SENT[0].mergeValues.get('days'), 'With the days');
    }

    @IsTest
    static void aSecondPreAdverseNoticeIsRefusedAndStartsNoNewWait() {
        install(true);
        User officer = safetyOfficer();
        Date firstSent = Date.today().addDays(-3);
        List<PW_Background_Check__c> pending = checks(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{ PW_Background_Check__c.PW_Status__c => NEEDS_REVIEW },
                new Map<SObjectField, Object>{
                    PW_Background_Check__c.PW_Status__c => NEEDS_REVIEW,
                    PW_Background_Check__c.PW_Notice_Sent_On__c => firstSent
                }
            }
        );
        String note = 'Second look.';
        String twice;
        String again;
        System.runAs(officer) {
            service().reviewBackgroundCheck(review(pending[0].Id, 'Pre-Adverse Notice', note));
            twice = refusalOf(new ReviewCall(review(pending[0].Id, 'Pre-Adverse Notice', note)));
            again = refusalOf(new ReviewCall(review(pending[1].Id, 'Pre-Adverse Notice', note)));
        }
        Assert.areEqual('PW_Error_Prv_Bad_Status_Change', twice, 'A notice sent twice is refused');
        Assert.areEqual('PW_Error_Prv_Bad_Status_Change', again, 'A notice sent 3 days ago is not sent again');
        Map<Id, PW_Background_Check__c> saved = new Map<Id, PW_Background_Check__c>(
            [SELECT PW_Notice_Sent_On__c FROM PW_Background_Check__c WITH SYSTEM_MODE LIMIT 10]
        );
        Assert.areEqual(Date.today(), saved.get(pending[0].Id).PW_Notice_Sent_On__c, 'The first notice day stays');
        Assert.areEqual(firstSent, saved.get(pending[1].Id).PW_Notice_Sent_On__c, 'The wait does not restart');
        Assert.areEqual(1, SENT.size(), 'One notice email in all');
    }

    @IsTest
    static void adverseActionAfterTheWaitAndClearBothDecide() {
        install(true);
        User officer = safetyOfficer();
        List<PW_Background_Check__c> pending = checks(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{
                    PW_Background_Check__c.PW_Status__c => NEEDS_REVIEW,
                    PW_Background_Check__c.PW_Notice_Sent_On__c => Date.today().addDays(-waitDays())
                },
                new Map<SObjectField, Object>{ PW_Background_Check__c.PW_Status__c => NEEDS_REVIEW }
            }
        );
        System.runAs(officer) {
            Assert.areEqual(
                'Not Eligible',
                service().reviewBackgroundCheck(review(pending[0].Id, 'Adverse Action', 'Final.')).status,
                'Adverse action decides'
            );
            Assert.areEqual(
                'Clear',
                service().reviewBackgroundCheck(review(pending[1].Id, 'Clear', null)).status,
                'Cleared'
            );
        }
        Assert.areEqual('PW_Check_Adverse_Action', SENT[0].templateKey, 'Final notice');
        Assert.areEqual(1, SENT.size(), 'Clearing sends nothing');
        Assert.areEqual(
            officer.Id,
            [SELECT PW_Reviewed_By__c FROM PW_Background_Check__c WHERE Id = :pending[1].Id WITH SYSTEM_MODE]
            .PW_Reviewed_By__c,
            'Reviewed By the officer'
        );
    }

    @IsTest
    static void reviewRefusesMissingAnswersAndGoneChecks() {
        install(true);
        User officer = safetyOfficer();
        List<PW_Background_Check__c> found = checks(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{ PW_Background_Check__c.PW_Status__c => NEEDS_REVIEW },
                new Map<SObjectField, Object>{ PW_Background_Check__c.PW_Status__c => 'Clear' }
            }
        );
        Id goneId = found[0].Id;
        Database.delete(found[0], AccessLevel.SYSTEM_MODE);
        System.runAs(officer) {
            Assert.areEqual('PW_Error_Not_Found', refusalOf(new ReviewCall(review(goneId, 'Clear', null))), 'Deleted');
            Assert.areEqual(
                'PW_Error_Not_Found',
                refusalOf(new ReviewCall(review(officer.Id, 'Clear', null))),
                'Not a check Id'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(new ReviewCall(review(found[1].Id, 'Adverse Action', ' '))),
                'Adverse action needs a note'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(new ReviewCall(review(found[1].Id, 'Maybe', null))),
                'Bad outcome'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(new ReviewCall(review(found[1].Id, 'Clear', null))),
                'A check not needing review'
            );
        }
    }

    /** One refused call, run inside refusalOf. */
    private abstract class Call {
        protected abstract void run();
    }

    private class RequestCall extends Call {
        private final PW_BackgroundCheckRequestDto request;
        RequestCall(PW_BackgroundCheckRequestDto request) {
            this.request = request;
        }
        protected override void run() {
            service().requestBackgroundChecks(request);
        }
    }

    private class RecordCall extends Call {
        private final List<PW_BackgroundCheckResultDto> results;
        RecordCall(List<PW_BackgroundCheckResultDto> results) {
            this.results = results;
        }
        protected override void run() {
            service().recordBackgroundCheckResults(results);
        }
    }

    private class ListCall extends Call {
        private final List<String> statuses;
        ListCall(List<String> statuses) {
            this.statuses = statuses;
        }
        protected override void run() {
            service().listBackgroundChecks(statuses);
        }
    }

    private class ReviewCall extends Call {
        private final PW_CheckReviewDto review;
        ReviewCall(PW_CheckReviewDto review) {
            this.review = review;
        }
        protected override void run() {
            service().reviewBackgroundCheck(review);
        }
    }

    /** The Slots part, faked: a Demo adapter in the Background Check slot, ready or not. */
    private class SlotsDouble implements PW_IProviderSlotsSlotsService {
        /**
         * The Background Check slot.
         * @return one status
         */
        public List<PW_SlotStatusDto> getSlotStatuses() {
            PW_SlotStatusDto status = new PW_SlotStatusDto();
            status.slot = 'Background Check';
            status.adapterKind = 'Demo';
            status.adapterName = 'Demo';
            status.ready = slotReady;
            return new List<PW_SlotStatusDto>{ status };
        }

        /**
         * Not used by checks.
         * @param input the answers
         * @return nothing
         */
        public PW_SlotStatusDto configureSlot(PW_SlotConfigInputDto input) {
            return null;
        }

        /**
         * Not used by checks.
         * @param slot the slot
         * @return nothing
         */
        public PW_SlotStatusDto sendTestRequest(String slot) {
            return null;
        }

        /**
         * Not used by checks.
         * @param gifts the gifts
         * @return nothing
         */
        public List<PW_RecordResultDto> recordGifts(List<PW_GiftInputDto> gifts) {
            return null;
        }

        /**
         * Not used by checks.
         * @return nothing
         */
        public String getGiveLink() {
            return null;
        }
    }

    /** Messaging, faked: records the emails asked for, or fails. */
    private class MessagingDouble implements PW_IMessagingSendsService {
        /**
         * Records the sends, or fails when sendsFail is set.
         * @param sends the emails
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            if (sendsFail) {
                throw new PW_Exception('Messaging is down');
            }
            SENT.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used by checks.
         * @param asOf the time
         * @return zero
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }
}
