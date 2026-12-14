/**
 * Tests for PW_IntakeFormsService: the public form by web address, the Form Builder list, saving a
 * draft with its questions, publishing, and every refusal the contract names.
 */
@IsTest(testFor='ApexClass:PW_IntakeFormsService')
private class PW_IntakeFormsServiceTest {
    private static User admin() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static PW_Intake_Form__c volunteerWithUs(Boolean active) {
        PW_Intake_Form__c form = PW_TestDataFactoryIntake.intakeForm()
            .put('Name', 'Volunteer With Us')
            .put('PW_Url_Slug__c', 'volunteer-with-us')
            .put('PW_Active__c', active)
            .insertOne();
        PW_TestDataFactoryIntake.formQuestion()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Form_Question__c.PW_Intake_Form__c => form.Id,
                        PW_Form_Question__c.PW_Order__c => 3,
                        PW_Form_Question__c.PW_Question_Text__c => 'Days you can come',
                        PW_Form_Question__c.PW_Answer_Type__c => 'Multi-Select',
                        PW_Form_Question__c.PW_Options__c => 'Monday\nSaturday'
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Form_Question__c.PW_Intake_Form__c => form.Id,
                        PW_Form_Question__c.PW_Order__c => 1,
                        PW_Form_Question__c.PW_Question_Text__c => 'Why do you want to help?',
                        PW_Form_Question__c.PW_Answer_Type__c => 'Long Text',
                        PW_Form_Question__c.PW_Required__c => true
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Form_Question__c.PW_Intake_Form__c => form.Id,
                        PW_Form_Question__c.PW_Order__c => 2,
                        PW_Form_Question__c.PW_Question_Text__c => 'Your birthday',
                        PW_Form_Question__c.PW_Answer_Type__c => 'Date',
                        PW_Form_Question__c.PW_Maps_To_Field__c => 'Birthdate'
                    }
                }
            );
        return form;
    }

    private static PW_FormQuestionViewDto question(String label, String questionType, Integer sortOrder) {
        PW_FormQuestionViewDto question = new PW_FormQuestionViewDto();
        question.label = label;
        question.questionType = questionType;
        question.required = false;
        question.sortOrder = sortOrder;
        question.options = new List<String>();
        return question;
    }

    private static PW_IntakeFormDraftDto tutorDraft() {
        PW_IntakeFormDraftDto draft = new PW_IntakeFormDraftDto();
        draft.name = 'Tutor Application';
        draft.slug = 'tutor-application';
        draft.autoApprove = false;
        PW_FormQuestionViewDto subjects = question('Subjects you can teach', 'Multi-Select', 1);
        subjects.required = true;
        subjects.options = new List<String>{ 'Math', 'Reading', 'Science' };
        PW_FormQuestionViewDto phone = question('Your phone', 'Phone', 2);
        phone.mapsToField = 'MobilePhone';
        draft.questions = new List<PW_FormQuestionViewDto>{ subjects, phone };
        return draft;
    }

    private static String refusalOnSave(PW_IntakeFormDraftDto draft) {
        try {
            new PW_IntakeFormsService().saveFormDraft(draft);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void servesAnActiveFormByItsWebAddress() {
        volunteerWithUs(true);
        PW_IntakeFormViewDto view;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            view = new PW_IntakeFormsService().getPublicForm('volunteer-with-us');
        }
        Assert.areEqual('Volunteer With Us', view.name, 'The form');
        Assert.isTrue(view.active, 'Active');
        Assert.areEqual(3, view.questions.size(), 'Three questions');
        Assert.areEqual('Why do you want to help?', view.questions[0].label, 'In order');
        Assert.isTrue(view.questions[0].required, 'Required flag');
        Assert.areEqual('Date', view.questions[1].questionType, 'Type');
        Assert.areEqual('Birthdate', view.questions[1].mapsToField, 'Contact field');
        Assert.areEqual(new List<String>{ 'Monday', 'Saturday' }, view.questions[2].options, 'Choices');
    }

    @IsTest
    static void aClosedOrUnknownAddressGetsTheSameAnswer() {
        PW_TestDataFactoryIntake.intakeForm().put('PW_Url_Slug__c', 'old-form').put('PW_Active__c', false).insertOne();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            for (String slug : new List<String>{ 'old-form', 'no-such-form', '', 'x'.repeat(61) }) {
                String key;
                try {
                    new PW_IntakeFormsService().getPublicForm(slug);
                } catch (PW_Exception error) {
                    key = error.getLabelKey();
                }
                Assert.areEqual('PW_Error_Int_Form_Closed', key, 'Closed for "' + slug + '"');
            }
        }
    }

    @IsTest
    static void servesTwoHundredQuestionsWithinBudget() {
        PW_Intake_Form__c form = volunteerWithUs(true);
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer index = 0; index < 197; index++) {
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Form_Question__c.PW_Intake_Form__c => form.Id,
                    PW_Form_Question__c.PW_Order__c => 10 + index
                }
            );
        }
        PW_TestDataFactoryIntake.formQuestion().insertRows(rows);
        // The form stamp key is made once per org, on first use (A41, RT-38); make it before measuring.
        PW_IntakeFormStamp.issue(form.Id);
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            PW_IntakeFormViewDto view = new PW_IntakeFormsService().getPublicForm('volunteer-with-us');
            Assert.isTrue(Limits.getQueries() <= 2, 'At most 2 queries: ' + Limits.getQueries());
            Assert.areEqual(0, Limits.getDmlStatements(), 'No DML');
            Test.stopTest();
            Assert.areEqual(200, view.questions.size(), 'Every question');
            Assert.areEqual(206, view.questions[199].sortOrder, 'In order');
        }
    }

    @IsTest
    static void listsFormsForTheFormBuilder() {
        User andy = admin();
        volunteerWithUs(true);
        PW_TestDataFactoryIntake.intakeForm().put('Name', 'Event Helpers').put('PW_Active__c', false).insertOne();
        List<PW_IntakeFormViewDto> views;
        System.runAs(andy) {
            views = new PW_IntakeFormsService().listForms();
        }
        Assert.areEqual(2, views.size(), 'Both forms');
        Assert.areEqual('Event Helpers', views[0].name, 'By name');
        Assert.isFalse(views[0].active, 'Closed');
        Assert.areEqual(3, views[1].questions.size(), 'With questions');
        Assert.isTrue(views[1].active, 'Open');
    }

    @IsTest
    static void listFormsRunsInUserMode() {
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        volunteerWithUs(true);
        System.runAs(una) {
            String key;
            try {
                new PW_IntakeFormsService().listForms();
            } catch (PW_Exception error) {
                key = error.getLabelKey();
            }
            Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, key, 'No Portwood access');
        }
    }

    @IsTest
    static void savesANewFormClosedWithItsQuestions() {
        User andy = admin();
        Id foodBank = PW_TestDataFactoryPrograms.program().insertOne().Id;
        PW_IntakeFormDraftDto draft = tutorDraft();
        draft.programId = foodBank;
        PW_IntakeFormViewDto view;
        System.runAs(andy) {
            view = new PW_IntakeFormsService().saveFormDraft(draft);
        }
        Assert.isNotNull(view.formId, 'Saved');
        Assert.areEqual('tutor-application', view.slug, 'Its address');
        Assert.isFalse(view.active, 'A new form starts closed');
        Assert.areEqual(foodBank, view.programId, 'Its program');
        PW_Intake_Form__c saved = [
            SELECT
                Name,
                PW_Active__c,
                PW_Purpose__c,
                (SELECT PW_Maps_To_Field__c, PW_Options__c FROM PW_Questions__r ORDER BY PW_Order__c)
            FROM PW_Intake_Form__c
            WHERE Id = :view.formId
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Tutor Application', saved.Name, 'Name');
        Assert.areEqual('Volunteer Application', saved.PW_Purpose__c, 'A sensible purpose');
        Assert.areEqual(2, saved.PW_Questions__r.size(), 'Two questions');
        Assert.areEqual('Math\nReading\nScience', saved.PW_Questions__r[0].PW_Options__c, 'Choices, one per line');
        Assert.areEqual('MobilePhone', saved.PW_Questions__r[1].PW_Maps_To_Field__c, 'Fills Mobile');
    }

    @IsTest
    static void savingAgainEditsKeepsAndRemovesQuestions() {
        User andy = admin();
        PW_Intake_Form__c form = volunteerWithUs(true);
        System.runAs(andy) {
            PW_IntakeFormsService service = new PW_IntakeFormsService();
            PW_IntakeFormViewDto before = service.listForms()[0];
            PW_IntakeFormDraftDto draft = new PW_IntakeFormDraftDto();
            draft.formId = form.Id;
            draft.name = 'Volunteer With Us Today';
            draft.slug = 'volunteer-with-us';
            draft.autoApprove = true;
            PW_FormQuestionViewDto kept = before.questions[0];
            kept.label = 'Why do you want to help us?';
            draft.questions = new List<PW_FormQuestionViewDto>{ kept, question('Your town', 'Text', 5) };
            PW_IntakeFormViewDto after = service.saveFormDraft(draft);
            Assert.areEqual('Volunteer With Us Today', after.name, 'Renamed');
            Assert.isTrue(after.active, 'Saving does not close an open form');
            Assert.isTrue(after.autoApprove, 'Auto approve');
            Assert.areEqual(2, after.questions.size(), 'One kept, one added, two removed');
            Assert.areEqual(kept.questionId, after.questions[0].questionId, 'The same question');
            Assert.areEqual('Why do you want to help us?', after.questions[0].label, 'Edited');
        }
    }

    @IsTest
    static void refusesATakenWebAddress() {
        User andy = admin();
        volunteerWithUs(true);
        PW_IntakeFormDraftDto draft = tutorDraft();
        draft.name = 'Copy Form';
        draft.slug = 'volunteer-with-us';
        System.runAs(andy) {
            Assert.areEqual('PW_Error_Int_Slug_Taken', refusalOnSave(draft), 'Taken');
        }
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Intake_Form__c WHERE Name = 'Copy Form' WITH SYSTEM_MODE],
            'Nothing saved'
        );
    }

    @IsTest
    static void refusesAQuestionThatFillsAFieldPortwoodCannotFill() {
        User andy = admin();
        PW_IntakeFormDraftDto draft = tutorDraft();
        draft.questions[1].mapsToField = 'OwnerId';
        System.runAs(andy) {
            Assert.areEqual('PW_Error_Int_Bad_Field_Map', refusalOnSave(draft), 'Owner is not a form field');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Intake_Form__c WITH SYSTEM_MODE], 'Nothing saved');
    }

    @IsTest
    static void refusesADraftThatIsNotComplete() {
        User andy = admin();
        PW_IntakeFormDraftDto blankName = tutorDraft();
        blankName.name = ' ';
        PW_IntakeFormDraftDto badSlug = tutorDraft();
        badSlug.slug = 'Has Spaces And CAPS!';
        PW_IntakeFormDraftDto noOptions = tutorDraft();
        noOptions.questions[0].options = new List<String>();
        PW_IntakeFormDraftDto badType = tutorDraft();
        badType.questions[1].questionType = 'Signature';
        PW_IntakeFormDraftDto strangeQuestion = tutorDraft();
        strangeQuestion.questions[0].questionId = PW_TestDataFactoryIntake.formQuestion().insertOne().Id;
        System.runAs(andy) {
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOnSave(blankName), 'Blank name');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOnSave(badSlug), 'Bad address');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOnSave(noOptions), 'No choices');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOnSave(badType), 'Unknown type');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOnSave(null), 'No draft');
            Assert.areEqual(
                PW_Exception.LABEL_VALIDATION,
                refusalOnSave(strangeQuestion),
                'A question from another form'
            );
        }
    }

    @IsTest
    static void publishesAFormAtItsWebAddress() {
        User andy = admin();
        PW_Intake_Form__c form = PW_TestDataFactoryIntake.intakeForm()
            .put('Name', 'Event Helpers')
            .put('PW_Url_Slug__c', 'event-helpers')
            .put('PW_Active__c', false)
            .insertOne();
        PW_TestDataFactoryIntake.formQuestion().withIntakeForm(form.Id).insertMany(2);
        PW_IntakeFormViewDto view;
        System.runAs(andy) {
            view = new PW_IntakeFormsService().publishForm(form.Id);
        }
        Assert.isTrue(view.active, 'Open');
        Assert.isTrue(
            [SELECT PW_Active__c FROM PW_Intake_Form__c WHERE Id = :form.Id WITH SYSTEM_MODE].PW_Active__c,
            'Saved open'
        );
        Assert.areEqual(
            2,
            new PW_IntakeFormsService().getPublicForm('event-helpers').questions.size(),
            'The public can read it'
        );
    }

    @IsTest
    static void refusesToPublishAMissingOrEmptyForm() {
        User andy = admin();
        PW_Intake_Form__c empty = PW_TestDataFactoryIntake.intakeForm().put('PW_Active__c', false).insertOne();
        // An Intake Form Id that names no record, as after a delete.
        Id goneId = Id.valueOf(
            PW_Intake_Form__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '0'.repeat(12)
        );
        System.runAs(andy) {
            Assert.areEqual('PW_Error_Not_Found', refusalOnPublish(goneId), 'A deleted form');
            Assert.areEqual('PW_Error_Not_Found', refusalOnPublish(null), 'No form');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOnPublish(empty.Id), 'A form with no questions');
        }
        Assert.isFalse(
            [SELECT PW_Active__c FROM PW_Intake_Form__c WHERE Id = :empty.Id WITH SYSTEM_MODE].PW_Active__c,
            'Still closed'
        );
    }

    private static String refusalOnPublish(Id formId) {
        try {
            new PW_IntakeFormsService().publishForm(formId);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }
}
