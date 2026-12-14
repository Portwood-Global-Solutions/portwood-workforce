/**
 * Tests A41's duplicate-rule fixes for Intake (RT-30, RT-33): a new Contact saves past an Alert
 * duplicate rule and flags the application; a Block rule links the application to the oldest
 * Contact it matched, flagged, never changes that Contact, and auto-approve leaves it for a
 * coordinator; any other save failure answers the usual thank-you, saves nothing, and logs only the
 * form and the status code; and the email match is found whatever the namesakes. A test cannot add
 * a duplicate rule, so the rule's answer is simulated in PW_IntakeApplicationsNewPerson.
 */
@IsTest(
    testFor='ApexClass:PW_IntakeApplicationsNewPerson, ApexClass:PW_IntakeApplicationsSubmission, ApexClass:PW_IntakeApplicationsService, ApexClass:PW_IntakeApplicationsSystem, ApexClass:PW_IntakeAutoApproveSystem'
)
private class PW_IntakeDuplicateRulesTest {
    private static PW_IntakeApplicationsNewPerson.Result ruleAnswer(
        Boolean saved,
        List<Id> matchedIds,
        String statusCode
    ) {
        PW_IntakeApplicationsNewPerson.Result result = new PW_IntakeApplicationsNewPerson.Result();
        result.saved = saved;
        result.duplicate = statusCode == null;
        result.matchedIds = matchedIds;
        result.statusCode = statusCode;
        return result;
    }

    // Call it inside System.runAs as the site guest.
    private static PW_SubmitResultDto apply(String fullName, String email) {
        return new PW_IntakeApplicationsService()
            .submitApplication(PW_IntakeApplicationsTestData.submission(fullName, email));
    }

