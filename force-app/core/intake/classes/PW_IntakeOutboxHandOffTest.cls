/**
 * Tests the A39 hand-off from the people who send applications to auto-approve: the Apply page
 * (the site guest) and a coordinator's paper application save an outbox row and publish nothing;
 * auto-approve waits for a Sender Address and answers forms without Auto-Approve; an approval that
 * throws part way is undone and logged once; and the welcome link travels only as the secret merge
 * value loginLink (RT-18).
 */
@IsTest(
    testFor='ApexClass:PW_IntakeApplicationsSubmission, ApexClass:PW_IntakeAutoApproveSystem, ApexClass:PW_ApplicationSubmittedHandler, ApexClass:PW_IntakeApplicationsFollowUp'
)
private class PW_IntakeOutboxHandOffTest {
    private static final String SUBMITTED = 'Submitted';

    private static PW_Intake_Form__c autoApproving() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        form.PW_Auto_Approve__c = true;
        update form;
        return form;
    }

    private static PW_Provider_Outbox__c onlyOutboxRow() {
        return [
            SELECT PW_Kind__c, PW_Record_Id__c, PW_Payload_Json__c
            FROM PW_Provider_Outbox__c
            WITH SYSTEM_MODE
            LIMIT 2
        ];
    }

    @IsTest
    static void aPaperApplicationSavesAnOutboxRowAndPublishesNothing() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_ApplicationDetailDto detail;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            detail = new PW_IntakeApplicationsService()
                .submitPaperApplication(PW_IntakeApplicationsTestData.submission('Ana Ruiz', 'ana@example.org'));
        }
        PW_Provider_Outbox__c row = onlyOutboxRow();
        Map<String, Object> details = (Map<String, Object>) JSON.deserializeUntyped(row.PW_Payload_Json__c);
        PW_Application__c saved = [SELECT PW_Contact__c, PW_Intake_Form__c FROM PW_Application__c WITH SYSTEM_MODE];
        Assert.areEqual(PW_OutboxEvents.APPLICATION_SUBMITTED, row.PW_Kind__c, 'Kind Application Submitted');
        Assert.areEqual(saved.Id, row.PW_Record_Id__c, 'For the application');
        Assert.areEqual(saved.PW_Contact__c, details.get(PW_OutboxEvents.PERSON_ID), 'With the person');
        Assert.areEqual(saved.PW_Intake_Form__c, details.get(PW_OutboxEvents.FORM_ID), 'And the form');
        Assert.isNotNull(detail, 'The coordinator sees the application');
    }

    @IsTest
    static void autoApproveWaitsForASenderAddressAndAnswersOtherForms() {
        PW_Intake_Form__c form = autoApproving();
        PW_Intake_Form__c general = PW_TestDataFactoryIntake.intakeForm()
            .put('Name', 'General interest')
            .put('PW_Url_Slug__c', 'general-interest')
            .put('PW_Program__c', form.PW_Program__c)
            .put('PW_Active__c', true)
            .insertOne();
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        PW_IntakeAutoApproveSystem.senderOverride = '';
        List<Id> people = PW_IntakeApplicationsTestData.people(3);
        Id helper = PW_IntakeApplicationsTestData.applications(form.Id, new List<Id>{ people[0] }, SUBMITTED)[0].Id;
        Id other = PW_IntakeApplicationsTestData.applications(general.Id, new List<Id>{ people[1] }, SUBMITTED)[0].Id;
        Id later = PW_IntakeApplicationsTestData.applications(form.Id, new List<Id>{ people[2] }, SUBMITTED)[0].Id;
        List<PW_RecordResultDto> results;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            Test.startTest();
            results = new PW_IntakeAutoApproveService().autoApproveApplications(new List<Id>{ helper, other });
            new PW_IntakeAutoApproveService().autoApproveApplications(new List<Id>{ later });
            Test.stopTest();
        }
        Assert.areEqual(PW_IntakeAutoApproveSystem.NO_SENDER, results[0].errorKey, 'Waits for a Sender Address');
        Assert.areEqual(PW_IntakeAutoApproveSystem.NOT_AUTO_APPROVE, results[1].errorKey, 'Not an Auto-Approve form');
        Assert.areEqual(
            3,
            [SELECT COUNT() FROM PW_Application__c WHERE PW_Status__c = :SUBMITTED WITH SYSTEM_MODE],
            'All stay Submitted'
        );
        Assert.isTrue(recorder.sent.isEmpty() && recorder.linksFor.isEmpty(), 'No email and no link');
        Assert.areEqual(
            1,
            [
                SELECT COUNT()
                FROM PW_Error_Log__c
                WHERE PW_Source__c = :PW_IntakeAutoApproveSystem.LOG_SOURCE
                WITH SYSTEM_MODE
            ],
            'One log entry about Sender Address'
        );
    }

    @IsTest
    static void anApprovalThatThrowsIsUndoneAndLoggedOnce() {
        PW_Intake_Form__c form = autoApproving();
        PW_TestDataFactoryScreening.screeningPlan()
            .put('PW_Program__c', form.PW_Program__c)
            .put('PW_Active__c', true)
            .insertOne();
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        recorder.enrollThrows = true;
        List<Id> people = PW_IntakeApplicationsTestData.people(3);
        List<PW_Application_Submitted__e> events = new List<PW_Application_Submitted__e>();
        for (PW_Application__c app : PW_IntakeApplicationsTestData.applications(form.Id, people, SUBMITTED)) {
            events.add(new PW_Application_Submitted__e(PW_Record_Id__c = app.Id, PW_Intake_Form_Id__c = form.Id));
        }
        Map<Id, String> statusBefore = new Map<Id, String>();
        for (Contact person : [SELECT PW_Volunteer_Status__c FROM Contact WHERE Id IN :people WITH SYSTEM_MODE]) {
            statusBefore.put(person.Id, person.PW_Volunteer_Status__c);
        }
        System.runAs(new User(Id = UserInfo.getUserId())) {
            EventBus.publish(events);
            Test.getEventBus().deliver();
            Test.getEventBus().deliver();
        }
        for (PW_Application__c app : [SELECT PW_Status__c, PW_Reviewer__c FROM PW_Application__c WITH SYSTEM_MODE]) {
            Assert.areEqual(SUBMITTED, app.PW_Status__c, 'Stays Submitted for a coordinator');
            Assert.isNull(app.PW_Reviewer__c, 'With no reviewer');
        }
        for (Contact person : [SELECT PW_Volunteer_Status__c FROM Contact WHERE Id IN :people WITH SYSTEM_MODE]) {
            Assert.areEqual(statusBefore.get(person.Id), person.PW_Volunteer_Status__c, 'Keeps their status');
        }
        Assert.isTrue(recorder.sent.isEmpty() && recorder.linksFor.isEmpty(), 'No welcome email or link');
        Assert.areEqual(
            1,
            [
                SELECT COUNT()
                FROM PW_Error_Log__c
                WHERE PW_Source__c = 'PW_ApplicationSubmittedHandler'
                WITH SYSTEM_MODE
            ],
            'One log entry for the batch'
        );
    }

    @IsTest
    static void theWelcomeLinkIsOnlyTheSecretLoginLink() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        User casey = PW_IntakeApplicationsTestData.coordinator();
        System.runAs(casey) {
            List<Id> people = PW_IntakeApplicationsTestData.people(1);
            PW_ReviewDecisionDto decision = new PW_ReviewDecisionDto();
            decision.applicationIds = new List<Id>{
                PW_IntakeApplicationsTestData.applications(form.Id, people, SUBMITTED)[0].Id
            };
            decision.outcome = 'Approved';
            new PW_IntakeApplicationsService().decideApplications(decision);
        }
        Map<String, String> values = recorder.sent[0].mergeValues;
        Assert.isNotNull(values.get(PW_IntakeApplicationsFollowUp.LOGIN_LINK), 'The link goes as loginLink');
        Assert.isFalse(values.containsKey('link'), 'And under no other name');
        Assert.isTrue(
            PW_MessagingHiddenLinks.hides(PW_IntakeApplicationsFollowUp.LOGIN_LINK),
            'Messaging never stores or holds loginLink'
        );
    }
}
