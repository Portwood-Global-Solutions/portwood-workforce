/**
 * Tests for public applications through PW_IntakeApplicationsService.submitApplication: matching
 * an existing Contact or making one, mapped answers, spam, rate limits, every refusal, and the
 * budget. Also a paper application that finds a person the staff member cannot open (A36).
 */
@IsTest(
    testFor='ApexClass:PW_IntakeApplicationsService, ApexClass:PW_IntakeApplicationsSubmission, ApexClass:PW_IntakeApplicationsAnswers, ApexClass:PW_IntakeApplicationsMatches, ApexClass:PW_IntakeContactFields, ApexClass:PW_IntakeApplicationsViews'
)
private class PW_IntakeApplicationsServiceTest {
    private static String refusal(PW_ApplicationSubmissionDto submission) {
        try {
            new PW_IntakeApplicationsService().submitApplication(submission);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_ApplicationSubmissionDto withPhone(PW_ApplicationSubmissionDto submission, String phone) {
        submission.phone = phone;
        return submission;
    }

    @IsTest
    static void aKnownAndAnUnknownEmailGetTheSameAnswer() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', null);
        PW_SubmitResultDto known;
        PW_SubmitResultDto unknown;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            known = new PW_IntakeApplicationsService()
                .submitApplication(PW_IntakeApplicationsTestData.submission('Ava Reed', 'ava.reed@example.org'));
            unknown = new PW_IntakeApplicationsService()
                .submitApplication(PW_IntakeApplicationsTestData.submission('New Person', 'new.person@example.org'));
        }
        Assert.areEqual(JSON.serialize(known), JSON.serialize(unknown), 'The same answer either way');
        Assert.isTrue(known.accepted, 'Accepted');
        Assert.areEqual(PW_IntakeApplicationsService.MESSAGE_RECEIVED, known.messageKey, 'The thank-you');
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE LastName = 'Reed'], 'No second Ava Reed');
        PW_Application__c avas = [
            SELECT PW_Contact__c, PW_Status__c, PW_Source__c, PW_Intake_Form__c, PW_Matched_Existing__c, PW_Program__c
            FROM PW_Application__c
            WHERE PW_Contact__c = :ava.Id
        ];
        Assert.isTrue(avas.PW_Matched_Existing__c, 'A22: the email matched');
        Assert.areEqual('Submitted', avas.PW_Status__c, 'Submitted');
        Assert.areEqual('Portal', avas.PW_Source__c, 'From the portal');
        Assert.areEqual(form.Id, avas.PW_Intake_Form__c, 'The form');
        Assert.areEqual(form.PW_Program__c, avas.PW_Program__c, 'The program copied from the form');
        Contact newPerson = [
            SELECT Id, PW_Volunteer_Status__c, (SELECT PW_Matched_Existing__c FROM PW_Applications__r)
            FROM Contact
            WHERE Email = 'new.person@example.org'
        ];
        Assert.areEqual('Applicant', newPerson.PW_Volunteer_Status__c, 'A new Contact is an Applicant');
        Assert.isFalse(newPerson.PW_Applications__r[0].PW_Matched_Existing__c, 'A new person did not match');
        Assert.areEqual(
            2,
            [
                SELECT COUNT()
                FROM PW_Application_Answer__c
                WHERE PW_Question_Text__c = :PW_IntakeApplicationsTestData.WHY
            ],
            'One answer to the required question on each'
        );
        Assert.areEqual(
            'Monday;Saturday',
            [
                SELECT PW_Answer_Text__c
                FROM PW_Application_Answer__c
                WHERE PW_Question_Text__c = :PW_IntakeApplicationsTestData.DAYS
                LIMIT 1
            ]
            .PW_Answer_Text__c,
            'A22: a Multi-Select answer is saved as sent'
        );
    }

    @IsTest
    static void aNewEmailWithAKnownNameAndPhoneIsANewFlaggedContact() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        Contact ben = PW_IntakeApplicationsTestData.person('Ben Ortiz', 'ben@old.example.org', '555-0100');
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            new PW_IntakeApplicationsService()
                .submitApplication(
                    withPhone(
                        PW_IntakeApplicationsTestData.submission('Ben Ortiz', 'ben@new.example.org'),
                        '(555) 0100'
                    )
                );
        }
        PW_Application__c application = [
            SELECT PW_Contact__c, PW_Matched_Existing__c, PW_Possible_Duplicate__c
            FROM PW_Application__c
        ];
        // A41: the public form links by email only; the same name and phone only flag it.
        Assert.areNotEqual(ben.Id, application.PW_Contact__c, 'Not attached to Ben by name and phone');
        Assert.isFalse(application.PW_Matched_Existing__c, 'A22: only an email match sets the flag');
        Assert.isTrue(application.PW_Possible_Duplicate__c, 'Flagged as a possible duplicate of Ben');
        Assert.areEqual(2, [SELECT COUNT() FROM Contact WHERE LastName = 'Ortiz'], 'A new Contact');
        Contact after = [SELECT Email, Phone FROM Contact WHERE Id = :ben.Id];
        Assert.areEqual('ben@old.example.org', after.Email, 'Ben\'s email is untouched');
        Assert.areEqual('555-0100', after.Phone, 'And his phone');
    }

    @IsTest
    static void aMappedAnswerFillsOnlyANewContact() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', null);
        Id birthday = PW_IntakeApplicationsTestData.questions().get(PW_IntakeApplicationsTestData.BIRTHDAY);
        PW_ApplicationSubmissionDto cy = PW_IntakeApplicationsTestData.submission('Cy Lane', 'cy@example.org');
        cy.answers.add(PW_IntakeApplicationsTestData.answer(birthday, '2001-04-09'));
        PW_ApplicationSubmissionDto avaAgain = PW_IntakeApplicationsTestData.submission(
            'Ava Reed',
            'ava.reed@example.org'
        );
        avaAgain.answers.add(PW_IntakeApplicationsTestData.answer(birthday, '1990-01-01'));
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            new PW_IntakeApplicationsService().submitApplication(cy);
            new PW_IntakeApplicationsService().submitApplication(avaAgain);
        }
        Assert.areEqual(
            Date.newInstance(2001, 4, 9),
            [SELECT Birthdate FROM Contact WHERE LastName = 'Lane'].Birthdate,
            'Filled'
        );
        Assert.isNull(
            [SELECT Birthdate FROM Contact WHERE Id = :ava.Id].Birthdate,
            'An existing person is never changed'
        );
    }

    @IsTest
    static void aMappingOutsideTheListChangesNothing() {
        // A31 makes Maps To Contact Field a restricted picklist, so a row mapped to OwnerId can no
        // longer be saved; the form is read back as it would be if one had been stored before.
        Id formId = PW_IntakeApplicationsTestData.volunteerWithUs().Id;
        Id ownerQuestion = PW_IntakeApplicationsTestData.questions().get(PW_IntakeApplicationsTestData.WHY);
        Map<String, Object> stored = new Map<String, Object>{
            'attributes' => new Map<String, Object>{ 'type' => 'PW_Intake_Form__c' },
            'Id' => formId,
            'PW_Active__c' => true,
            'PW_Questions__r' => new Map<String, Object>{
                'totalSize' => 2,
                'done' => true,
                'records' => new List<Object>{
                    new Map<String, Object>{
                        'attributes' => new Map<String, Object>{ 'type' => 'PW_Form_Question__c' },
                        'Id' => ownerQuestion,
                        'PW_Question_Text__c' => 'Owner',
                        'PW_Answer_Type__c' => 'Text',
                        'PW_Required__c' => false,
                        'PW_Maps_To_Field__c' => 'OwnerId'
                    },
                    new Map<String, Object>{
                        'attributes' => new Map<String, Object>{ 'type' => 'PW_Form_Question__c' },
                        'Id' => PW_IntakeApplicationsTestData.questions().get(PW_IntakeApplicationsTestData.DAYS),
                        'PW_Question_Text__c' => 'Status',
                        'PW_Answer_Type__c' => 'Text',
                        'PW_Required__c' => false,
                        'PW_Maps_To_Field__c' => 'PW_Volunteer_Status__c'
                    }
                }
            }
        };
        PW_Intake_Form__c form = (PW_Intake_Form__c) JSON.deserialize(JSON.serialize(stored), PW_Intake_Form__c.class);
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission('Dee Moss', 'dee@example.org');
        sent.answers[0].value = UserInfo.getUserId();
        sent.answers[1].value = 'Active';
        PW_IntakeApplicationsSubmission submission = new PW_IntakeApplicationsSubmission(sent);
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            submission.checkAnswers(form);
            submission.link(new List<Contact>(), AccessLevel.SYSTEM_MODE);
        }
        Assert.isNull(submission.applicant.OwnerId, 'An OwnerId mapping is not applied');
        Assert.areEqual('Applicant', submission.applicant.PW_Volunteer_Status__c, 'Only listed fields are filled');
        Assert.isFalse(PW_IntakeContactFields.allows('OwnerId'), 'Not on the list');
        Assert.isFalse(PW_IntakeContactFields.allows('birthdate'), 'Spelled exactly');
        Assert.isTrue(PW_IntakeContactFields.allows('Birthdate'), 'On the list');
    }

    @IsTest
    static void aMissingRequiredAnswerOrAClosedFormIsRefused() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        update new PW_Intake_Form__c(Id = form.Id, PW_Active__c = false);
        PW_ApplicationSubmissionDto closed = PW_IntakeApplicationsTestData.submission('Dee Moss', 'dee@example.org');
        String closedKey;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            closedKey = refusal(closed);
        }
        Assert.areEqual('PW_Error_Int_Form_Closed', closedKey, 'Closed form');
        update new PW_Intake_Form__c(Id = [SELECT Id FROM PW_Intake_Form__c].Id, PW_Active__c = true);
        PW_ApplicationSubmissionDto unanswered = PW_IntakeApplicationsTestData.submission(
            'Dee Moss',
            'dee@example.org'
        );
        unanswered.answers[0].value = ' ';
        String requiredKey;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            requiredKey = refusal(unanswered);
        }
        Assert.areEqual('PW_Error_Int_Required_Answer', requiredKey, 'Required answer');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Application__c], 'No Application');
        Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE LastName = 'Moss'], 'No Contact');
    }

    @IsTest
    static void fieldsThatDoNotFitAreRefused() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsService.settings.PW_Applications_Per_Day__c = 100;
        PW_Intake_Form__c other = PW_TestDataFactoryIntake.intakeForm().put('PW_Url_Slug__c', 'other-form').insertOne();
        PW_Form_Question__c elsewhere = PW_TestDataFactoryIntake.formQuestion()
            .put('PW_Intake_Form__c', other.Id)
            .put('PW_Question_Text__c', 'Elsewhere')
            .put('PW_Answer_Type__c', 'Text')
            .insertOne();
        Map<String, Id> ids = PW_IntakeApplicationsTestData.questions();
        List<PW_ApplicationSubmissionDto> cases = new List<PW_ApplicationSubmissionDto>();
        cases.add(PW_IntakeApplicationsTestData.submission('Dee Moss', 'not-an-email'));
        cases.add(PW_IntakeApplicationsTestData.submission('D'.repeat(41) + ' Moss', 'dee@example.org'));
        PW_ApplicationSubmissionDto foreign = PW_IntakeApplicationsTestData.submission('Dee Moss', 'dee@example.org');
        foreign.answers.add(PW_IntakeApplicationsTestData.answer(elsewhere.Id, 'Hi'));
        cases.add(foreign);
        PW_ApplicationSubmissionDto badChoice = PW_IntakeApplicationsTestData.submission('Dee Moss', 'dee@example.org');
        badChoice.answers[1].value = 'Monday; Saturday';
        cases.add(badChoice);
        PW_ApplicationSubmissionDto twice = PW_IntakeApplicationsTestData.submission('Dee Moss', 'dee@example.org');
        twice.answers.add(PW_IntakeApplicationsTestData.answer(ids.get(PW_IntakeApplicationsTestData.WHY), 'Again'));
        cases.add(twice);
        PW_ApplicationSubmissionDto badDate = PW_IntakeApplicationsTestData.submission('Dee Moss', 'dee@example.org');
        badDate.answers.add(
            PW_IntakeApplicationsTestData.answer(ids.get(PW_IntakeApplicationsTestData.BIRTHDAY), '04/09/2001')
        );
        cases.add(badDate);
        PW_ApplicationSubmissionDto badFile = PW_IntakeApplicationsTestData.submission('Dee Moss', 'dee@example.org');
        badFile.answers[0].file = new PW_FileInputDto();
        cases.add(badFile);
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            for (PW_ApplicationSubmissionDto sent : cases) {
                Assert.areEqual('PW_Error_Validation', refusal(sent), 'Refused: ' + JSON.serialize(sent).left(120));
            }
            Assert.areEqual('PW_Error_Validation', refusal(null), 'Nothing sent');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Application__c WHERE PW_Intake_Form__c = :form.Id], 'Nothing saved');
    }

    @IsTest
    static void aFilledHoneypotOrATooFastFormSavesNothing() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_ApplicationSubmissionDto honeypot = PW_IntakeApplicationsTestData.submission('Dee Moss', 'dee@example.org');
        honeypot.honeypot = 'http://spam.example';
        PW_ApplicationSubmissionDto tooFast = PW_IntakeApplicationsTestData.submission('Dee Moss', 'dee@example.org');
        // A41 (RT-38): timed from the stamp getPublicForm issued, never from startedAt.
        tooFast.formStamp = PW_IntakeFormStamp.stampFor(form.Id, Datetime.now().addSeconds(-1));
        PW_SubmitResultDto first;
        PW_SubmitResultDto second;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            first = new PW_IntakeApplicationsService().submitApplication(honeypot);
            second = new PW_IntakeApplicationsService().submitApplication(tooFast);
        }
        Assert.isTrue(first.accepted && second.accepted, 'The usual answer');
        Assert.areEqual(PW_IntakeApplicationsService.MESSAGE_RECEIVED, second.messageKey, 'The usual message');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Application__c], 'No Application');
        Assert.areEqual(0, [SELECT COUNT() FROM Contact], 'No Contact');
    }

    @IsTest
    static void tooManyApplicationsFromOneEmailAreRefused() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        String fourth;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            for (Integer i = 0; i < 3; i++) {
                new PW_IntakeApplicationsService()
                    .submitApplication(PW_IntakeApplicationsTestData.submission('Ava Reed', 'ava.reed@example.org'));
            }
            fourth = refusal(PW_IntakeApplicationsTestData.submission('Ava Reed', 'AVA.reed@example.org'));
        }
        Assert.areEqual('PW_Error_Rate_Limited', fourth, 'The fourth is refused');
        Assert.areEqual(3, [SELECT COUNT() FROM PW_Application__c], 'No new Application');
        for (PW_Rate_Limit_Bucket__c bucket : [
            SELECT PW_Bucket_Digest__c
            FROM PW_Rate_Limit_Bucket__c
            WITH SYSTEM_MODE
        ]) {
            Assert.isFalse(bucket.PW_Bucket_Digest__c.contains('ava'), 'A digest, not the email');
            Assert.areEqual(64, bucket.PW_Bucket_Digest__c.length(), 'SHA-256 hex');
        }
    }

    @IsTest
    static void submitApplicationStaysWithinBudget() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer i = 0; i < 97; i++) {
            rows.add(PW_IntakeApplicationsTestData.question(form.Id, 10 + i, 'Question ' + i + '|Text|false'));
        }
        PW_TestDataFactoryIntake.formQuestion().insertRows(rows);
        List<Map<Schema.SObjectField, Object>> lookalikes = new List<Map<Schema.SObjectField, Object>>();
        for (Integer i = 0; i < 200; i++) {
            lookalikes.add(
                new Map<Schema.SObjectField, Object>{
                    Contact.FirstName => 'Cy' + i,
                    Contact.LastName => 'Lane',
                    Contact.Phone => '555-01' + String.valueOf(i).leftPad(2, '0')
                }
            );
        }
        PW_TestDataFactory.createContacts(lookalikes);
        PW_ApplicationSubmissionDto sent = withPhone(
            PW_IntakeApplicationsTestData.submission('Cy Lane', 'cy@example.org'),
            '555-0100'
        );
        sent.answers = new List<PW_AnswerInputDto>();
        for (PW_Form_Question__c row : [SELECT Id, PW_Answer_Type__c FROM PW_Form_Question__c ORDER BY PW_Order__c]) {
            sent.answers.add(
                PW_IntakeApplicationsTestData.answer(
                    row.Id,
                    row.PW_Answer_Type__c == 'Date'
                        ? '2001-04-09'
                        : (row.PW_Answer_Type__c == 'Multi-Select' ? 'Monday' : 'Yes')
                )
            );
        }
        Integer queries;
        Integer dml;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            Test.startTest();
            new PW_IntakeApplicationsService().submitApplication(sent);
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(100, [SELECT COUNT() FROM PW_Application_Answer__c], '100 answers saved');
        Assert.isTrue(queries <= 12, 'SOQL budget 12, used ' + queries);
        Assert.isTrue(dml <= 8, 'DML budget 8, used ' + dml);
        Assert.isTrue(
            [SELECT PW_Possible_Duplicate__c FROM PW_Application__c].PW_Possible_Duplicate__c,
            'Lookalikes flagged'
        );
    }

    @IsTest
    static void aPaperApplicationFindsAHiddenPersonWithoutShowingThem() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        Contact jo = PW_IntakeApplicationsTestData.person('Jo Park', 'jo@example.org', null);
        PW_IntakeApplicationsTestData.person('Jo Parks', null, '555-0142');
        Integer contactsBefore = [SELECT COUNT() FROM Contact];
        PW_ApplicationDetailDto detail;
        PW_ApplicationDetailDto reread;
        List<PW_ApplicationSummaryDto> queue;
        Integer queries;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            Test.startTest();
            detail = new PW_IntakeApplicationsService()
                .submitPaperApplication(
                    withPhone(PW_IntakeApplicationsTestData.submission('Jo Park', 'jo@example.org'), '555-0142')
                );
            queries = Limits.getQueries();
            Test.stopTest();
            reread = new PW_IntakeApplicationsService().getApplicationDetail(detail.summary.applicationId);
            queue = new PW_IntakeApplicationsService().listReviewQueue(null);
        }
        Assert.areEqual(contactsBefore, [SELECT COUNT() FROM Contact], 'No second Contact');
        Assert.areEqual(jo.Id, detail.summary.contactId, 'Linked to the existing person');
        Assert.isTrue(detail.summary.matchedExisting, 'The email matched');
        Assert.isTrue(detail.summary.contactHidden, 'The staff member cannot open them');
        Assert.isNull(detail.summary.contactName, 'No name comes back');
        Assert.isTrue(detail.duplicates.isEmpty(), 'No hidden duplicate comes back');
        Assert.areEqual(0, detail.summary.possibleDuplicates, 'No hidden duplicate is counted');
        Assert.isTrue(reread.summary.contactHidden && reread.summary.contactName == null, 'Hidden in the detail');
        Assert.isTrue(queue[0].contactHidden && queue[0].contactName == null, 'Hidden in the queue');
        Assert.isTrue(queries <= 13, 'SOQL budget 13, used ' + queries);
    }

    @IsTest
    static void aPersonTheStaffMemberCanOpenIsNotHidden() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_ApplicationDetailDto detail;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            PW_IntakeApplicationsTestData.person('Jo Park', 'jo@example.org', null);
            detail = new PW_IntakeApplicationsService()
                .submitPaperApplication(PW_IntakeApplicationsTestData.submission('Jo Park', 'jo@example.org'));
        }
        Assert.isFalse(detail.summary.contactHidden, 'Not hidden');
        Assert.areEqual('Jo Park', detail.summary.contactName, 'The name comes back');
    }
}
