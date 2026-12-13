/**
 * Tests for PW_ScreeningPipelineSystem, the portal read of a volunteer's own screening steps
 * (Screening.listMyScreeningSteps, SCR-001). The volunteer is reached only through a resolved
 * identity; the read never shows another person's steps, staff notes, or the reviewer.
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
}
