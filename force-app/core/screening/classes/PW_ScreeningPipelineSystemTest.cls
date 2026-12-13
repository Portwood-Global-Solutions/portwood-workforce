/**
 * Tests for PW_ScreeningPipelineSystem, the portal reads (SCR-001): a volunteer's own screening
 * steps (Screening.listMyScreeningSteps) and clearance in system mode (Screening.getClearanceAsSystem).
 * The volunteer is reached only through a resolved identity; the read never shows another person's
 * steps, staff notes, or the reviewer. Both run as a user with no Portwood access, as the site guest
 * user does.
 */
@IsTest(testFor='ApexClass:PW_ScreeningPipelineSystem, ApexClass:PW_ScreeningPipelineService')
private class PW_ScreeningPipelineSystemTest {
    private static final String STAFF_NOTE = 'Spoke with her old supervisor';

    private static Map<String, Id> stepsOf(Id planId) {
        Map<String, Id> ids = new Map<String, Id>();
        for (PW_Screening_Step__c step : [
            SELECT Id, Name
            FROM PW_Screening_Step__c
            WHERE PW_Screening_Plan__c = :planId
            WITH SYSTEM_MODE
        ]) {
            ids.put(step.Name, step.Id);
        }
        return ids;
    }

    // Ana and Ben on the same plan: Ana passed the Interview (with a staff note) and has the
    // references and the background check ahead; Ben failed the Interview.
    private static List<Contact> anaAndBenOnAPlan() {
        PW_Screening_Plan__c plan = PW_TestDataFactoryScreening.screeningPlan()
            .put('Name', 'Mentor Screening')
            .insertOne();
        List<Map<SObjectField, Object>> stepRows = new List<Map<SObjectField, Object>>();
        List<String> names = new List<String>{ 'Interview', 'Two references', 'Background check' };
        List<String> types = new List<String>{ 'Interview', 'Reference', 'Background Check' };
        for (Integer i = 0; i < names.size(); i++) {
            stepRows.add(
                new Map<SObjectField, Object>{
                    PW_Screening_Step__c.PW_Screening_Plan__c => plan.Id,
                    PW_Screening_Step__c.Name => names[i],
                    PW_Screening_Step__c.PW_Step_Type__c => types[i],
                    PW_Screening_Step__c.PW_Order__c => i + 1
                }
            );
        }
        PW_TestDataFactoryScreening.screeningStep().insertRows(stepRows);
        Map<String, Id> steps = stepsOf(plan.Id);
        List<Contact> pair = PW_TestDataFactory.createContacts(2);
        User reviewer = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        PW_TestDataFactoryScreening.volunteerScreening()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Volunteer_Screening__c.PW_Contact__c => pair[0].Id,
                        PW_Volunteer_Screening__c.PW_Screening_Step__c => steps.get('Background check'),
                        PW_Volunteer_Screening__c.PW_Status__c => 'Not Started'
                    },
                    new Map<SObjectField, Object>{
                        PW_Volunteer_Screening__c.PW_Contact__c => pair[0].Id,
                        PW_Volunteer_Screening__c.PW_Screening_Step__c => steps.get('Interview'),
                        PW_Volunteer_Screening__c.PW_Status__c => 'Passed',
                        PW_Volunteer_Screening__c.PW_Notes__c => STAFF_NOTE,
                        PW_Volunteer_Screening__c.PW_Reviewer__c => reviewer.Id
                    },
                    new Map<SObjectField, Object>{
                        PW_Volunteer_Screening__c.PW_Contact__c => pair[0].Id,
                        PW_Volunteer_Screening__c.PW_Screening_Step__c => steps.get('Two references'),
                        PW_Volunteer_Screening__c.PW_Status__c => 'In Progress'
                    },
                    new Map<SObjectField, Object>{
                        PW_Volunteer_Screening__c.PW_Contact__c => pair[1].Id,
                        PW_Volunteer_Screening__c.PW_Screening_Step__c => steps.get('Interview'),
                        PW_Volunteer_Screening__c.PW_Status__c => 'Failed'
                    }
                }
            );
        return pair;
    }

    @IsTest
    static void aSignedInVolunteerSeesOnlyTheirOwnStepsInOrder() {
        List<Contact> pair = anaAndBenOnAPlan();
        // The portal runs as a user with no Portwood access at all, as the site guest user does.
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        PW_Identity ana = new PW_Identity(pair[0].Id, PW_Identity.MODE_MAGIC_LINK, null);
        List<PW_MyScreeningStepDto> steps;
        Integer usedQueries;
        Integer usedCpu;
        System.runAs(outsider) {
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            steps = PW_ScreeningServices.pipeline().listMyScreeningSteps(ana);
            usedQueries = Limits.getQueries() - queries;
            usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
        }
        Assert.areEqual(3, steps.size(), 'Only her own three steps, never Ben\'s');
        Assert.areEqual('Interview', steps[0].stepName, 'In step order');
        Assert.areEqual('Passed', steps[0].status, 'She passed the Interview');
        Assert.isNull(steps[0].actionKey, 'Nothing to do on a passed step');
        Assert.areEqual('shareReferences', steps[1].actionKey, 'Next she shares her references');
        Assert.areEqual('Background Check', steps[2].stepType, 'The background check is last');
        Assert.areEqual('waitForBackgroundCheck', steps[2].actionKey, 'She waits for it');
        String answer = JSON.serialize(steps);
        Assert.isFalse(answer.contains(STAFF_NOTE), 'Never the staff note');
        Assert.isFalse(answer.containsIgnoreCase('reviewer'), 'Never the reviewer');
        Assert.isTrue(usedQueries <= 2, 'Budget is 2 SOQL; used ' + usedQueries);
        Assert.isTrue(usedCpu <= 300, 'Budget is 300 ms CPU; used ' + usedCpu);
    }

    @IsTest
    static void aFailedStepAsksTheVolunteerToTalkToStaff() {
        List<Contact> pair = anaAndBenOnAPlan();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            Test.startTest();
            List<PW_MyScreeningStepDto> steps = PW_ScreeningPipelineSystem.stepsOf(pair[1].Id);
            Test.stopTest();
            Assert.areEqual(1, steps.size(), 'Ben has one step');
            Assert.areEqual('askStaff', steps[0].actionKey, 'He failed it, so he talks to staff');
            Assert.isTrue(
                PW_ScreeningPipelineSystem.stepsOf(PW_TestDataFactory.createContacts(1)[0].Id).isEmpty(),
                'Nobody on a plan, no steps'
            );
        }
    }

    @IsTest
    static void eachStepTypeHasItsOwnNextAction() {
        Map<String, String> expected = new Map<String, String>{
            'Interview' => 'attendInterview',
            'Reference' => 'shareReferences',
            'Background Check' => 'waitForBackgroundCheck',
            'Training' => 'takeCourse',
            'Orientation' => 'attendOrientation',
            'Document Upload' => 'uploadDocument'
        };
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            Test.startTest();
            for (String stepType : expected.keySet()) {
                Assert.areEqual(
                    expected.get(stepType),
                    PW_ScreeningPipelineSystem.actionKeyOf(stepType, 'Not Started'),
                    stepType
                );
                Assert.areEqual(
                    expected.get(stepType),
                    PW_ScreeningPipelineSystem.actionKeyOf(stepType, 'In Progress'),
                    stepType
                );
                Assert.isNull(PW_ScreeningPipelineSystem.actionKeyOf(stepType, 'Waived'), 'Nothing to do when waived');
            }
            Test.stopTest();
        }
    }

    @IsTest
    static void myStepsAreRefusedBeforeAnyQueryWithoutTheSelfScope() {
        Id someone = PW_TestDataFactory.createContacts(1)[0].Id;
        List<PW_Identity> refused = new List<PW_Identity>{
            null,
            new PW_Identity(someone, PW_Identity.MODE_KIOSK, null)
        };
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            Test.startTest();
            for (PW_Identity identity : refused) {
                Integer queries = Limits.getQueries();
                try {
                    PW_ScreeningServices.pipeline().listMyScreeningSteps(identity);
                    Assert.fail('Refused without the self scope');
                } catch (PW_Exception refusal) {
                    Assert.areEqual('PW_Error_Not_Authorized', refusal.getLabelKey(), 'Not authorized');
                }
                Assert.areEqual(queries, Limits.getQueries(), 'Before any query');
            }
            Test.stopTest();
        }
    }

    // A Mentor plan with an Interview and a Safety course (Training). Ana and Ben passed the
    // Interview; only Ana has a current pass of the course.
    private static List<Id> anaAndBenOnAMentorPlan(Id roleId) {
        PW_Course__c safety = PW_TestDataFactoryTraining.course().insertOne();
        PW_Screening_Plan__c plan = PW_TestDataFactoryScreening.screeningPlan()
            .put('Name', 'Mentor Screening')
            .put('PW_Role__c', roleId)
            .insertOne();
        PW_TestDataFactoryScreening.screeningStep()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Screening_Step__c.PW_Screening_Plan__c => plan.Id,
                        PW_Screening_Step__c.Name => 'Interview',
                        PW_Screening_Step__c.PW_Step_Type__c => 'Interview',
                        PW_Screening_Step__c.PW_Order__c => 1,
                        PW_Screening_Step__c.PW_Required__c => true
                    },
                    new Map<SObjectField, Object>{
                        PW_Screening_Step__c.PW_Screening_Plan__c => plan.Id,
                        PW_Screening_Step__c.Name => 'Safety course',
                        PW_Screening_Step__c.PW_Step_Type__c => 'Training',
                        PW_Screening_Step__c.PW_Course__c => safety.Id,
                        PW_Screening_Step__c.PW_Order__c => 2,
                        PW_Screening_Step__c.PW_Required__c => true
                    }
                }
            );
        List<Id> pair = new List<Id>(new Map<Id, Contact>(PW_TestDataFactory.createContacts(2)).keySet());
        Id interview = stepsOf(plan.Id).get('Interview');
        List<Map<SObjectField, Object>> passes = new List<Map<SObjectField, Object>>();
        for (Id contactId : pair) {
            passes.add(
                new Map<SObjectField, Object>{
                    PW_Volunteer_Screening__c.PW_Contact__c => contactId,
                    PW_Volunteer_Screening__c.PW_Screening_Step__c => interview,
                    PW_Volunteer_Screening__c.PW_Status__c => 'Passed'
                }
            );
        }
        PW_TestDataFactoryScreening.volunteerScreening().insertRows(passes);
        PW_TestDataFactoryTraining.courseEnrollment()
            .put('PW_Contact__c', pair[0])
            .put('PW_Course__c', safety.Id)
            .put('PW_Status__c', 'Passed')
            .insertOne();
        return pair;
    }

    @IsTest
    static void portalPathsGetClearanceForTheGivenPeopleWithinBudget() {
        PW_Role__c mentor = PW_TestDataFactoryPrograms.role().put('Name', 'Mentor').insertOne();
        List<Id> pair = anaAndBenOnAMentorPlan(mentor.Id);
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        List<PW_ClearanceViewDto> views;
        Integer usedQueries;
        Integer usedCpu;
        System.runAs(outsider) {
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            views = PW_ScreeningServices.pipeline().getClearanceAsSystem(pair, new List<Id>{ mentor.Id });
            usedQueries = Limits.getQueries() - queries;
            usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
        }
        Assert.areEqual(2, views.size(), 'One view per person for the one role');
        Assert.areEqual(pair[0], views[0].contactId, 'Ana first, as given');
        Assert.isTrue(views[0].cleared, 'Ana is cleared: her course pass counts for the Training step');
        Assert.areEqual(mentor.Id, views[1].roleId, 'For Mentor');
        Assert.isFalse(views[1].cleared, 'Ben is not cleared');
        Assert.areEqual(new List<String>{ 'Safety course' }, views[1].missingSteps, 'He still needs the course');
        Assert.isTrue(usedQueries <= 5, 'Budget is 5 SOQL; used ' + usedQueries);
        Assert.isTrue(usedCpu <= 1500, 'Budget is 1500 ms CPU; used ' + usedCpu);
    }

    @IsTest
    static void portalClearanceTakesAtMostTwoHundredPeopleAndFiftyRoles() {
        Id someone = PW_TestDataFactory.createContacts(1)[0].Id;
        List<Id> people = new List<Id>();
        List<Id> roles = new List<Id>();
        for (Integer i = 0; i < 201; i++) {
            people.add(someone);
        }
        for (Integer i = 0; i < 51; i++) {
            roles.add(someone);
        }
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            Test.startTest();
            for (
                List<List<Id>> call : new List<List<List<Id>>>{
                    new List<List<Id>>{ people, new List<Id>() },
                    new List<List<Id>>{ new List<Id>{ someone }, roles }
                }
            ) {
                try {
                    PW_ScreeningServices.pipeline().getClearanceAsSystem(call[0], call[1]);
                    Assert.fail('Too many is refused');
                } catch (PW_Exception refusal) {
                    Assert.areEqual('PW_Error_Too_Many', refusal.getLabelKey(), 'Too many');
                }
            }
            Assert.isTrue(
                PW_ScreeningServices.pipeline().getClearanceAsSystem(null, null).isEmpty(),
                'Nobody, nothing'
            );
            Test.stopTest();
        }
    }
}
