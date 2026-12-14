/**
 * Tests for decideApplications: approval with screening and the welcome link, waitlisting and
 * declining, refusals, moving an application to the right person, and the 200-record budget. A36:
 * a Do Not Place person is refused while the rest are approved, and a move takes one application.
 * Screening, Messaging, and Portal Identity are doubles.
 */
@IsTest(testFor='ApexClass:PW_IntakeApplicationsDecisions, ApexClass:PW_IntakeApplicationsFollowUp')
private class PW_IntakeApplicationsDecisionsTest {
    private static String decisionRefusal(PW_ReviewDecisionDto decision) {
        try {
            new PW_IntakeApplicationsService().decideApplications(decision);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_ReviewDecisionDto decision(List<Id> applicationIds, String outcome, String note) {
        PW_ReviewDecisionDto decision = new PW_ReviewDecisionDto();
        decision.applicationIds = applicationIds;
        decision.outcome = outcome;
        decision.note = note;
        return decision;
    }

    @IsTest
    static void approvalActivatesEnrollsAndSendsTheWelcomeLink() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        User casey = PW_IntakeApplicationsTestData.coordinator();
        PW_Screening_Plan__c plan = PW_TestDataFactoryScreening.screeningPlan()
            .put('Name', 'Food Bank Basics')
            .put('PW_Program__c', form.PW_Program__c)
            .put('PW_Active__c', true)
            .insertOne();
        List<PW_RecordResultDto> results;
        List<Id> contactIds;
        System.runAs(casey) {
            contactIds = PW_IntakeApplicationsTestData.people(3);
            List<Id> appIds = new List<Id>(
                new Map<Id, PW_Application__c>(
                        PW_IntakeApplicationsTestData.applications(form.Id, contactIds, 'Submitted')
                    )
                    .keySet()
            );
            results = new PW_IntakeApplicationsService()
                .decideApplications(decision(appIds, 'Approved', 'Welcome aboard.'));
        }
        for (PW_RecordResultDto result : results) {
            Assert.isTrue(result.success, 'Each succeeds');
        }
        for (PW_Application__c app : [SELECT PW_Status__c, PW_Reviewer__c, PW_Reviewed_On__c FROM PW_Application__c]) {
            Assert.areEqual('Approved', app.PW_Status__c, 'Approved');
            Assert.areEqual(casey.Id, app.PW_Reviewer__c, 'Reviewer');
            Assert.areEqual(Date.today(), app.PW_Reviewed_On__c.date(), 'Reviewed today');
        }
        Assert.areEqual(3, [SELECT COUNT() FROM Contact WHERE PW_Volunteer_Status__c = 'Active'], 'Active');
        Assert.areEqual(plan.Id, recorder.enrolledPlan, 'Enrolled in the program plan');
        Assert.areEqual(new Set<Id>(contactIds), new Set<Id>(recorder.enrolled), 'Everyone approved');
        Assert.areEqual(new Set<Id>(contactIds), new Set<Id>(recorder.linksFor), 'Links from Portal Identity');
        Assert.areEqual(3, recorder.sent.size(), 'A welcome email each');
        Assert.areEqual('PW_Application_Approved', recorder.sent[0].templateKey, 'The welcome template');
        Assert.areEqual(
            'https://portal.example/#key-' + recorder.sent[0].contactId,
            recorder.sent[0].mergeValues.get('loginLink'),
            'The link'
        );
        Assert.areEqual('Food Bank', recorder.sent[0].mergeValues.get('program'), 'The program');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Login_Challenge__c], 'Intake writes no Login Challenge');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Portal_Session__c], 'Intake writes no Portal Session');
    }

    @IsTest
    static void waitlistingAndDecliningSaveTheOutcomeAndTheNote() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        List<PW_Application__c> apps;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            apps = PW_IntakeApplicationsTestData.applications(
                form.Id,
                PW_IntakeApplicationsTestData.people(2),
                'Submitted'
            );
            new PW_IntakeApplicationsService()
                .decideApplications(decision(new List<Id>{ apps[0].Id }, 'Waitlisted', null));
            new PW_IntakeApplicationsService()
                .decideApplications(decision(new List<Id>{ apps[1].Id }, 'Declined', 'No openings this season'));
        }
        Map<Id, PW_Application__c> saved = new Map<Id, PW_Application__c>(
            [SELECT PW_Status__c, PW_Decision_Note__c FROM PW_Application__c]
        );
        Assert.areEqual('Waitlisted', saved.get(apps[0].Id).PW_Status__c, 'Waitlisted');
        Assert.areEqual('Declined', saved.get(apps[1].Id).PW_Status__c, 'Declined');
        Assert.areEqual('No openings this season', saved.get(apps[1].Id).PW_Decision_Note__c, 'The note');
        Assert.areEqual('PW_Application_Waitlisted', recorder.sent[0].templateKey, 'Waitlist email');
        Assert.areEqual('PW_Application_Declined', recorder.sent[1].templateKey, 'Decline email');
        Assert.areEqual('No openings this season', recorder.sent[1].mergeValues.get('reason'), 'The reason');
        Assert.isTrue(recorder.linksFor.isEmpty(), 'No welcome link');
        Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE PW_Volunteer_Status__c = 'Active'], 'Nobody Active');
    }

    @IsTest
    static void decisionsAreRefusedOrSkippedAsTheContractSays() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.installDoubles();
        List<PW_Application__c> apps;
        List<PW_RecordResultDto> results;
        List<String> refusals = new List<String>();
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            apps = PW_IntakeApplicationsTestData.applications(
                form.Id,
                PW_IntakeApplicationsTestData.people(2),
                'Submitted'
            );
            update new PW_Application__c(Id = apps[0].Id, PW_Status__c = 'Approved');
            refusals.add(decisionRefusal(decision(new List<Id>{ apps[1].Id }, 'Declined', ' ')));
            refusals.add(decisionRefusal(decision(new List<Id>{ apps[1].Id }, 'Maybe', null)));
            refusals.add(decisionRefusal(null));
            List<Id> tooMany = new List<Id>();
            for (Integer i = 0; i < 201; i++) {
                tooMany.add(apps[1].Id);
            }
            refusals.add(decisionRefusal(decision(tooMany, 'Approved', null)));
            results = new PW_IntakeApplicationsService()
                .decideApplications(decision(new List<Id>{ apps[0].Id, apps[1].Id, form.Id }, 'Declined', 'Full'));
        }
        Assert.areEqual(
            new List<String>{
                'PW_Error_Int_Needs_Reason',
                'PW_Error_Validation',
                'PW_Error_Validation',
                'PW_Error_Too_Many'
            },
            refusals,
            'Refusals'
        );
        Assert.isFalse(results[0].success, 'A1 was already decided');
        Assert.areEqual('PW_Error_Int_Already_Decided', results[0].errorKey, 'Already decided');
        Assert.isTrue(results[1].success, 'A2 is declined');
        Assert.areEqual('PW_Error_Not_Found', results[2].errorKey, 'Not an application');
        Assert.areEqual(
            'Approved',
            [SELECT PW_Status__c FROM PW_Application__c WHERE Id = :apps[0].Id].PW_Status__c,
            'A1 unchanged'
        );
    }

    @IsTest
    static void anApplicationCanMoveToTheRightPersonWhenApproved() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.installDoubles();
        Contact original;
        PW_Application__c app;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            original = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', null);
            app = PW_IntakeApplicationsTestData.applications(
                form.Id,
                PW_IntakeApplicationsTestData.people(1),
                'Submitted'
            )[0];
            PW_ReviewDecisionDto moving = decision(new List<Id>{ app.Id }, 'Approved', null);
            moving.mergeIntoContactId = original.Id;
            new PW_IntakeApplicationsService().decideApplications(moving);
            moving.applicationIds = new List<Id>{ app.Id, app.Id };
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, decisionRefusal(moving), 'One application at a time');
        }
        PW_Application__c saved = [SELECT PW_Contact__c, PW_Status__c FROM PW_Application__c WHERE Id = :app.Id];
        Assert.areEqual(original.Id, saved.PW_Contact__c, 'Moved to the existing person');
        Assert.areEqual(
            'Active',
            [SELECT PW_Volunteer_Status__c FROM Contact WHERE Id = :original.Id].PW_Volunteer_Status__c,
            'Active'
        );
    }

    @IsTest
    static void twoHundredApprovalsStayWithinBudget() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        PW_TestDataFactoryScreening.screeningPlan()
            .put('PW_Program__c', form.PW_Program__c)
            .put('PW_Active__c', true)
            .insertOne();
        Integer queries;
        Integer dml;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            List<Id> appIds = new List<Id>(
                new Map<Id, PW_Application__c>(
                        PW_IntakeApplicationsTestData.applications(
                            form.Id,
                            PW_IntakeApplicationsTestData.people(200),
                            'Submitted'
                        )
                    )
                    .keySet()
            );
            Test.startTest();
            new PW_IntakeApplicationsService().decideApplications(decision(appIds, 'Approved', null));
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(200, recorder.sent.size(), '200 welcome emails');
        Assert.areEqual(200, [SELECT COUNT() FROM PW_Application__c WHERE PW_Status__c = 'Approved'], 'All approved');
        Assert.isTrue(queries <= 6, 'SOQL budget 6, used ' + queries);
        Assert.isTrue(dml <= 3, 'DML budget 3, used ' + dml);
    }

    @IsTest
    static void doNotPlacePeopleAreRefusedWhileTheRestAreApproved() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.Recorder recorder = PW_IntakeApplicationsTestData.installDoubles();
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    Contact.FirstName => 'Kim',
                    Contact.LastName => 'Diaz ' + i,
                    Contact.PW_Volunteer_Status__c => i < 20 ? 'Do Not Place' : 'Applicant'
                }
            );
        }
        List<PW_RecordResultDto> results;
        Integer queries;
        Integer dml;
        Set<Id> doNotPlace = new Set<Id>();
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            List<Contact> people = PW_TestDataFactory.createContacts(rows);
            for (Integer i = 0; i < 20; i++) {
                doNotPlace.add(people[i].Id);
            }
            List<Id> appIds = new List<Id>(
                new Map<Id, PW_Application__c>(
                        PW_IntakeApplicationsTestData.applications(
                            form.Id,
                            new List<Id>(new Map<Id, Contact>(people).keySet()),
                            'Submitted'
                        )
                    )
                    .keySet()
            );
            Test.startTest();
            results = new PW_IntakeApplicationsService().decideApplications(decision(appIds, 'Approved', null));
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }
        Integer refused = 0;
        for (PW_RecordResultDto result : results) {
            refused += result.errorKey == 'PW_Error_Int_Do_Not_Place' ? 1 : 0;
        }
        Assert.areEqual(20, refused, '20 refusals');
        Assert.areEqual(
            20,
            [SELECT COUNT() FROM PW_Application__c WHERE PW_Status__c = 'Submitted' AND PW_Contact__c IN :doNotPlace],
            'Their applications stay Submitted'
        );
        Assert.areEqual(
            20,
            [SELECT COUNT() FROM Contact WHERE PW_Volunteer_Status__c = 'Do Not Place'],
            'They stay Do Not Place'
        );
        Assert.areEqual(180, [SELECT COUNT() FROM PW_Application__c WHERE PW_Status__c = 'Approved'], '180 approved');
        Assert.areEqual(180, recorder.sent.size(), 'Only the approved get an email');
        for (PW_TemplatedSendDto send : recorder.sent) {
            Assert.isFalse(doNotPlace.contains(send.contactId), 'No email to a Do Not Place person');
        }
        Assert.isTrue(queries <= 6, 'SOQL budget 6, used ' + queries);
        Assert.isTrue(dml <= 3, 'DML budget 3, used ' + dml);
    }

    @IsTest
    static void movingTwoApplicationsAtOnceIsRefused() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsTestData.installDoubles();
        List<PW_Application__c> apps;
        String refusal;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            Contact maria = PW_IntakeApplicationsTestData.person('Maria Rivera', 'maria@example.org', null);
            apps = PW_IntakeApplicationsTestData.applications(
                form.Id,
                PW_IntakeApplicationsTestData.people(2),
                'Submitted'
            );
            PW_ReviewDecisionDto moving = decision(new List<Id>{ apps[0].Id, apps[1].Id }, 'Approved', null);
            moving.mergeIntoContactId = maria.Id;
            refusal = decisionRefusal(moving);
        }
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal, 'One application at a time');
        for (PW_Application__c app : [SELECT PW_Contact__c, PW_Status__c FROM PW_Application__c]) {
            Assert.areEqual('Submitted', app.PW_Status__c, 'Not decided');
            Assert.isTrue(
                app.PW_Contact__c == apps[0].PW_Contact__c || app.PW_Contact__c == apps[1].PW_Contact__c,
                'Not moved'
            );
        }
    }
}
