/**
 * Tests for PW_ScreeningPipelineSelector (SCR-001): its filters, and that it reads in user mode,
 * so a user with no Portwood access reads nothing.
 */
@IsTest(testFor='ApexClass:PW_ScreeningPipelineSelector')
private class PW_ScreeningPipelineSelectorTest {
    private static Id stepOf(Id planId, String stepType, Integer sortOrder) {
        return PW_TestDataFactoryScreening.screeningStep()
            .withScreeningPlan(planId)
            .put('PW_Step_Type__c', stepType)
            .put('PW_Order__c', sortOrder)
            .insertOne()
            .Id;
    }

    private static void progress(Id contactId, Id stepId, String status) {
        PW_TestDataFactoryScreening.volunteerScreening()
            .put('PW_Contact__c', contactId)
            .put('PW_Screening_Step__c', stepId)
            .put('PW_Status__c', status)
            .insertOne();
    }

    @IsTest
    static void activePlansForARoleOrProgramLeaveOutRetiredPlans() {
        PW_Role__c mentor = PW_TestDataFactoryPrograms.role().insertOne();
        PW_Program__c food = PW_TestDataFactoryPrograms.program().insertOne();
        PW_Screening_Plan__c forRole = PW_TestDataFactoryScreening.screeningPlan()
            .put('PW_Role__c', mentor.Id)
            .insertOne();
        PW_Screening_Plan__c forProgram = PW_TestDataFactoryScreening.screeningPlan()
            .put('PW_Program__c', food.Id)
            .insertOne();
        PW_TestDataFactoryScreening.screeningPlan().put('PW_Role__c', mentor.Id).put('PW_Active__c', false).insertOne();
        stepOf(forRole.Id, 'Interview', 2);
        stepOf(forRole.Id, 'Orientation', 1);
        User coordinator = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        System.runAs(coordinator) {
            Test.startTest();
            List<PW_Screening_Plan__c> plans = new PW_ScreeningPipelineSelector()
                .activePlansFor(new Set<Id>{ mentor.Id }, new Set<Id>{ food.Id });
            List<PW_Screening_Plan__c> withSteps = new PW_ScreeningPipelineSelector()
                .plansWithSteps(new Set<Id>{ forRole.Id });
            Test.stopTest();
            Assert.areEqual(
                new Set<Id>{ forRole.Id, forProgram.Id },
                new Map<Id, PW_Screening_Plan__c>(plans).keySet(),
                'The active plans for the role and the program, never the retired one'
            );
            Assert.areEqual('Orientation', withSteps[0].PW_Steps__r[0].PW_Step_Type__c, 'Steps come in order');
            Assert.areEqual(
                3,
                new PW_ScreeningPipelineSelector().allPlansWithSteps().size(),
                'Every plan for the list'
            );
        }
    }

    @IsTest
    static void inProgressCountsEachOpenPersonOnceAndOnlyCurrentCoursePassesCount() {
        PW_Screening_Plan__c plan = PW_TestDataFactoryScreening.screeningPlan().insertOne();
        Id interview = stepOf(plan.Id, 'Interview', 1);
        Id orientation = stepOf(plan.Id, 'Orientation', 2);
        List<Contact> crew = PW_TestDataFactory.createContacts(3);
        progress(crew[0].Id, interview, 'Not Started');
        progress(crew[0].Id, orientation, 'In Progress');
        progress(crew[1].Id, interview, 'Passed');
        progress(crew[2].Id, interview, 'In Progress');
        PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
        List<Map<SObjectField, Object>> enrollments = new List<Map<SObjectField, Object>>();
        List<Object> expiries = new List<Object>{ null, Date.today().addDays(-1), Date.today().addDays(30) };
        for (Integer i = 0; i < crew.size(); i++) {
            enrollments.add(
                new Map<SObjectField, Object>{
                    PW_Course_Enrollment__c.PW_Contact__c => crew[i].Id,
                    PW_Course_Enrollment__c.PW_Course__c => course.Id,
                    PW_Course_Enrollment__c.PW_Status__c => 'Passed',
                    PW_Course_Enrollment__c.PW_Expires_On__c => expiries[i]
                }
            );
        }
        PW_TestDataFactoryTraining.courseEnrollment().insertRows(enrollments);
        Set<Id> everyone = new Map<Id, Contact>(crew).keySet();
        User coordinator = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        System.runAs(coordinator) {
            Test.startTest();
            Map<Id, Integer> open = new PW_ScreeningPipelineSelector().countInProgress(new Set<Id>{ plan.Id });
            List<PW_Course_Enrollment__c> passes = new PW_ScreeningPipelineSelector()
                .passedCourses(everyone, new Set<Id>{ course.Id });
            List<PW_Volunteer_Screening__c> onInterview = new PW_ScreeningPipelineSelector()
                .progressOf(everyone, new Set<Id>{ interview });
            List<PW_Screening_Step__c> anasSteps = new PW_ScreeningPipelineSelector()
                .stepsWithProgress(new Set<Id>{ plan.Id }, new Set<Id>{ crew[0].Id });
            Test.stopTest();
            Assert.areEqual(2, open.get(plan.Id), 'Two people still have open steps; each counts once');
            Assert.areEqual(
                2,
                passes.size(),
                'A pass with no end date and one not yet ended count; an ended one does not'
            );
            Assert.areEqual(3, onInterview.size(), 'Each person on the Interview step');
            Assert.areEqual(2, anasSteps.size(), 'Both steps of the plan, in order');
            Assert.areEqual(interview, anasSteps[0].Id, 'Interview first');
            Assert.areEqual(1, anasSteps[0].PW_Progress__r.size(), 'With only the asked person\'s progress');
            Assert.areEqual(crew[0].Id, anasSteps[1].PW_Progress__r[0].PW_Contact__c, 'On each step');
        }
    }

