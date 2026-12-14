/**
 * INT-010 red team pass over Intake.submitApplication, the public Apply path, and one decision rule
 * found on the way (findings INT-RT-01 to INT-RT-06; INT-RT-07, the duplicate rule, shows only in a live org and is
 * caught by tests/regression/api/int/INT-002.spec.ts). Each rt method asserts the secure behavior, so
 * it FAILS until its finding is fixed in INT-002's files; after that it stays as a regression test
 * (move it into the owning package with the fix). Each guard method is an attack that was tried and
 * held, kept so it keeps holding.
 *
 * Records come from PW_TestDataFactory, through INT-002's shared PW_IntakeApplicationsTestData.
 */
@IsTest(
    testFor='ApexClass:PW_IntakeApplicationsService, ApexClass:PW_IntakeApplicationsSubmission, ApexClass:PW_IntakeApplicationsAnswers, ApexClass:PW_IntakeApplicationsSelector, ApexClass:PW_IntakeApplicationsDecisions'
)
private class PW_RedTeamIntakeTest {
    private static String refusal(PW_ApplicationSubmissionDto submission) {
        try {
            new PW_IntakeApplicationsService().submitApplication(submission);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_AnswerInputDto fileAnswer(Id questionId, String fileName, String content) {
        PW_AnswerInputDto answer = PW_IntakeApplicationsTestData.answer(questionId, null);
        answer.file = new PW_FileInputDto();
        answer.file.fileName = fileName;
        answer.file.fileBase64 = EncodingUtil.base64Encode(Blob.valueOf(content));
        return answer;
    }

    /**
     * INT-RT-01: a File answer is taken whatever the file is. An HTML page, an SVG with script, or a
     * program is saved as a ContentVersion on the application, where a reviewer opens it from the
     * Console. The public path should take only document and picture types.
     */
    @IsTest
    static void rtFileAnswersTakeOnlyDocumentAndPictureTypes() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.withResume(form.Id, 'Ivy Hall', 'ivy@example.org');
        Id resumeId = PW_IntakeApplicationsTestData.questions().get('Your resume');
        Map<String, String> attacks = new Map<String, String>{
            'resume.html' => '<html><body><script>alert(1)</script></body></html>',
            'resume.svg' => '<svg xmlns="http://www.w3.org/2000/svg" onload="alert(1)"/>',
            'resume.exe' => 'MZ this is a program',
            'resume.pdf.js' => 'alert(1)'
        };
        List<String> taken = new List<String>();
        Integer i = 0;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            for (String fileName : attacks.keySet()) {
                PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission(
                    'Ivy Hall',
                    'ivy' + i++ + '@example.org'
                );
                sent.answers.add(fileAnswer(resumeId, fileName, attacks.get(fileName)));
                if (refusal(sent) == null) {
                    taken.add(fileName);
                }
            }
        }
        Assert.areEqual(new List<String>(), taken, 'INT-RT-01: these file types were saved from the public form');
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion], 'No file saved');
    }

    /**
     * INT-RT-02: a file sent with an answer to a question that is not a File question is saved, and
     * it counts as the answer to a required text question. A bot can attach files to any question.
     */
    @IsTest
    static void rtAFileIsTakenOnlyForAFileQuestion() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        Map<String, Id> ids = PW_IntakeApplicationsTestData.questions();
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission('Ivy Hall', 'ivy@example.org');
        sent.answers = new List<PW_AnswerInputDto>{
            fileAnswer(ids.get(PW_IntakeApplicationsTestData.WHY), 'notes.txt', 'not a long text answer')
        };
        String answer;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            answer = refusal(sent);
        }
        Assert.isNotNull(answer, 'INT-RT-02: a file on a Long Text question was taken as its answer');
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion], 'No file saved');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Application__c], 'No application saved');
    }

    /**
     * INT-RT-03: CLAUDE.md asks that known and unknown emails get the same answer and the same
     * timing. The answer is the same, but an unknown email inserts a Contact (and, with Make
     * Households on, a household) while a known one does not, so the known one comes back faster
     * and the timing tells whether an email is in the org. Measured as database work, the way the
     * rate limiter's RT-13 fix measures it.
     */
    @IsTest
    static void rtKnownAndUnknownEmailsDoTheSameDatabaseWork() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', null);
        PW_ApplicationSubmissionDto known = PW_IntakeApplicationsTestData.submission(
            'Ava Reed',
            'ava.reed@example.org'
        );
        PW_ApplicationSubmissionDto unknown = PW_IntakeApplicationsTestData.submission(
            'New Person',
            'new.person@example.org'
        );
        Integer knownDml;
        Integer knownRows;
        Integer unknownDml;
        Integer unknownRows;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            Integer dml = Limits.getDmlStatements();
            Integer rows = Limits.getDmlRows();
            new PW_IntakeApplicationsService().submitApplication(known);
            knownDml = Limits.getDmlStatements() - dml;
            knownRows = Limits.getDmlRows() - rows;
            dml = Limits.getDmlStatements();
            rows = Limits.getDmlRows();
            new PW_IntakeApplicationsService().submitApplication(unknown);
            unknownDml = Limits.getDmlStatements() - dml;
            unknownRows = Limits.getDmlRows() - rows;
        }
        Assert.areEqual(
            knownDml + '/' + knownRows,
            unknownDml + '/' + unknownRows,
            'INT-RT-03: DML statements/rows differ between a known and an unknown email'
        );
    }

    /**
     * INT-RT-04: the Contacts that may be the applicant are read with Email OR Phone OR Last Name,
     * oldest first, at most 1000. With more than 1000 Contacts sharing the applicant's last name
     * (a common name in a large org, or Contacts an attacker made through this same form), the
     * Contact that has the applicant's email is cut off, so a second Contact is made for a person
     * already in the org, and Matched an Existing Person is wrong.
     */
    @IsTest
    static void rtAnEmailMatchIsFoundWhateverTheLastNameCrowd() {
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
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            new PW_IntakeApplicationsService()
                .submitApplication(PW_IntakeApplicationsTestData.submission('Ava Reed', 'ava.reed@example.org'));
        }
        Test.stopTest();
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM Contact WHERE Email = 'ava.reed@example.org'],
            'INT-RT-04: a second Contact was made for an email already in the org'
        );
        Assert.areEqual(ava.Id, [SELECT PW_Contact__c FROM PW_Application__c].PW_Contact__c, 'Linked to Ava');
    }

    /**
     * Guard: the contract budget for submitApplication is 6000 KB of heap, and the contract lets a
     * submission carry 100 answers of up to 32768 characters each; such a submission is answered
     * within the budget, not with an unexpected error.
     */
    @IsTest
    static void guardTheLargestSubmissionTheContractAllowsFitsTheHeap() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer i = 0; i < 97; i++) {
            rows.add(PW_IntakeApplicationsTestData.question(form.Id, 10 + i, 'Story ' + i + '|Long Text|false'));
        }
        PW_TestDataFactoryIntake.formQuestion().insertRows(rows);
        String longest = 'x'.repeat(32768);
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission('Lou Long', 'lou@example.org');
        sent.answers = new List<PW_AnswerInputDto>();
        for (PW_Form_Question__c row : [SELECT Id, PW_Answer_Type__c FROM PW_Form_Question__c ORDER BY PW_Order__c]) {
            String value = row.PW_Answer_Type__c == 'Long Text' ? longest : null;
            value = row.PW_Answer_Type__c == 'Date' ? '2001-04-09' : value;
            value = row.PW_Answer_Type__c == 'Multi-Select' ? 'Monday' : value;
            sent.answers.add(PW_IntakeApplicationsTestData.answer(row.Id, value));
        }
        Integer heap;
        String answer;
        Test.startTest();
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            try {
                new PW_IntakeApplicationsService().submitApplication(sent);
                heap = Limits.getHeapSize();
            } catch (Exception error) {
                answer = error.getTypeName() + ': ' + error.getMessage();
            }
        }
        Test.stopTest();
        Assert.isNull(answer, 'The largest allowed submission failed');
        Assert.isTrue(heap <= 6000 * 1024, 'Heap budget 6000 KB, used ' + (heap / 1024) + ' KB');
    }

    /**
     * INT-RT-05: contract A36 says approving a person whose Volunteer Status is Do Not Place answers
     * PW_Error_Int_Do_Not_Place for that application, which stays as it was and sends nothing, while
     * the rest go on. The decision is saved as Approved and the welcome email is sent.
     */
    @IsTest
    static void rtADoNotPlacePersonIsNotApproved() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        List<PW_RecordResultDto> results;
        Contact barred;
        List<PW_Application__c> applications;
        // Casey makes the records, as the Decisions tests do, so Casey may edit them.
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            barred = PW_TestDataFactory.contact()
                .put('FirstName', 'Bo')
                .put('LastName', 'Barred')
                .withEmail('bo@example.org')
                .withVolunteerStatus('Do Not Place')
                .insertOne();
            List<Id> people = PW_IntakeApplicationsTestData.people(1);
            people.add(0, barred.Id);
            applications = PW_IntakeApplicationsTestData.applications(form.Id, people, 'Submitted');
            PW_ReviewDecisionDto decision = new PW_ReviewDecisionDto();
            decision.applicationIds = new List<Id>{ applications[0].Id, applications[1].Id };
            decision.outcome = 'Approved';
            decision.note = 'Welcome aboard.';
            results = new PW_IntakeApplicationsService().decideApplications(decision);
        }
        Assert.areEqual(
            'PW_Error_Int_Do_Not_Place',
            results[0].errorKey,
            'INT-RT-05: Do Not Place answered ' + JSON.serialize(results)
        );
        Assert.isTrue(results[1].success, 'The other application goes on');
        Assert.areEqual(
            'Submitted',
            [SELECT PW_Status__c FROM PW_Application__c WHERE Id = :applications[0].Id].PW_Status__c,
            'INT-RT-05: the Do Not Place application changed'
        );
        for (PW_TemplatedSendDto send : recorder.sent) {
            Assert.areNotEqual(barred.Id, send.contactId, 'INT-RT-05: a welcome email went to a Do Not Place person');
        }
    }

    /**
     * INT-RT-06: contract A36 says a paper application matches the Contact in system mode, as the
     * public form does, so it never makes a second Contact for someone the staff member cannot open.
     * PW_IntakeApplicationsService.submitPaperApplication matches through the user-mode selector, so
     * a coordinator who cannot open the existing Contact (in a new org, every Contact the public form
     * made) creates a second one with the same email.
     */
    @IsTest
    static void rtAPaperApplicationNeverMakesASecondContactForTheSameEmail() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', null);
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission('Ava Reed', 'ava.reed@example.org');
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            new PW_IntakeApplicationsService().submitPaperApplication(sent);
        }
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM Contact WHERE Email = 'ava.reed@example.org'],
            'INT-RT-06: the paper application made a second Contact for the same email'
        );
    }

    /**
     * Guard: an application sent with someone's email, a new phone, and a mapped answer never
     * rewrites that person's Contact, even though the public path saves in system mode.
     */
    @IsTest
    static void guardAnApplicationNeverChangesAnExistingContact() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', '555-0100');
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission('Ava Reed', 'ava.reed@example.org');
        sent.phone = '555-0199';
        sent.answers.add(
            PW_IntakeApplicationsTestData.answer(
                PW_IntakeApplicationsTestData.questions().get(PW_IntakeApplicationsTestData.BIRTHDAY),
                '1990-01-01'
            )
        );
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            new PW_IntakeApplicationsService().submitApplication(sent);
        }
        Contact after = [SELECT Phone, Birthdate FROM Contact WHERE Id = :ava.Id];
        Assert.areEqual('555-0100', after.Phone, 'An application never changes an existing Contact');
        Assert.isNull(after.Birthdate, 'A mapped answer fills only a new Contact');
    }

    /**
     * Guard: one more character than the contract allows in any field or answer is refused, and
     * nothing is saved.
     */
    @IsTest
    static void guardOversizedFieldsAreRefused() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        Map<String, Id> ids = PW_IntakeApplicationsTestData.questions();
        List<PW_ApplicationSubmissionDto> attacks = new List<PW_ApplicationSubmissionDto>();
        for (Integer i = 0; i < 6; i++) {
            attacks.add(PW_IntakeApplicationsTestData.submission('Ivy Hall', 'ivy@example.org'));
        }
        attacks[0].firstName = 'f'.repeat(41);
        attacks[1].lastName = 'l'.repeat(81);
        attacks[2].email = 'e'.repeat(69) + '@example.org';
        attacks[3].phone = '5'.repeat(41);
        attacks[4].answers[0] = PW_IntakeApplicationsTestData.answer(
            ids.get(PW_IntakeApplicationsTestData.WHY),
            'w'.repeat(32769)
        );
        attacks[5].formSlug = 's'.repeat(61);
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            for (Integer i = 0; i < attacks.size(); i++) {
                Assert.areEqual('PW_Error_Validation', refusal(attacks[i]), 'Case ' + i + ' is refused');
            }
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Application__c], 'Nothing saved');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Application_Answer__c], 'No answer saved');
    }
}
