/**
 * Tests for the staff reads and paper applications: submitPaperApplication in user mode with its
 * duplicates and files, the review queue, and the application detail, with budgets.
 */
@IsTest(testFor='ApexClass:PW_IntakeApplicationsService, ApexClass:PW_IntakeApplicationsViews')
private class PW_IntakeApplicationsViewsTest {
    private static PW_ApplicationSubmissionDto withPhone(PW_ApplicationSubmissionDto submission, String phone) {
        submission.phone = phone;
        return submission;
    }

    @IsTest
    static void staffTypeInAPaperApplicationAndSeeTheDuplicates() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        User casey = PW_IntakeApplicationsTestData.coordinator();
        PW_ApplicationDetailDto detail;
        Integer queries;
        Integer dml;
        System.runAs(casey) {
            PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', null);
            Contact reid = PW_IntakeApplicationsTestData.person('Ava Reid', null, '555-0199');
            Test.startTest();
            detail = new PW_IntakeApplicationsService()
                .submitPaperApplication(
                    withPhone(PW_IntakeApplicationsTestData.submission('Ava Reed', 'ava.reed@example.org'), '555-0199')
                );
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(reid.Id, detail.duplicates[0].contactId, 'Ava Reid is a possible duplicate');
        }
        Assert.areEqual('Ava Reed', detail.summary.contactName, 'Linked to Ava Reed');
        Assert.isTrue(detail.summary.matchedExisting, 'A22: the email matched');
        Assert.areEqual(PW_IntakeApplicationsMatches.REASON_PHONE, detail.duplicates[0].matchReason, 'Same phone');
        Assert.areEqual(30, detail.duplicates[0].score, 'Phone score');
        Assert.areEqual(1, detail.summary.possibleDuplicates, 'One possible duplicate');
        Assert.areEqual(2, detail.answers.size(), 'The answers come back');
        PW_Application__c saved = [SELECT PW_Source__c, PW_Status__c, PW_Possible_Duplicate__c FROM PW_Application__c];
        Assert.areEqual('Console', saved.PW_Source__c, 'Typed in by staff');
        Assert.areEqual('Submitted', saved.PW_Status__c, 'Submitted');
        Assert.isTrue(saved.PW_Possible_Duplicate__c, 'Flagged for review');
        Assert.isTrue(queries <= 12, 'SOQL budget 12, used ' + queries);
        Assert.isTrue(dml <= 6, 'DML budget 6, used ' + dml);
    }

    @IsTest
    static void aPaperApplicationKeepsItsFile() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_TestDataFactoryIntake.formQuestion()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    PW_IntakeApplicationsTestData.question(form.Id, 4, 'Your resume|File|true')
                }
            );
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission('Ed Park', 'ed@example.org');
        PW_AnswerInputDto resume = PW_IntakeApplicationsTestData.answer(
            PW_IntakeApplicationsTestData.questions().get('Your resume'),
            null
        );
        resume.file = new PW_FileInputDto();
        resume.file.fileName = 'resume.txt';
        resume.file.fileBase64 = EncodingUtil.base64Encode(Blob.valueOf('Ed Park'));
        sent.answers.add(resume);
        PW_ApplicationDetailDto detail;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            detail = new PW_IntakeApplicationsService().submitPaperApplication(sent);
        }
        PW_AnswerViewDto saved = detail.answers[detail.answers.size() - 1];
        Assert.areEqual('Your resume', saved.questionLabel, 'The file question is last');
        Assert.areEqual('resume.txt', saved.file.fileName, 'The file name');
        Assert.isTrue(saved.file.downloadUrl.endsWith(saved.file.contentVersionId), 'A download link');
    }

    @IsTest
    static void paperApplicationsRunInUserMode() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        String required;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            PW_ApplicationSubmissionDto unanswered = PW_IntakeApplicationsTestData.submission(
                'Dee Moss',
                'dee@example.org'
            );
            unanswered.answers.remove(0);
            try {
                new PW_IntakeApplicationsService().submitPaperApplication(unanswered);
            } catch (PW_Exception error) {
                required = error.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Int_Required_Answer', required, 'Required answer');
        String refused;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            try {
                new PW_IntakeApplicationsService()
                    .submitPaperApplication(PW_IntakeApplicationsTestData.submission('Dee Moss', 'dee@example.org'));
            } catch (PW_Exception error) {
                refused = error.getLabelKey();
            }
        }
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, refused, 'Una Unlisted is refused');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Application__c], 'No Application');
    }

    @IsTest
    static void theQueueListsApplicationsWaitingForADecisionOldestFirst() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        User casey = PW_IntakeApplicationsTestData.coordinator();
        List<PW_ApplicationSummaryDto> rows;
        Integer queries;
        System.runAs(casey) {
            Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', '555-0199');
            Contact ben = PW_IntakeApplicationsTestData.person('Ben Ortiz', 'ben@example.org', null);
            Contact cy = PW_IntakeApplicationsTestData.person('Cy Lane', 'cy@example.org', null);
            PW_IntakeApplicationsTestData.person('Ava Reid', null, '555-0199');
            List<PW_Application__c> apps = PW_IntakeApplicationsTestData.applications(
                form.Id,
                new List<Id>{ ava.Id },
                'Submitted'
            );
            apps.addAll(PW_IntakeApplicationsTestData.applications(form.Id, new List<Id>{ ben.Id }, 'In Review'));
            apps.addAll(PW_IntakeApplicationsTestData.applications(form.Id, new List<Id>{ cy.Id }, 'Approved'));
            update new PW_Application__c(Id = apps[1].Id, PW_Submitted_On__c = Datetime.now().addDays(-5));
            PW_ReviewQueueFilterDto filter = new PW_ReviewQueueFilterDto();
            filter.statuses = new List<String>{ 'Submitted', 'In Review' };
            filter.formId = form.Id;
            filter.programId = form.PW_Program__c;
            Test.startTest();
            rows = new PW_IntakeApplicationsService().listReviewQueue(filter);
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.areEqual(2, rows.size(), 'Only applications waiting for a decision');
        Assert.areEqual('Ben Ortiz', rows[0].contactName, 'Oldest first');
        Assert.areEqual('Ava Reed', rows[1].contactName, 'Then Ava');
        Assert.areEqual(1, rows[1].possibleDuplicates, 'Ava Reid shares the phone');
        Assert.areEqual('Volunteer With Us', rows[0].formName, 'The form');
        Assert.isTrue(queries <= 3, 'SOQL budget 3, used ' + queries);
    }

    @IsTest
    static void theQueueChecksItsFilter() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        String refused;
        List<PW_ApplicationSummaryDto> waiting;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            PW_ReviewQueueFilterDto filter = new PW_ReviewQueueFilterDto();
            filter.statuses = new List<String>{ 'Lost' };
            try {
                new PW_IntakeApplicationsService().listReviewQueue(filter);
            } catch (PW_Exception error) {
                refused = error.getLabelKey();
            }
            waiting = new PW_IntakeApplicationsService().listReviewQueue(null);
        }
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, refused, 'Unknown status');
        Assert.isTrue(waiting.isEmpty(), 'None waiting');
        String noAccess;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            try {
                new PW_IntakeApplicationsService().listReviewQueue(null);
            } catch (PW_Exception error) {
                noAccess = error.getLabelKey();
            }
        }
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, noAccess, 'No access');
    }

    @IsTest
    static void theDetailHasTheAnswersInOrderAndTheDuplicates() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        Map<String, Id> ids = PW_IntakeApplicationsTestData.questions();
        PW_ApplicationDetailDto detail;
        Integer queries;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', '555-0199');
            Contact reid = PW_IntakeApplicationsTestData.person('Ava Reid', null, '555-0199');
            PW_Application__c app = PW_IntakeApplicationsTestData.applications(
                form.Id,
                new List<Id>{ ava.Id },
                'Submitted'
            )[0];
            PW_TestDataFactoryIntake.applicationAnswer()
                .insertRows(
                    new List<Map<Schema.SObjectField, Object>>{
                        new Map<Schema.SObjectField, Object>{
                            PW_Application_Answer__c.PW_Application__c => app.Id,
                            PW_Application_Answer__c.PW_Form_Question__c => ids.get(PW_IntakeApplicationsTestData.DAYS),
                            PW_Application_Answer__c.PW_Question_Text__c => PW_IntakeApplicationsTestData.DAYS,
                            PW_Application_Answer__c.PW_Answer_Text__c => 'Monday'
                        },
                        new Map<Schema.SObjectField, Object>{
                            PW_Application_Answer__c.PW_Application__c => app.Id,
                            PW_Application_Answer__c.PW_Question_Text__c => 'A deleted question',
                            PW_Application_Answer__c.PW_Answer_Text__c => 'Old'
                        },
                        new Map<Schema.SObjectField, Object>{
                            PW_Application_Answer__c.PW_Application__c => app.Id,
                            PW_Application_Answer__c.PW_Form_Question__c => ids.get(PW_IntakeApplicationsTestData.WHY),
                            PW_Application_Answer__c.PW_Question_Text__c => PW_IntakeApplicationsTestData.WHY,
                            PW_Application_Answer__c.PW_Answer_Text__c => 'I like to help'
                        }
                    }
                );
            Test.startTest();
            detail = new PW_IntakeApplicationsService().getApplicationDetail(app.Id);
            queries = Limits.getQueries();
            Test.stopTest();
            Assert.areEqual(reid.Id, detail.duplicates[0].contactId, 'Ava Reid');
        }
        Assert.areEqual('I like to help', detail.answers[0].value, 'Form Question order');
        Assert.areEqual('Monday', detail.answers[1].value, 'Then the next question');
        Assert.areEqual('Old', detail.answers[2].value, 'A deleted question last');
        Assert.isTrue(queries <= 5, 'SOQL budget 5, used ' + queries);
    }

    @IsTest
    static void theDetailOfSomethingThatIsNotAnApplicationIsNotFound() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        List<String> keys = new List<String>();
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', null);
            PW_Application__c app = PW_IntakeApplicationsTestData.applications(
                form.Id,
                new List<Id>{ ava.Id },
                'Submitted'
            )[0];
            delete app;
            for (Id applicationId : new List<Id>{ app.Id, ava.Id, null }) {
                try {
                    new PW_IntakeApplicationsService().getApplicationDetail(applicationId);
                } catch (PW_Exception error) {
                    keys.add(error.getLabelKey());
                }
            }
        }
        Assert.areEqual(
            new List<String>{ 'PW_Error_Not_Found', 'PW_Error_Not_Found', 'PW_Error_Not_Found' },
            keys,
            'Not found'
        );
    }
}