    @IsTest
    static void aNearMatchUnderAnAlertRuleSavesANewFlaggedContact() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsNewPerson.simulated = ruleAnswer(true, new List<Id>(), null);
        PW_SubmitResultDto answer;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            answer = apply('Zed Quill', 'zed.quill@example.org');
        }
        PW_Application__c application = [
            SELECT PW_Contact__r.Email, PW_Possible_Duplicate__c, PW_Matched_Existing__c
            FROM PW_Application__c
        ];
        Assert.isTrue(answer.accepted, 'The usual thank-you');
        Assert.areEqual('zed.quill@example.org', application.PW_Contact__r.Email, 'A new Contact is saved');
        Assert.isTrue(application.PW_Possible_Duplicate__c, 'Flagged because the rule matched');
        Assert.isFalse(application.PW_Matched_Existing__c, 'Not an email match');
    }

    @IsTest
    static void aBlockRuleLinksToTheOldestMatchAndAutoApproveLeavesItForACoordinator() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        form.PW_Auto_Approve__c = true;
        update form;
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        Contact older = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', '555-0100');
        Contact newer = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed2@example.org', '555-0100');
        Integer contactsBefore = [SELECT COUNT() FROM Contact];
        PW_IntakeApplicationsNewPerson.simulated = ruleAnswer(false, new List<Id>{ newer.Id, older.Id }, null);
        PW_SubmitResultDto answer;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            answer = apply('Ava Reed', 'ava.r@example.org');
        }
        PW_Application__c application = [
            SELECT Id, PW_Contact__c, PW_Possible_Duplicate__c, PW_Matched_Existing__c
            FROM PW_Application__c
        ];
        List<PW_RecordResultDto> results;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            results = new PW_IntakeAutoApproveService().autoApproveApplications(new List<Id>{ application.Id });
        }
        Assert.isTrue(answer.accepted, 'The usual thank-you, no error');
        Assert.areEqual(older.Id, application.PW_Contact__c, 'Linked to the oldest Contact the rule matched');
        Assert.isTrue(application.PW_Possible_Duplicate__c, 'Flagged');
        Assert.isFalse(application.PW_Matched_Existing__c, 'Not an email match');
        Contact after = [SELECT Email, Phone, PW_Volunteer_Status__c FROM Contact WHERE Id = :older.Id];
        Assert.areEqual('ava.reed@example.org', after.Email, 'Her Contact is unchanged');
        Assert.areEqual(older.PW_Volunteer_Status__c, after.PW_Volunteer_Status__c, 'Her status too');
        Assert.areEqual(contactsBefore, [SELECT COUNT() FROM Contact], 'No new Contact');
        Assert.isFalse(results[0].success, 'Auto-approve leaves it');
        Assert.areEqual(
            PW_IntakeAutoApproveSystem.POSSIBLE_DUPLICATE,
            results[0].errorKey,
            'For a coordinator, as a possible duplicate'
        );
        Assert.areEqual(
            'Submitted',
            [SELECT PW_Status__c FROM PW_Application__c WHERE Id = :application.Id].PW_Status__c,
            'Still Submitted'
        );
        Assert.isTrue(recorder.sent.isEmpty(), 'No welcome email');
    }

    @IsTest
    static void anyOtherSaveFailureAnswersTheThankYouSavesNothingAndLogsNoPersonData() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsNewPerson.simulated = ruleAnswer(
            false,
            new List<Id>(),
            'FIELD_CUSTOM_VALIDATION_EXCEPTION'
        );
        PW_SubmitResultDto answer;
        Test.startTest();
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            answer = apply('Zed Quill', 'zed.quill@example.org');
        }
        Test.stopTest();
        Assert.isTrue(answer.accepted, 'The usual thank-you');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Application__c], 'No application');
        Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE LastName = 'Quill'], 'No Contact');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Provider_Outbox__c], 'No outbox row');
        List<PW_Error_Log__c> logs = [
            SELECT PW_Message__c, PW_Source__c, PW_Context_Id__c, PW_Severity__c
            FROM PW_Error_Log__c
        ];
        Assert.areEqual(1, logs.size(), 'Logged once');
        Assert.areEqual(form.Id, logs[0].PW_Context_Id__c, 'With the form');
        Assert.areEqual(
            PW_IntakeApplicationsService.LOST_SOURCE,
            logs[0].PW_Source__c,
            'Under the lost-application Source'
        );
        Assert.areEqual(PW_ErrorLog.SEVERITY_ERROR, logs[0].PW_Severity__c, 'As an ERROR');
        Assert.isTrue(logs[0].PW_Message__c.contains('FIELD_CUSTOM_VALIDATION_EXCEPTION'), 'And the status code');
        Assert.isTrue(logs[0].PW_Message__c.contains('at the person step'), 'And the step that failed');
        Assert.isFalse(logs[0].PW_Message__c.containsIgnoreCase('quill'), 'With no name or email');
    }

    @IsTest
    static void theAnswerIsTheSameWhateverTheRulesSaid() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', '555-0100');
        List<String> answers = new List<String>();
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            answers.add(JSON.serialize(apply('Una Known', 'una@example.org')));
            PW_IntakeApplicationsNewPerson.simulated = ruleAnswer(true, new List<Id>(), null);
            answers.add(JSON.serialize(apply('Nia Near', 'nia@example.org')));
            PW_IntakeApplicationsNewPerson.simulated = ruleAnswer(false, new List<Id>{ ava.Id }, null);
            answers.add(JSON.serialize(apply('Bo Blocked', 'bo@example.org')));
        }
        Assert.areEqual(answers[0], answers[1], 'Nothing matched and Alert get the same answer');
        Assert.areEqual(answers[0], answers[2], 'And so does Block');
    }

    @IsTest
    static void aPaperApplicationFindsTheEmailMatchBehindAThousandNamesakes() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        List<Map<Schema.SObjectField, Object>> crowd = new List<Map<Schema.SObjectField, Object>>();
        for (Integer i = 0; i < PW_IntakeApplicationsSelector.MAX_CANDIDATES; i++) {
            crowd.add(
                new Map<Schema.SObjectField, Object>{ Contact.FirstName => 'Pat' + i, Contact.LastName => 'Reed' }
            );
        }
        PW_TestDataFactory.createContacts(crowd);
        Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', null);
        Test.startTest();
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            new PW_IntakeApplicationsService()
                .submitPaperApplication(PW_IntakeApplicationsTestData.submission('Ava Reed', 'ava.reed@example.org'));
        }
        Test.stopTest();
        PW_Application__c application = [SELECT PW_Contact__c, PW_Matched_Existing__c FROM PW_Application__c];
        Assert.areEqual(ava.Id, application.PW_Contact__c, 'Linked to Ava');
        Assert.isTrue(application.PW_Matched_Existing__c, 'By her email');
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE Email = 'ava.reed@example.org'], 'No second Contact');
    }

    @IsTest
    static void aPaperApplicationAmongTwoHundredPeopleStaysWithinBudget() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        List<Map<Schema.SObjectField, Object>> people = new List<Map<Schema.SObjectField, Object>>();
        for (Integer i = 0; i < 200; i++) {
            Boolean near = Math.mod(i, 3) == 0;
            people.add(
                new Map<Schema.SObjectField, Object>{
                    Contact.FirstName => near ? 'Ava' : 'Pat' + i,
                    Contact.LastName => near ? 'Reed' : 'Moss' + i,
                    Contact.Phone => near ? '555-0100' : '555-1' + String.valueOf(i).leftPad(3, '0')
                }
            );
        }
        PW_TestDataFactory.createContacts(people);
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission('Ava Reed', 'ava.new@example.org');
        sent.phone = '555-0100';
        Integer queries;
        Integer dml;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            Test.startTest();
            new PW_IntakeApplicationsService().submitPaperApplication(sent);
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }
        PW_Application__c application = [
            SELECT PW_Contact__r.Email, PW_Possible_Duplicate__c, PW_Matched_Existing__c
            FROM PW_Application__c
        ];
        Assert.isTrue(queries <= 13, 'SOQL budget 13, used ' + queries);
        Assert.isTrue(dml <= 6, 'DML budget 6, used ' + dml);
        Assert.areEqual('ava.new@example.org', application.PW_Contact__r.Email, 'A new Contact, by email only');
        Assert.isTrue(application.PW_Possible_Duplicate__c, 'Flagged: 67 near matches');
        Assert.isFalse(application.PW_Matched_Existing__c, 'Not an email match');
    }
}
