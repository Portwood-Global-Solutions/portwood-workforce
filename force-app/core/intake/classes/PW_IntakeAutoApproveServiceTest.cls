/**
 * Tests for Intake.autoApproveApplications: only applications still Submitted on Auto-Approve
 * forms are approved, with no reviewer; a Do Not Place person is left for review; and 200 in one
 * call stay within the budget. Each call runs as a user with no Portwood permissions, as the
 * Automated Process user has none. Screening, Messaging, and Portal Identity are doubles.
 */
@IsTest(
    testFor='ApexClass:PW_IntakeAutoApproveService, ApexClass:PW_IntakeAutoApproveSystem, ApexClass:PW_IntakeApplicationsFollowUp'
)
private class PW_IntakeAutoApproveServiceTest {
    private static PW_Intake_Form__c autoApproving() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        form.PW_Auto_Approve__c = true;
        update form;
        return form;
    }

    private static List<Id> idsOf(List<PW_Application__c> applications) {
        return new List<Id>(new Map<Id, PW_Application__c>(applications).keySet());
    }

    private static String refusal(List<Id> applicationIds) {
        try {
            new PW_IntakeAutoApproveService().autoApproveApplications(applicationIds);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void onlySubmittedApplicationsOnAutoApproveFormsAreApproved() {
        PW_Intake_Form__c form = autoApproving();
        PW_Intake_Form__c other = PW_TestDataFactoryIntake.intakeForm()
            .put('Name', 'Event day helpers')
            .put('PW_Url_Slug__c', 'event-day-helpers')
            .put('PW_Program__c', form.PW_Program__c)
            .put('PW_Active__c', true)
            .insertOne();
        PW_Screening_Plan__c plan = PW_TestDataFactoryScreening.screeningPlan()
            .put('PW_Program__c', form.PW_Program__c)
            .put('PW_Active__c', true)
            .insertOne();
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        Id ana = PW_IntakeApplicationsTestData.person('Ana Ruiz', 'ana@example.org', null).Id;
        Id kim = PW_TestDataFactory.contact()
            .put('FirstName', 'Kim')
            .put('LastName', 'Diaz')
            .withVolunteerStatus('Do Not Place')
            .insertOne()
            .Id;
        List<Id> people = PW_IntakeApplicationsTestData.people(2);
        List<PW_Application__c> apps = PW_IntakeApplicationsTestData.applications(
            form.Id,
            new List<Id>{ ana, kim },
            'Submitted'
        );
        apps.addAll(PW_IntakeApplicationsTestData.applications(form.Id, new List<Id>{ people[0] }, 'Approved'));
        apps.addAll(PW_IntakeApplicationsTestData.applications(other.Id, new List<Id>{ people[1] }, 'Submitted'));
        List<Id> asked = idsOf(apps);
        asked.add(form.Id);
        List<PW_RecordResultDto> results;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            results = new PW_IntakeAutoApproveService().autoApproveApplications(asked);
        }
        Assert.isTrue(results[0].success, 'Ana is approved');
        Assert.areEqual('PW_Error_Int_Do_Not_Place', results[1].errorKey, 'Kim is left for review');
        Assert.areEqual('PW_Error_Int_Already_Decided', results[2].errorKey, 'Already decided');
        Assert.isFalse(results[3].success, 'Another form is skipped');
        Assert.areEqual('PW_Error_Int_Not_Auto_Approve', results[3].errorKey, 'And says why');
        Assert.areEqual('PW_Error_Not_Found', results[4].errorKey, 'Not an application');
        PW_Application__c approved = [
            SELECT PW_Status__c, PW_Reviewer__c
            FROM PW_Application__c
            WHERE Id = :apps[0].Id
        ];
        Assert.areEqual('Approved', approved.PW_Status__c, 'Approved');
        Assert.isNull(approved.PW_Reviewer__c, 'No reviewer');
        Assert.areEqual(
            'Active',
            [SELECT PW_Volunteer_Status__c FROM Contact WHERE Id = :ana].PW_Volunteer_Status__c,
            'Active'
        );
        Assert.areEqual(
            'Do Not Place',
            [SELECT PW_Volunteer_Status__c FROM Contact WHERE Id = :kim].PW_Volunteer_Status__c,
            'Kim stays'
        );
        Assert.areEqual(
            'Submitted',
            [SELECT PW_Status__c FROM PW_Application__c WHERE Id = :apps[1].Id].PW_Status__c,
            'Kim waits'
        );
        Assert.areEqual(
            'Submitted',
            [SELECT PW_Status__c FROM PW_Application__c WHERE Id = :apps[3].Id].PW_Status__c,
            'The other form waits'
        );
        Assert.areEqual(plan.Id, recorder.enrolledPlan, 'On the program plan');
        Assert.areEqual(new List<Id>{ ana }, recorder.enrolled, 'Only Ana is enrolled');
        Assert.areEqual(1, recorder.sent.size(), 'Only Ana gets an email');
        Assert.areEqual(ana, recorder.sent[0].contactId, 'To Ana');
        Assert.areEqual('PW_Application_Approved', recorder.sent[0].templateKey, 'The welcome template');
        Assert.isNotNull(recorder.sent[0].mergeValues.get('loginLink'), 'With a sign-in link');
    }

    @IsTest
    static void anEmptyOrTooLongListIsRefused() {
        List<String> refusals = new List<String>();
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            refusals.add(refusal(null));
            refusals.add(refusal(new List<Id>{ null }));
            List<Id> tooMany = new List<Id>();
            for (Integer i = 0; i < 201; i++) {
                tooMany.add(UserInfo.getUserId());
            }
            refusals.add(refusal(tooMany));
        }
        Assert.areEqual(
            new List<String>{ 'PW_Error_Validation', 'PW_Error_Validation', 'PW_Error_Too_Many' },
            refusals,
            'Refusals'
        );
    }

    @IsTest
    static void twoHundredApprovalsStayWithinBudget() {
        PW_Intake_Form__c form = autoApproving();
        PW_TestDataFactoryScreening.screeningPlan()
            .put('PW_Program__c', form.PW_Program__c)
            .put('PW_Active__c', true)
            .insertOne();
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        List<Id> appIds = idsOf(
            PW_IntakeApplicationsTestData.applications(form.Id, PW_IntakeApplicationsTestData.people(200), 'Submitted')
        );
        Integer queries;
        Integer dml;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            Test.startTest();
            new PW_IntakeAutoApproveService().autoApproveApplications(appIds);
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(200, [SELECT COUNT() FROM PW_Application__c WHERE PW_Status__c = 'Approved'], 'All approved');
        Assert.areEqual(200, recorder.sent.size(), '200 welcome emails');
        Assert.isTrue(queries <= 7, 'SOQL budget 7, used ' + queries);
        Assert.isTrue(dml <= 3, 'DML budget 3, used ' + dml);
    }
}
