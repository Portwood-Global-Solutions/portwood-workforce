/**
 * Tests for the Application Submitted trigger: an application sent from the Apply page on an
 * Auto-Approve form is approved soon after with the same thank-you as any form, and a batch of
 * more than 200 events resumes after the last one handled.
 */
@IsTest(
    testFor='ApexClass:PW_ApplicationSubmittedHandler, ApexTrigger:PW_ApplicationSubmittedTrigger, ApexClass:PW_IntakeAutoApproveService'
)
private class PW_ApplicationSubmittedHandlerTest {
    private static PW_Intake_Form__c autoApproving() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        form.PW_Auto_Approve__c = true;
        update form;
        return form;
    }

    @IsTest
    static void anApplyPageApplicationIsApprovedSoonAfter() {
        PW_Intake_Form__c form = autoApproving();
        PW_TestDataFactoryScreening.screeningPlan()
            .put('PW_Program__c', form.PW_Program__c)
            .put('PW_Active__c', true)
            .insertOne();
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        PW_SubmitResultDto answer;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            Test.startTest();
            answer = new PW_IntakeApplicationsService()
                .submitApplication(PW_IntakeApplicationsTestData.submission('Ana Ruiz', 'ana@example.org'));
            Test.stopTest();
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.getEventBus().deliver();
        }
        Assert.isTrue(answer.accepted, 'Accepted');
        Assert.areEqual(PW_IntakeApplicationsService.MESSAGE_RECEIVED, answer.messageKey, 'The same thank-you');
        PW_Application__c saved = [SELECT PW_Status__c, PW_Reviewer__c, PW_Contact__c FROM PW_Application__c];
        Assert.areEqual('Approved', saved.PW_Status__c, 'Approved without review');
        Assert.isNull(saved.PW_Reviewer__c, 'No reviewer');
        Assert.areEqual(
            'Active',
            [SELECT PW_Volunteer_Status__c FROM Contact WHERE Id = :saved.PW_Contact__c].PW_Volunteer_Status__c,
            'Active'
        );
        Assert.areEqual(new List<Id>{ saved.PW_Contact__c }, recorder.enrolled, 'On the screening plan');
        Assert.areEqual(1, recorder.sent.size(), 'The welcome email');
        Assert.isNotNull(recorder.sent[0].mergeValues.get('link'), 'With a sign-in link');
    }

    @IsTest
    static void aLargeBatchResumesAfterTheLastOneHandled() {
        PW_Intake_Form__c form = autoApproving();
        PW_IntakeApplicationsTestData.installDoubles();
        List<PW_Application__c> apps = PW_IntakeApplicationsTestData.applications(
            form.Id,
            PW_IntakeApplicationsTestData.people(210),
            'Submitted'
        );
        List<PW_Application_Submitted__e> events = new List<PW_Application_Submitted__e>{
            new PW_Application_Submitted__e(PW_Record_Id__c = 'not an Id'),
            new PW_Application_Submitted__e(PW_Record_Id__c = form.Id)
        };
        for (PW_Application__c app : apps) {
            events.add(new PW_Application_Submitted__e(PW_Record_Id__c = app.Id, PW_Intake_Form_Id__c = form.Id));
        }
        Integer afterFirst;
        Integer afterSecond;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            EventBus.publish(events);
            Test.getEventBus().deliver();
            afterFirst = [SELECT COUNT() FROM PW_Application__c WHERE PW_Status__c = 'Approved'];
            Test.getEventBus().deliver();
            afterSecond = [SELECT COUNT() FROM PW_Application__c WHERE PW_Status__c = 'Approved'];
        }
        Assert.areEqual(PW_ApplicationSubmittedHandler.CHUNK, afterFirst, '200 in the first run');
        Assert.areEqual(210, afterSecond, 'The rest after the checkpoint');
    }

    @IsTest
    static void theApplyPagesUserCanRaiseTheEvent() {
        Database.SaveResult published;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            published = EventBus.publish(new PW_Application_Submitted__e(PW_Record_Id__c = 'not an Id'));
        }
        Assert.isTrue(published.isSuccess(), 'Published: ' + JSON.serialize(published.getErrors()));
    }
}
