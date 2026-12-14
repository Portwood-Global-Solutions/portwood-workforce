/**
 * Tests A41's file rules for Intake (RT-31, RT-32): the public form takes only PDF, PNG, JPEG, GIF,
 * and HEIC files, judged by their first bytes, and saves them under a name Portwood sets; a file is
 * taken only on a File question; a required File question needs a file and a required text
 * question needs text; and the largest submission the contract allows is checked within the heap.
 */
@IsTest(
    testFor='ApexClass:PW_IntakeApplicationsSubmission, ApexClass:PW_IntakeApplicationsAnswers, ApexClass:PW_FileTypes, ApexClass:PW_IntakeApplicationsFiles'
)
private class PW_IntakeFileAnswersTest {
    private static final String PDF_BYTES = '%PDF-1.7\n%%EOF';

    private static PW_AnswerInputDto fileAnswer(Id questionId, String fileName, Blob content) {
        PW_AnswerInputDto answer = PW_IntakeApplicationsTestData.answer(questionId, null);
        answer.file = new PW_FileInputDto();
        answer.file.fileName = fileName;
        answer.file.fileBase64 = EncodingUtil.base64Encode(content);
        return answer;
    }

    // Call it inside System.runAs as the site guest.
    private static String refusal(PW_ApplicationSubmissionDto sent) {
        try {
            new PW_IntakeApplicationsService().submitApplication(sent);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void aRealPdfNamedExeIsSavedUnderTheNamePortwoodSets() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.withResume(
            form.Id,
            'Ivy Hall',
            'ivy@example.org'
        );
        Id resumeId = PW_IntakeApplicationsTestData.questions().get('Your resume');
        sent.answers.remove(sent.answers.size() - 1);
        sent.answers.add(fileAnswer(resumeId, 'resume.exe', Blob.valueOf(PDF_BYTES)));
        String answer;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            answer = refusal(sent);
        }
        Assert.isNull(answer, 'Taken');
        String applicationNumber = [SELECT Name FROM PW_Application__c].Name;
        Id documentId = [SELECT PW_File_Id__c FROM PW_Application_Answer__c WHERE PW_File_Id__c != NULL].PW_File_Id__c;
        ContentVersion saved = [
            SELECT Title, PathOnClient, FileExtension
            FROM ContentVersion
            WHERE ContentDocumentId = :documentId
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Your resume ' + applicationNumber, saved.Title, 'The question and the application number');
        Assert.areEqual('pdf', saved.FileExtension, 'The extension of the type found');
        Assert.isFalse(saved.PathOnClient.containsIgnoreCase('exe'), 'Never the uploaded name');
    }

    @IsTest
    static void anHtmlPageNamedPdfIsRefusedAndNothingIsSaved() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.withResume(
            form.Id,
            'Ivy Hall',
            'ivy@example.org'
        );
        Id resumeId = PW_IntakeApplicationsTestData.questions().get('Your resume');
        sent.answers.remove(sent.answers.size() - 1);
        sent.answers.add(fileAnswer(resumeId, 'resume.pdf', Blob.valueOf('<html><script>alert(1)</script></html>')));
        String answer;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            answer = refusal(sent);
        }
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, answer, 'PW_Error_Validation, with nothing about the file');
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion], 'No file');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Application__c], 'No application');
    }

    @IsTest
    static void aFileOnALongTextQuestionIsRefused() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        Id whyId = PW_IntakeApplicationsTestData.questions().get(PW_IntakeApplicationsTestData.WHY);
        PW_ApplicationSubmissionDto onlyAFile = PW_IntakeApplicationsTestData.submission('Ivy Hall', 'ivy@example.org');
        onlyAFile.answers[0] = fileAnswer(whyId, 'notes.pdf', Blob.valueOf(PDF_BYTES));
        PW_ApplicationSubmissionDto textAndAFile = PW_IntakeApplicationsTestData.submission(
            'Ivy Hall',
            'ivy2@example.org'
        );
        textAndAFile.answers[0].file = fileAnswer(whyId, 'notes.pdf', Blob.valueOf(PDF_BYTES)).file;
        List<String> answers = new List<String>();
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            answers.add(refusal(onlyAFile));
            answers.add(refusal(textAndAFile));
        }
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, answers[0], 'A file alone on a Long Text question');
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, answers[1], 'Text with a file on a Long Text question');
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion], 'No file');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Application__c], 'No application');
    }

    @IsTest
    static void aRequiredFileQuestionNeedsAFile() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.withResume(
            form.Id,
            'Ivy Hall',
            'ivy@example.org'
        );
        PW_AnswerInputDto resume = sent.answers[sent.answers.size() - 1];
        resume.file = null;
        resume.value = 'I will bring it on the day';
        String answer;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            answer = refusal(sent);
        }
        Assert.areEqual('PW_Error_Int_Required_Answer', answer, 'Text does not answer a File question');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Application__c], 'No application');
    }

    @IsTest
    static void theMostFileAnswersTheContractAllowsAreCheckedWithinTheHeap() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        Integer fileQuestions = PW_IntakeApplicationsSubmission.MAX_ANSWERS - 2;
        for (Integer i = 0; i < fileQuestions; i++) {
            rows.add(PW_IntakeApplicationsTestData.question(form.Id, 10 + i, 'File ' + i + '|File|false'));
        }
        PW_TestDataFactoryIntake.formQuestion().insertRows(rows);
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission('Ivy Hall', 'ivy@example.org');
        Blob picture = EncodingUtil.convertFromHex('89504e470d0a1a0a' + '00'.repeat(20000));
        for (PW_Form_Question__c question : [
            SELECT Id
            FROM PW_Form_Question__c
            WHERE PW_Answer_Type__c = 'File'
            ORDER BY PW_Order__c
        ]) {
            sent.answers.add(fileAnswer(question.Id, 'photo.png', picture));
        }
        Assert.areEqual(PW_IntakeApplicationsSubmission.MAX_ANSWERS, sent.answers.size(), 'As many answers as allowed');
        PW_IntakeApplicationsSubmission submission = new PW_IntakeApplicationsSubmission(sent);
        Integer before;
        Integer used;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            before = Limits.getHeapSize();
            submission.checkAnswers(PW_IntakeApplicationsSystem.formBySlug(PW_IntakeApplicationsTestData.SLUG));
            used = Limits.getHeapSize() - before;
        }
        Assert.isTrue(Limits.getHeapSize() < Limits.getLimitHeapSize(), 'Within the heap');
        Assert.isTrue(used < 500000, 'Checking 98 files read only their first bytes; used ' + used);
    }

    // A writer that saves as the user but cannot find the files again, as the site guest could not
    // before the INT-013 fix.
    private class FilesNotFound implements PW_IntakeApplicationsSubmission.Writer {
        private final PW_IntakeApplicationsSubmission.UserWriter saves = new PW_IntakeApplicationsSubmission.UserWriter();

        /**
         * Saves as the user.
         * @param records the records
         */
        public void insertAll(List<SObject> records) {
            saves.insertAll(records);
        }

        /**
         * Saves the new Contact as the user.
         * @param person the new Contact
         * @return what happened
         */
        public PW_IntakeApplicationsNewPerson.Result insertPerson(Contact person) {
            return saves.insertPerson(person);
        }

        /**
         * Keeps what was typed, as the user writer does.
         * @param application the saved application
         * @param typed what was sent
         */
        public void keepAsSent(PW_Application__c application, PW_ApplicationSubmissionDto typed) {
            saves.keepAsSent(application, typed);
        }

        /**
         * Finds nothing, as the site guest found nothing before the fix.
         * @param applicationId the application
         * @return no documents
         */
        public Map<Id, Id> documentsByVersion(Id applicationId) {
            return new Map<Id, Id>();
        }
    }

    @IsTest
    static void aFileThatCannotBeFoundAgainStopsTheSaveAtTheFilesStep() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.withResume(
            form.Id,
            'Ivy Hall',
            'ivy@example.org'
        );
        PW_IntakeApplicationsSubmission application = new PW_IntakeApplicationsSubmission(sent);
        String failure;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            application.checkAnswers(new PW_IntakeApplicationsSelector().formBySlug(sent.formSlug));
            application.link(PW_IntakeApplicationsSystem.candidatesFor(application.person()), AccessLevel.USER_MODE);
            try {
                application.save(new FilesNotFound(), 'Console');
            } catch (PW_IntakeApplicationsNewPerson.SaveFailedException error) {
                failure = error.getMessage();
            }
        }
        Assert.areEqual(PW_IntakeApplicationsFiles.FILE_NOT_LINKED, failure, 'A named failure, not a null');
        Assert.areEqual('files', application.step, 'At the files step');
    }

    @IsTest
    static void staffFindTheFilesOfAPaperApplication() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.withResume(
            form.Id,
            'Ivy Hall',
            'ivy@example.org'
        );
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            new PW_IntakeApplicationsService().submitPaperApplication(sent);
        }
        Id documentId = [
            SELECT PW_File_Id__c
            FROM PW_Application_Answer__c
            WHERE PW_File_Id__c != NULL
            WITH SYSTEM_MODE
        ]
        .PW_File_Id__c;
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM ContentVersion WHERE ContentDocumentId = :documentId WITH SYSTEM_MODE],
            'The answer points at the saved file'
        );
    }
}