    @IsTest
    static void theNewestApprovedApplicationForTheProgramComesFirst() {
        PW_Role__c mentor = PW_TestDataFactoryPrograms.role().insertOne();
        Id programId = [SELECT PW_Program__c FROM PW_Role__c WHERE Id = :mentor.Id WITH SYSTEM_MODE].PW_Program__c;
        Contact ana = PW_TestDataFactory.createContacts(1)[0];
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        List<String> statuses = new List<String>{ 'Approved', 'Approved', 'Submitted' };
        List<Integer> daysAgo = new List<Integer>{ 30, 2, 1 };
        for (Integer i = 0; i < statuses.size(); i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Application__c.PW_Contact__c => ana.Id,
                    PW_Application__c.PW_Program__c => programId,
                    PW_Application__c.PW_Status__c => statuses[i],
                    PW_Application__c.PW_Reviewed_On__c => Datetime.now().addDays(-daysAgo[i])
                }
            );
        }
        List<PW_Application__c> applications = PW_TestDataFactoryIntake.application().insertRows(rows);
        User coordinator = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        System.runAs(coordinator) {
            Test.startTest();
            List<PW_Application__c> approved = new PW_ScreeningPipelineSelector()
                .approvedApplications(new Set<Id>{ ana.Id }, new Set<Id>{ programId });
            List<PW_Role__c> roles = new PW_ScreeningPipelineSelector().rolesWithProgram(new Set<Id>{ mentor.Id });
            Test.stopTest();
            Assert.areEqual(2, approved.size(), 'Only approved applications');
            Assert.areEqual(applications[1].Id, approved[0].Id, 'The one approved 2 days ago comes first');
            Assert.areEqual(programId, roles[0].PW_Program__c, 'A role answers with its program');
        }
    }

    @IsTest
    static void aUserWithNoPortwoodAccessReadsNothing() {
        PW_Screening_Plan__c plan = PW_TestDataFactoryScreening.screeningPlan().insertOne();
        Id interview = stepOf(plan.Id, 'Interview', 1);
        PW_Volunteer_Screening__c record = PW_TestDataFactoryScreening.volunteerScreening()
            .put('PW_Screening_Step__c', interview)
            .insertOne();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Integer refused = 0;
        System.runAs(outsider) {
            Test.startTest();
            try {
                new PW_ScreeningPipelineSelector().progressByIds(new Set<Id>{ record.Id });
            } catch (QueryException refusal) {
                refused++;
            }
            try {
                new PW_ScreeningPipelineSelector().progressOnSteps(new Set<Id>{ interview });
            } catch (QueryException refusal) {
                refused++;
            }
            try {
                new PW_ScreeningPipelineSelector().plansWithSteps(new Set<Id>{ plan.Id });
            } catch (QueryException refusal) {
                refused++;
            }
            Test.stopTest();
        }
        Assert.areEqual(3, refused, 'Every read is refused in user mode');
    }
}
