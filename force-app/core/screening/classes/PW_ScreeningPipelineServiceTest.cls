/**
 * Tests for the staff operations of PW_ScreeningPipelineService (score/acceptance/scr.feature,
 * SCR-001): plans, the board, putting people on a plan, step decisions, interviews, and clearance.
 * Staff run as a coordinator or a safety officer made by the factory, and the records they work on
 * are made while running as them, so they own them. Emails go to a recording double.
 */
@IsTest(testFor='ApexClass:PW_ScreeningPipelineService, ApexClass:PW_ScreeningClearedJob')
private class PW_ScreeningPipelineServiceTest {
    private static final String NOT_STARTED = 'Not Started';
    private static final String IN_PROGRESS = 'In Progress';
    private static final Fixtures GIVEN = new Fixtures();

    /** Records the emails the service asks for. */
    private class Outbox implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Keeps the sends.
         * @param sends the emails
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used.
         * @param asOf ignored
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    private static PW_IScreeningPipelineService service() {
        return PW_ScreeningServices.pipeline();
    }

    private static Outbox outbox() {
        Outbox box = new Outbox();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', box);
        return box;
    }

    /** Builds the records and drafts the tests start from, through the factory. */
    private class Fixtures {
        List<Contact> people(List<String> names) {
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (String name : names) {
                rows.add(
                    new Map<SObjectField, Object>{
                        Contact.FirstName => name.substringBefore(' '),
                        Contact.LastName => name.substringAfter(' '),
                        Contact.Email => name.replace(' ', '.').toLowerCase() + '@example.org'
                    }
                );
            }
            return PW_TestDataFactory.createContacts(rows);
        }

        // A plan with steps named and typed "Name:Type"; every step is required unless its name ends in "?".
        PW_Screening_Plan__c plan(String name, Id roleId, List<String> steps) {
            PW_Screening_Plan__c saved = PW_TestDataFactoryScreening.screeningPlan()
                .put('Name', name)
                .put('PW_Role__c', roleId)
                .insertOne();
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (String step : steps) {
                String stepName = step.substringBefore(':');
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Screening_Step__c.PW_Screening_Plan__c => saved.Id,
                        PW_Screening_Step__c.Name => stepName.removeEnd('?'),
                        PW_Screening_Step__c.PW_Step_Type__c => step.substringAfter(':'),
                        PW_Screening_Step__c.PW_Order__c => rows.size() + 1,
                        PW_Screening_Step__c.PW_Required__c => !stepName.endsWith('?')
                    }
                );
            }
            PW_TestDataFactoryScreening.screeningStep().insertRows(rows);
            return saved;
        }

        Map<String, Id> stepIds(Id planId) {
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

        // One Screening Progress per person and step, with a status and, after a colon, the days
        // since it was finished ('Passed:4').
        List<PW_Volunteer_Screening__c> progress(List<Id> contactIds, Id stepId, String statusAndDays) {
            Integer daysAgo = statusAndDays.contains(':') ? Integer.valueOf(statusAndDays.substringAfter(':')) : null;
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Id contactId : contactIds) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Volunteer_Screening__c.PW_Contact__c => contactId,
                        PW_Volunteer_Screening__c.PW_Screening_Step__c => stepId,
                        PW_Volunteer_Screening__c.PW_Status__c => statusAndDays.substringBefore(':'),
                        PW_Volunteer_Screening__c.PW_Completed_On__c => daysAgo == null
                            ? null
                            : Date.today().addDays(-daysAgo)
                    }
                );
            }
            return PW_TestDataFactoryScreening.volunteerScreening().insertRows(rows);
        }

        List<Id> idsOf(List<SObject> records) {
            return new List<Id>(new Map<Id, SObject>(records).keySet());
        }

        PW_ScreeningStepDraftDto stepDraft(Id stepId, String nameAndType, Integer sortOrder) {
            PW_ScreeningStepDraftDto step = new PW_ScreeningStepDraftDto();
            step.stepId = stepId;
            step.name = nameAndType.substringBefore(':');
            step.stepType = nameAndType.substringAfter(':');
            step.sortOrder = sortOrder;
            step.required = true;
            return step;
        }

        PW_ScreeningPlanDraftDto planDraft(String name, Id roleId, List<PW_ScreeningStepDraftDto> steps) {
            PW_ScreeningPlanDraftDto draft = new PW_ScreeningPlanDraftDto();
            draft.name = name;
            draft.roleId = roleId;
            draft.steps = steps;
            return draft;
        }

        String refusalOf(Callable call) {
            try {
                call.call(null, null);
            } catch (PW_Exception refusal) {
                return refusal.getLabelKey();
            }
            return null;
        }

        Integer planCount() {
            return [SELECT COUNT() FROM PW_Screening_Plan__c WITH SYSTEM_MODE LIMIT 10000];
        }

        Integer progressCount() {
            return [SELECT COUNT() FROM PW_Volunteer_Screening__c WITH SYSTEM_MODE LIMIT 10000];
        }

        Integer progressCount(Id contactId) {
            return [SELECT COUNT() FROM PW_Volunteer_Screening__c WHERE PW_Contact__c = :contactId WITH SYSTEM_MODE];
        }

        User staff(String access) {
            return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ access });
        }
    }

    /** Saves a plan draft, for refusal checks. */
    private class SavePlan implements Callable {
        final PW_ScreeningPlanDraftDto draft;
        SavePlan(PW_ScreeningPlanDraftDto draft) {
            this.draft = draft;
        }
        /**
         * Makes the call.
         * @param action ignored
         * @param args ignored
         * @return the service's answer
         */
        public Object call(String action, Map<String, Object> args) {
            return service().savePlan(draft);
        }
    }

    /** Puts people on a plan, for refusal checks. */
    private class Enroll implements Callable {
        final Id planId;
        final List<Id> contactIds;
        Enroll(Id planId, List<Id> contactIds) {
            this.planId = planId;
            this.contactIds = contactIds;
        }
        /**
         * Makes the call.
         * @param action ignored
         * @param args ignored
         * @return the service's answer
         */
        public Object call(String action, Map<String, Object> args) {
            return service().enrollVolunteers(planId, contactIds);
        }
    }

    /** Decides steps, for refusal checks. */
    private class Decide implements Callable {
        final PW_StepDecisionDto decision = new PW_StepDecisionDto();
        Decide(List<Id> progressIds, String status, String note) {
            decision.volunteerScreeningIds = progressIds;
            decision.status = status;
            decision.note = note;
        }
        /**
         * Makes the call.
         * @param action ignored
         * @param args ignored
         * @return the service's answer
         */
        public Object call(String action, Map<String, Object> args) {
            return service().decideSteps(decision);
        }
    }

    /** Books an interview, for refusal checks. */
    private class Book implements Callable {
        final PW_InterviewRequestDto request = new PW_InterviewRequestDto();
        Book(Id progressId, Datetime startsAt) {
            request.volunteerScreeningId = progressId;
            request.startsAt = startsAt;
            request.durationMinutes = 30;
            request.place = 'Main Office, Room 2';
        }
        /**
         * Makes the call.
         * @param action ignored
         * @param args ignored
         * @return the service's answer
         */
        public Object call(String action, Map<String, Object> args) {
            return service().scheduleInterview(request);
        }
    }

    /** Asks for clearance, for refusal checks. */
    private class Clear implements Callable {
        final List<Id> contactIds;
        final List<Id> roleIds;
        Clear(List<Id> contactIds, List<Id> roleIds) {
            this.contactIds = contactIds;
            this.roleIds = roleIds;
        }
        /**
         * Makes the call.
         * @param action ignored
         * @param args ignored
         * @return the service's answer
         */
        public Object call(String action, Map<String, Object> args) {
            return service().getClearance(contactIds, roleIds);
        }
    }

    @IsTest
    static void saveAScreeningPlanAndItsOrderedSteps() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Role__c mentor = PW_TestDataFactoryPrograms.role().put('Name', 'Mentor').insertOne();
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            PW_ScreeningPlanDraftDto saved = service()
                .savePlan(
                    GIVEN.planDraft(
                        'Mentor Screening',
                        mentor.Id,
                        new List<PW_ScreeningStepDraftDto>{
                            GIVEN.stepDraft(null, 'Background check:Background Check', 3),
                            GIVEN.stepDraft(null, 'Interview:Interview', 1),
                            GIVEN.stepDraft(null, 'Two references:Reference', 2)
                        }
                    )
                );
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedStatements = Limits.getDmlStatements() - statements;
            Test.stopTest();
            Assert.isTrue(usedQueries <= 3, 'Budget is 3 SOQL; used ' + usedQueries);
            Assert.isTrue(usedStatements <= 3, 'Budget is 3 DML; used ' + usedStatements);
            PW_Screening_Plan__c plan = [
                SELECT
                    Name,
                    PW_Role__c,
                    PW_Active__c,
                    (
                        SELECT Id, Name, PW_Step_Type__c, PW_Order__c, PW_Required__c
                        FROM PW_Steps__r
                        ORDER BY PW_Order__c
                    )
                FROM PW_Screening_Plan__c
                WHERE Id = :saved.planId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Mentor Screening', plan.Name, 'The plan is saved');
            Assert.areEqual(mentor.Id, plan.PW_Role__c, 'For the role');
            Assert.isTrue(plan.PW_Active__c, 'Active');
            Assert.areEqual(3, plan.PW_Steps__r.size(), 'With three steps');
            Assert.areEqual('Interview', plan.PW_Steps__r[0].Name, 'Interview first');
            Assert.areEqual('Background check', plan.PW_Steps__r[2].Name, 'Background check last');
            Assert.isTrue(plan.PW_Steps__r[1].PW_Required__c, 'Each step is required');
            Assert.areEqual('Interview', saved.steps[0].name, 'The answer is in step order');
            Assert.areEqual(plan.PW_Steps__r[0].Id, saved.steps[0].stepId, 'With a stepId for each step');
        }
    }

    @IsTest
    static void savingAPlanAgainChangesItsStepsInPlace() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Role__c mentor = PW_TestDataFactoryPrograms.role().insertOne();
            PW_Screening_Plan__c plan = GIVEN.plan(
                'Mentor Screening',
                mentor.Id,
                new List<String>{ 'Interview:Interview', 'Background check:Background Check', 'Old step:Orientation' }
            );
            Map<String, Id> ids = GIVEN.stepIds(plan.Id);
            PW_ScreeningPlanDraftDto draft = GIVEN.planDraft(
                'Mentor Screening',
                mentor.Id,
                new List<PW_ScreeningStepDraftDto>{
                    GIVEN.stepDraft(ids.get('Interview'), 'Interview:Interview', 2),
                    GIVEN.stepDraft(ids.get('Background check'), 'Background check:Background Check', 1),
                    GIVEN.stepDraft(null, 'Orientation:Orientation', 3)
                }
            );
            draft.planId = plan.Id;
            Test.startTest();
            service().savePlan(draft);
            Test.stopTest();
            List<PW_Screening_Step__c> steps = [
                SELECT Id, Name
                FROM PW_Screening_Step__c
                WHERE PW_Screening_Plan__c = :plan.Id
                WITH SYSTEM_MODE
                ORDER BY PW_Order__c
            ];
            Assert.areEqual(3, steps.size(), 'The step left out is removed');
            Assert.areEqual(ids.get('Background check'), steps[0].Id, 'Background check moved first and kept its Id');
            Assert.areEqual(ids.get('Interview'), steps[1].Id, 'Interview kept its Id');
            Assert.areEqual('Orientation', steps[2].Name, 'Orientation is added last');
            Assert.isTrue(
                [SELECT PW_Active__c FROM PW_Screening_Plan__c WHERE Id = :plan.Id WITH SYSTEM_MODE].PW_Active__c,
                'Saving again keeps the plan active'
            );
        }
    }

    @IsTest
    static void aPlanWithNoStepsNoNameOrBadIdsIsRefused() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Role__c mentor = PW_TestDataFactoryPrograms.role().insertOne();
            PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
            PW_ScreeningStepDraftDto interview = GIVEN.stepDraft(null, 'Interview:Interview', 1);
            PW_ScreeningPlanDraftDto both = GIVEN.planDraft(
                'Both',
                mentor.Id,
                new List<PW_ScreeningStepDraftDto>{ interview }
            );
            both.programId = program.Id;
            PW_ScreeningPlanDraftDto strangerStep = GIVEN.planDraft(
                'Stranger',
                mentor.Id,
                new List<PW_ScreeningStepDraftDto>{ GIVEN.stepDraft(mentor.Id, 'Interview:Interview', 1) }
            );
            Test.startTest();
            Assert.areEqual(
                'PW_Error_Scr_Plan_Has_No_Steps',
                GIVEN.refusalOf(
                    new SavePlan(GIVEN.planDraft('Mentor Screening', mentor.Id, new List<PW_ScreeningStepDraftDto>()))
                ),
                'A plan needs a step'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                GIVEN.refusalOf(
                    new SavePlan(GIVEN.planDraft('', null, new List<PW_ScreeningStepDraftDto>{ interview }))
                ),
                'A plan needs a name'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                GIVEN.refusalOf(new SavePlan(both)),
                'Never both a program and a role'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                GIVEN.refusalOf(new SavePlan(strangerStep)),
                'Steps must be its own'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                GIVEN.refusalOf(
                    new SavePlan(
                        GIVEN.planDraft(
                            'Typo',
                            mentor.Id,
                            new List<PW_ScreeningStepDraftDto>{ GIVEN.stepDraft(null, 'X:Chat', 1) }
                        )
                    )
                ),
                'A step type must be one of the six'
            );
            Assert.areEqual('PW_Error_Validation', GIVEN.refusalOf(new SavePlan(null)), 'A plan is needed');
            Test.stopTest();
            Assert.areEqual(0, GIVEN.planCount(), 'No plan is saved');
        }
    }

    @IsTest
    static void savingAPlanChangesNothingForAUserWithoutPortwoodAccess() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            Test.startTest();
            String refusal = GIVEN.refusalOf(
                new SavePlan(
                    GIVEN.planDraft(
                        'Mentor Screening',
                        null,
                        new List<PW_ScreeningStepDraftDto>{ GIVEN.stepDraft(null, 'Interview:Interview', 1) }
                    )
                )
            );
            Test.stopTest();
            Assert.isNotNull(refusal, 'The call is refused');
            Assert.areEqual(
                'PW_Error_Not_Authorized',
                GIVEN.refusalOf(new Enroll(UserInfo.getUserId(), new List<Id>{ UserInfo.getUserId() })),
                'Nor may they put anyone on a plan'
            );
        }
        Assert.areEqual(0, GIVEN.planCount(), 'No plan or step is saved');
    }

    @IsTest
    static void plansListWithTheirProgramOrRoleAndInactivePlansLast() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Role__c mentor = PW_TestDataFactoryPrograms.role().put('Name', 'Mentor').insertOne();
            PW_Program__c food = PW_TestDataFactoryPrograms.program().put('Name', 'Food Rescue').insertOne();
            PW_Screening_Plan__c mentoring = GIVEN.plan(
                'Mentor Screening',
                mentor.Id,
                new List<String>{
                    'Interview:Interview',
                    'Two references:Reference',
                    'Background check:Background Check'
                }
            );
            PW_TestDataFactoryScreening.screeningPlan()
                .put('Name', 'Pantry Screening')
                .put('PW_Program__c', food.Id)
                .insertOne();
            PW_TestDataFactoryScreening.screeningPlan()
                .put('Name', 'A Old Plan')
                .put('PW_Active__c', false)
                .insertOne();
            List<Id> both = GIVEN.idsOf(GIVEN.people(new List<String>{ 'Ana Ruiz', 'Ben Cole' }));
            GIVEN.progress(both, GIVEN.stepIds(mentoring.Id).get('Interview'), NOT_STARTED);
            Test.startTest();
            Integer queries = Limits.getQueries();
            List<PW_ScreeningPlanViewDto> plans = service().listPlans();
            Integer usedQueries = Limits.getQueries() - queries;
            Test.stopTest();
            Assert.isTrue(usedQueries <= 3, 'Budget is 3 SOQL; used ' + usedQueries);
            Assert.areEqual(3, plans.size(), 'Every plan');
            Assert.areEqual('Mentor Screening', plans[0].name, 'Active plans first, by name');
            Assert.areEqual('Mentor', plans[0].roleName, 'With the role');
            Assert.areEqual(3, plans[0].stepCount, 'Its steps');
            Assert.areEqual(2, plans[0].inProgress, 'And two people in progress');
            Assert.areEqual('Food Rescue', plans[1].programName, 'Pantry Screening is for its program');
            Assert.areEqual(0, plans[1].inProgress, 'Nobody in progress');
            Assert.areEqual('A Old Plan', plans[2].name, 'The inactive plan comes last');
            Assert.isFalse(plans[2].active, 'Marked inactive');
        }
    }

    @IsTest
    static void theBoardGroupsPeopleByTheStepTheyAreOn() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Screening_Plan__c plan = GIVEN.plan(
                'Mentor Screening',
                null,
                new List<String>{
                    'Interview:Interview',
                    'Two references:Reference',
                    'Background check:Background Check'
                }
            );
            Map<String, Id> steps = GIVEN.stepIds(plan.Id);
            List<Contact> crew = GIVEN.people(new List<String>{ 'Ana Ruiz', 'Ben Cole', 'Cara Diaz', 'Dev Shah' });
            GIVEN.progress(new List<Id>{ crew[0].Id, crew[1].Id }, steps.get('Interview'), NOT_STARTED);
            GIVEN.progress(new List<Id>{ crew[2].Id, crew[3].Id }, steps.get('Interview'), 'Passed:4');
            GIVEN.progress(new List<Id>{ crew[2].Id }, steps.get('Two references'), IN_PROGRESS);
            GIVEN.progress(new List<Id>{ crew[3].Id }, steps.get('Two references'), 'Waived:2');
            GIVEN.progress(new List<Id>{ crew[3].Id }, steps.get('Background check'), 'Passed:1');
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            List<PW_ScreeningBoardColumnDto> board = service().getBoard(plan.Id);
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
            Assert.isTrue(usedQueries <= 3, 'Budget is 3 SOQL; used ' + usedQueries);
            Assert.isTrue(usedCpu <= 1500, 'Budget is 1500 ms CPU; used ' + usedCpu);
            Assert.areEqual(3, board.size(), 'A column per step');
            Assert.areEqual('Interview', board[0].stepName, 'In step order');
            Assert.areEqual(2, board[0].cards.size(), 'Ana and Ben have not finished the Interview');
            Assert.areEqual('Ana Ruiz', board[0].cards[0].contactName, 'By name');
            Assert.areEqual(1, board[1].cards.size(), 'Cara is on Two references');
            Assert.areEqual(crew[2].Id, board[1].cards[0].contactId, 'Cara');
            Assert.areEqual(4, board[1].cards[0].daysInStep, 'Since she passed the Interview 4 days ago');
            Assert.isTrue(board[2].cards.isEmpty(), 'Dev finished every step and is not on the board');
        }
    }

    @IsTest
    static void theBoardForAPlanThatWasDeletedIsRefused() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Screening_Plan__c old = GIVEN.plan('Old Plan', null, new List<String>{ 'Interview:Interview' });
            Database.delete(old, AccessLevel.SYSTEM_MODE);
            Test.startTest();
            try {
                service().getBoard(old.Id);
                Assert.fail('A deleted plan has no board');
            } catch (PW_Exception refusal) {
                Assert.areEqual('PW_Error_Not_Found', refusal.getLabelKey(), 'Refused as not found');
            }
            Test.stopTest();
        }
    }

    @IsTest
    static void puttingPeopleOnAPlanGivesEachANotStartedStepAndNeverAStartedCheck() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Role__c mentor = PW_TestDataFactoryPrograms.role().insertOne();
            Id programId = [SELECT PW_Program__c FROM PW_Role__c WHERE Id = :mentor.Id WITH SYSTEM_MODE].PW_Program__c;
            PW_Screening_Plan__c plan = GIVEN.plan(
                'Mentor Screening',
                mentor.Id,
                new List<String>{ 'Interview:Interview', 'Background check:Background Check' }
            );
            List<Contact> pair = GIVEN.people(new List<String>{ 'Ana Ruiz', 'Ben Cole' });
            PW_Application__c approved = PW_TestDataFactoryIntake.application()
                .withContact(pair[0].Id)
                .put('PW_Program__c', programId)
                .put('PW_Status__c', 'Approved')
                .insertOne();
            Test.startTest();
            List<PW_RecordResultDto> results = service().enrollVolunteers(plan.Id, GIVEN.idsOf(pair));
            List<PW_ScreeningBoardColumnDto> board = service().getBoard(plan.Id);
            Test.stopTest();
            Assert.areEqual(2, results.size(), 'One result per person');
            Assert.isTrue(results[0].success && results[1].success, 'Both are on the plan');
            List<PW_Volunteer_Screening__c> created = [
                SELECT PW_Contact__c, PW_Status__c, PW_Application__c
                FROM PW_Volunteer_Screening__c
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(4, created.size(), 'One per person and step');
            for (PW_Volunteer_Screening__c progress : created) {
                Assert.areEqual(NOT_STARTED, progress.PW_Status__c, 'Not Started');
                Assert.areEqual(
                    progress.PW_Contact__c == pair[0].Id ? approved.Id : null,
                    progress.PW_Application__c,
                    'Linked to the approved application for the role\'s program'
                );
            }
            Assert.areEqual(2, board[0].cards.size(), 'Both are in the Interview column');
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Background_Check__c WITH SYSTEM_MODE],
                'No background check is started'
            );
        }
    }

    @IsTest
    static void someoneAlreadyOnThePlanFailsOnlyTheirOwnRow() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Screening_Plan__c plan = GIVEN.plan(
                'Mentor Screening',
                null,
                new List<String>{ 'Interview:Interview', 'Orientation:Orientation' }
            );
            List<Contact> people = GIVEN.people(new List<String>{ 'Ana Ruiz', 'Ben Cole' });
            Id ana = people[0].Id;
            Id ben = people[1].Id;
            service().enrollVolunteers(plan.Id, new List<Id>{ ana });
            Test.startTest();
            List<PW_RecordResultDto> results = service().enrollVolunteers(plan.Id, new List<Id>{ ana, ben });
            Assert.areEqual(
                'PW_Error_Scr_Already_Enrolled',
                service().enrollVolunteers(plan.Id, new List<Id>{ ana, ben })[1].errorKey,
                'Asking again: Ben is on it now too'
            );
            Test.stopTest();
            Assert.areEqual(ana, results[0].recordId, 'Rows keep the order given');
            Assert.areEqual('PW_Error_Scr_Already_Enrolled', results[0].errorKey, 'Ana is already on the plan');
            Assert.isFalse(results[0].success, 'So her row fails');
            Assert.isTrue(results[1].success, 'Ben goes on the plan');
            Assert.areEqual(2, GIVEN.progressCount(ana), 'Ana still has one record per step');
            Assert.areEqual(2, GIVEN.progressCount(ben), 'Ben has one record per step');
        }
    }

    @IsTest
    static void tooManyPeopleOrAPlanThatIsGoneOrInactiveIsRefused() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Screening_Plan__c plan = GIVEN.plan('Mentor Screening', null, new List<String>{ 'Interview:Interview' });
            List<Contact> ana = GIVEN.people(new List<String>{ 'Ana Ruiz' });
            List<Id> many = new List<Id>();
            for (Integer i = 0; i < 201; i++) {
                many.add(ana[0].Id);
            }
            PW_Screening_Plan__c retired = GIVEN.plan('Retired', null, new List<String>{ 'Interview:Interview' });
            Database.update(new PW_Screening_Plan__c(Id = retired.Id, PW_Active__c = false), AccessLevel.SYSTEM_MODE);
            Test.startTest();
            Assert.areEqual('PW_Error_Too_Many', GIVEN.refusalOf(new Enroll(plan.Id, many)), 'At most 200');
            List<PW_RecordResultDto> retiredPlan = service().enrollVolunteers(retired.Id, GIVEN.idsOf(ana));
            // Not a person, then a Contact Id for no one (its save fails), then Ana.
            List<PW_RecordResultDto> mixed = service()
                .enrollVolunteers(
                    plan.Id,
                    new List<Id>{
                        plan.Id,
                        Id.valueOf(
                            Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                                '0'.repeat(11) +
                                '1'
                        ),
                        ana[0].Id
                    }
                );
            List<PW_RecordResultDto> gone = service().enrollVolunteers(ana[0].Id, GIVEN.idsOf(ana));
            Test.stopTest();
            Assert.areEqual('PW_Error_Validation', retiredPlan[0].errorKey, 'Nobody goes on an inactive plan');
            Assert.areEqual('PW_Error_Not_Found', gone[0].errorKey, 'Nor on a plan that is not there');
            Assert.isTrue(
                new Set<String>{ 'PW_Error_Not_Found', 'PW_Error_Validation' }.contains(mixed[1].errorKey),
                'Nobody goes on the plan for an Id that is no one, and the row says why: ' + mixed[1].errorKey
            );
            Assert.areEqual(1, GIVEN.progressCount(ana[0].Id), 'Ana is only on the active plan, with its one step');
            Assert.areEqual('PW_Error_Not_Found', mixed[0].errorKey, 'An Id that is not a person is not found');
            Assert.isTrue(service().enrollVolunteers(plan.Id, new List<Id>()).isEmpty(), 'Nobody, nothing');
        }
    }

    @IsTest
    static void twoHundredPeopleGoOnAPlanInOneCallWithinBudget() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Screening_Plan__c plan = GIVEN.plan(
                'Mentor Screening',
                null,
                new List<String>{ 'Interview:Interview', 'Two references:Reference' }
            );
            List<Contact> crowd = PW_TestDataFactory.createContacts(200);
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            List<PW_RecordResultDto> results = service().enrollVolunteers(plan.Id, GIVEN.idsOf(crowd));
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedStatements = Limits.getDmlStatements() - statements;
            Integer usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
            Assert.areEqual(200, results.size(), 'A result per person');
            for (PW_RecordResultDto result : results) {
                Assert.isTrue(result.success, 'Each is on the plan');
            }
            Assert.areEqual(400, GIVEN.progressCount(), 'Two records for each person');
            Assert.isTrue(usedQueries <= 3, 'Budget is 3 SOQL; used ' + usedQueries);
            Assert.isTrue(usedStatements <= 1, 'Budget is 1 DML; used ' + usedStatements);
            Assert.isTrue(usedCpu <= 1500, 'Budget is 1500 ms CPU; used ' + usedCpu);
        }
    }

    @IsTest
    static void staffPassFailOrWaivePeopleOnAStep() {
        User coordinator = GIVEN.staff('PW_Coordinator');
        System.runAs(coordinator) {
            PW_Screening_Plan__c plan = GIVEN.plan(
                'Mentor Screening',
                null,
                new List<String>{ 'Interview:Interview', 'Two references:Reference' }
            );
            List<Contact> crew = GIVEN.people(new List<String>{ 'Ana Ruiz', 'Ben Cole', 'Cara Diaz' });
            List<PW_Volunteer_Screening__c> interviews = GIVEN.progress(
                GIVEN.idsOf(crew),
                GIVEN.stepIds(plan.Id).get('Interview'),
                IN_PROGRESS
            );
            Test.startTest();
            PW_ScreeningCardDto ana = ((List<PW_ScreeningCardDto>) new Decide(
                    new List<Id>{ interviews[0].Id },
                    'Passed',
                    null
                )
                .call(null, null))[0];
            new Decide(new List<Id>{ interviews[1].Id }, 'Failed', 'Not a fit for one-on-one work').call(null, null);
            new Decide(new List<Id>{ interviews[2].Id }, 'Waived', null).call(null, null);
            Test.stopTest();
            Map<Id, PW_Volunteer_Screening__c> saved = new Map<Id, PW_Volunteer_Screening__c>(
                [
                    SELECT PW_Status__c, PW_Completed_On__c, PW_Reviewer__c, PW_Notes__c
                    FROM PW_Volunteer_Screening__c
                    WITH SYSTEM_MODE
                    LIMIT 10000
                ]
            );
            Assert.areEqual('Passed', saved.get(interviews[0].Id).PW_Status__c, 'Ana passed');
            Assert.areEqual(Date.today(), saved.get(interviews[0].Id).PW_Completed_On__c, 'Today');
            Assert.areEqual(coordinator.Id, saved.get(interviews[0].Id).PW_Reviewer__c, 'By the coordinator');
            Assert.areEqual('Failed', saved.get(interviews[1].Id).PW_Status__c, 'Ben failed');
            Assert.areEqual('Not a fit for one-on-one work', saved.get(interviews[1].Id).PW_Notes__c, 'With the note');
            Assert.areEqual('Waived', saved.get(interviews[2].Id).PW_Status__c, 'Cara was waived');
            Assert.areEqual('Passed', ana.status, 'The answer is the updated card');
        }
    }

    @IsTest
    static void aStepDecisionMustBePassFailOrWaiveWithANoteToFailAndAtMostTwoHundred() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Screening_Plan__c plan = GIVEN.plan('Mentor Screening', null, new List<String>{ 'Interview:Interview' });
            List<PW_Volunteer_Screening__c> ana = GIVEN.progress(
                GIVEN.idsOf(GIVEN.people(new List<String>{ 'Ana Ruiz' })),
                GIVEN.stepIds(plan.Id).get('Interview'),
                IN_PROGRESS
            );
            List<Id> many = new List<Id>();
            for (Integer i = 0; i < 201; i++) {
                many.add(ana[0].Id);
            }
            Test.startTest();
            Assert.areEqual(
                'PW_Error_Validation',
                GIVEN.refusalOf(new Decide(GIVEN.idsOf(ana), NOT_STARTED, null)),
                'Not a decision'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                GIVEN.refusalOf(new Decide(GIVEN.idsOf(ana), 'Failed', ' ')),
                'Failing needs a note'
            );
            Assert.areEqual('PW_Error_Too_Many', GIVEN.refusalOf(new Decide(many, 'Passed', null)), 'At most 200');
            Assert.areEqual(
                'PW_Error_Validation',
                GIVEN.refusalOf(new Decide(null, 'Passed', null)),
                'Someone to decide'
            );
            Test.stopTest();
            Assert.areEqual(
                IN_PROGRESS,
                [SELECT PW_Status__c FROM PW_Volunteer_Screening__c WITH SYSTEM_MODE LIMIT 1].PW_Status__c,
                'Still In Progress'
            );
        }
    }

    @IsTest
    static void onlyASafetyOfficerDecidesABackgroundCheckStep() {
        User coordinator = GIVEN.staff('PW_Coordinator');
        User officer = GIVEN.staff('PW_Safety_Officer');
        PW_Screening_Plan__c plan;
        List<Id> ana;
        System.runAs(coordinator) {
            plan = GIVEN.plan('Mentor Screening', null, new List<String>{ 'Background check:Background Check' });
            ana = GIVEN.idsOf(GIVEN.people(new List<String>{ 'Ana Ruiz' }));
        }
        PW_Volunteer_Screening__c check;
        System.runAs(officer) {
            check = GIVEN.progress(ana, GIVEN.stepIds(plan.Id).get('Background check'), NOT_STARTED)[0];
        }
        Test.startTest();
        System.runAs(coordinator) {
            Assert.areEqual(
                'PW_Error_Scr_Check_Step_Locked',
                GIVEN.refusalOf(new Decide(new List<Id>{ check.Id }, 'Passed', null)),
                'A coordinator cannot decide it'
            );
        }
        Assert.areEqual(
            NOT_STARTED,
            [SELECT PW_Status__c FROM PW_Volunteer_Screening__c WHERE Id = :check.Id WITH SYSTEM_MODE].PW_Status__c,
            'Still Not Started'
        );
        System.runAs(officer) {
            outbox();
            new Decide(new List<Id>{ check.Id }, 'Passed', null).call(null, null);
        }
        Test.stopTest();
        PW_Volunteer_Screening__c decided = [
            SELECT PW_Status__c, PW_Reviewer__c
            FROM PW_Volunteer_Screening__c
            WHERE Id = :check.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Passed', decided.PW_Status__c, 'The safety officer passes the step');
        Assert.areEqual(officer.Id, decided.PW_Reviewer__c, 'As the reviewer');
    }

    @IsTest
    static void passingTwoHundredOnAStepClearsThemWithinBudget() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Role__c mentor = PW_TestDataFactoryPrograms.role().put('Name', 'Mentor').insertOne();
            PW_Screening_Plan__c plan = GIVEN.plan(
                'Mentor Screening',
                mentor.Id,
                new List<String>{ 'Interview:Interview', 'Orientation:Orientation', 'Coffee?:Orientation' }
            );
            Map<String, Id> steps = GIVEN.stepIds(plan.Id);
            List<Id> crowd = GIVEN.idsOf(PW_TestDataFactory.createContacts(200));
            GIVEN.progress(crowd, steps.get('Interview'), 'Passed:3');
            List<PW_Volunteer_Screening__c> orientations = GIVEN.progress(crowd, steps.get('Orientation'), IN_PROGRESS);
            Outbox box = outbox();
            PW_ScreeningClearedJob.portalOverride = 'https://example.org/portal/';
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            List<PW_ScreeningCardDto> cards = (List<PW_ScreeningCardDto>) new Decide(
                    GIVEN.idsOf(orientations),
                    'Passed',
                    null
                )
                .call(null, null);
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedStatements = Limits.getDmlStatements() - statements;
            Integer usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
            Assert.areEqual(200, cards.size(), 'A card per person');
            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM PW_Volunteer_Screening__c
                    WHERE
                        PW_Status__c = 'Passed'
                        AND PW_Completed_On__c = TODAY
                        AND PW_Screening_Step__c = :steps.get('Orientation')
                    WITH SYSTEM_MODE
                ],
                'All 200 passed today'
            );
            Assert.isTrue(usedQueries <= 6, 'Budget is 6 SOQL; used ' + usedQueries);
            Assert.isTrue(usedStatements <= 2, 'Budget is 2 DML; used ' + usedStatements);
            Assert.isTrue(usedCpu <= 1500, 'Budget is 1500 ms CPU; used ' + usedCpu);
            Assert.areEqual(200, box.sent.size(), 'Each finished every required step and is told so');
            Assert.areEqual('PW_Screening_Cleared', box.sent[0].templateKey, 'With the cleared email');
            Assert.areEqual('Mentor', box.sent[0].mergeValues.get('roleName'), 'For the role');
            Assert.areEqual(
                'https://example.org/portal/#/shifts',
                box.sent[0].mergeValues.get('findLink'),
                'With a link to the portal\'s shift list'
            );
        }
    }

    @IsTest
    static void noClearedEmailGoesOutWhileThePortalHasNoAddress() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Screening_Plan__c plan = GIVEN.plan('Mentor Screening', null, new List<String>{ 'Interview:Interview' });
            List<PW_Volunteer_Screening__c> interviews = GIVEN.progress(
                GIVEN.idsOf(GIVEN.people(new List<String>{ 'Ana Ruiz' })),
                GIVEN.stepIds(plan.Id).get('Interview'),
                IN_PROGRESS
            );
            Outbox box = outbox();
            PW_ScreeningClearedJob.portalOverride = '';
            Test.startTest();
            new Decide(GIVEN.idsOf(interviews), 'Passed', null).call(null, null);
            Assert.isTrue(box.sent.isEmpty(), 'The cleared email waits for the queued job');
            Test.stopTest();
            Assert.isTrue(box.sent.isEmpty(), 'With no portal address the link cannot work, so nothing is sent');
            Assert.areEqual(
                'Passed',
                [SELECT PW_Status__c FROM PW_Volunteer_Screening__c WHERE Id = :interviews[0].Id WITH SYSTEM_MODE]
                .PW_Status__c,
                'The decision is still saved'
            );
        }
    }

    @IsTest
    static void bookingAnInterviewSavesItAndEmailsThePerson() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Screening_Plan__c plan = GIVEN.plan('Mentor Screening', null, new List<String>{ 'Interview:Interview' });
            PW_Volunteer_Screening__c ana = GIVEN.progress(
                GIVEN.idsOf(GIVEN.people(new List<String>{ 'Ana Ruiz' })),
                GIVEN.stepIds(plan.Id).get('Interview'),
                NOT_STARTED
            )[0];
            Datetime tuesday = Datetime.newInstance(
                Date.today().addDays(7).toStartOfWeek().addDays(2),
                Time.newInstance(10, 0, 0, 0)
            );
            Outbox box = outbox();
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            PW_ScreeningCardDto card = (PW_ScreeningCardDto) new Book(ana.Id, tuesday).call(null, null);
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedStatements = Limits.getDmlStatements() - statements;
            Integer usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
            Assert.isTrue(usedQueries <= 3, 'Budget is 3 SOQL; used ' + usedQueries);
            Assert.isTrue(usedStatements <= 2, 'Budget is 2 DML; used ' + usedStatements);
            Assert.isTrue(usedCpu <= 800, 'Budget is 800 ms CPU; used ' + usedCpu);
            PW_Volunteer_Screening__c saved = [
                SELECT PW_Status__c, PW_Interview_At__c, PW_Interview_Minutes__c, PW_Interview_Place__c
                FROM PW_Volunteer_Screening__c
                WHERE Id = :ana.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(IN_PROGRESS, saved.PW_Status__c, 'The interview is In Progress');
            Assert.areEqual(tuesday, saved.PW_Interview_At__c, 'At next Tuesday 10:00');
            Assert.areEqual(30, saved.PW_Interview_Minutes__c, 'For 30 minutes');
            Assert.areEqual('Main Office, Room 2', saved.PW_Interview_Place__c, 'In Room 2');
            Assert.areEqual(1, box.sent.size(), 'One email');
            Assert.areEqual('PW_Interview_Booked', box.sent[0].templateKey, 'Interview booked');
            Assert.areEqual('Mentor Screening', box.sent[0].mergeValues.get('planName'), 'For the plan');
            Assert.areEqual('Main Office, Room 2', box.sent[0].mergeValues.get('interviewPlace'), 'With the place');
            PW_CalendarInviteDto invite = box.sent[0].calendarInvite;
            Assert.areEqual(
                String.valueOf(ana.Id),
                invite.eventKey,
                'The calendar file is keyed to her Screening Progress'
            );
            Assert.areEqual(tuesday, invite.startsAt, 'It starts next Tuesday at 10:00');
            Assert.areEqual(30, invite.durationMinutes, 'And lasts 30 minutes');
            Assert.areEqual('Main Office, Room 2', invite.place, 'In Room 2');
            Assert.areEqual('Mentor Screening', invite.title, 'Named for the plan');
            Assert.areEqual(IN_PROGRESS, card.status, 'The answer is her card');
        }
    }

    @IsTest
    static void anInterviewInThePastOrOnAMissingRecordIsRefused() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Screening_Plan__c plan = GIVEN.plan(
                'Mentor Screening',
                null,
                new List<String>{ 'Interview:Interview', 'Orientation:Orientation' }
            );
            List<Id> ana = GIVEN.idsOf(GIVEN.people(new List<String>{ 'Ana Ruiz' }));
            PW_Volunteer_Screening__c interview = GIVEN.progress(
                ana,
                GIVEN.stepIds(plan.Id).get('Interview'),
                NOT_STARTED
            )[0];
            PW_Volunteer_Screening__c orientation = GIVEN.progress(
                ana,
                GIVEN.stepIds(plan.Id).get('Orientation'),
                NOT_STARTED
            )[0];
            PW_Volunteer_Screening__c gone = GIVEN.progress(
                GIVEN.idsOf(GIVEN.people(new List<String>{ 'Ben Cole' })),
                GIVEN.stepIds(plan.Id).get('Interview'),
                NOT_STARTED
            )[0];
            Database.delete(gone, AccessLevel.SYSTEM_MODE);
            Datetime nextWeek = Datetime.now().addDays(7);
            Outbox box = outbox();
            Test.startTest();
            Assert.areEqual(
                'PW_Error_Not_Found',
                GIVEN.refusalOf(new Book(gone.Id, nextWeek)),
                'The record was deleted'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                GIVEN.refusalOf(new Book(interview.Id, Datetime.now().addDays(-1))),
                'Not in the past'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                GIVEN.refusalOf(new Book(orientation.Id, nextWeek)),
                'Only Interview steps'
            );
            Test.stopTest();
            Assert.isTrue(box.sent.isEmpty(), 'No email is queued');
        }
    }

    @IsTest
    static void clearanceSaysWhoFinishedEveryRequiredStepForEachRole() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Role__c mentor = PW_TestDataFactoryPrograms.role().put('Name', 'Mentor').insertOne();
            PW_Role__c sorter = PW_TestDataFactoryPrograms.role().put('Name', 'Sorter').insertOne();
            PW_Course__c safety = PW_TestDataFactoryTraining.course().insertOne();
            PW_Screening_Plan__c plan = GIVEN.plan(
                'Mentor Screening',
                mentor.Id,
                new List<String>{
                    'Interview:Interview',
                    'Background check:Background Check',
                    'Orientation?:Orientation',
                    'Safety course:Training'
                }
            );
            Map<String, Id> steps = GIVEN.stepIds(plan.Id);
            Database.update(
                new PW_Screening_Step__c(Id = steps.get('Safety course'), PW_Course__c = safety.Id),
                AccessLevel.SYSTEM_MODE
            );
            List<Contact> crew = GIVEN.people(new List<String>{ 'Ana Ruiz', 'Ben Cole', 'Dev Shah' });
            GIVEN.progress(new List<Id>{ crew[0].Id, crew[1].Id }, steps.get('Interview'), 'Passed:5');
            GIVEN.progress(new List<Id>{ crew[0].Id }, steps.get('Background check'), 'Waived:2');
            GIVEN.progress(new List<Id>{ crew[1].Id }, steps.get('Background check'), IN_PROGRESS);
            GIVEN.progress(new List<Id>{ crew[0].Id, crew[1].Id }, steps.get('Safety course'), NOT_STARTED);
            PW_TestDataFactoryTraining.courseEnrollment()
                .put('PW_Contact__c', crew[0].Id)
                .put('PW_Course__c', safety.Id)
                .put('PW_Status__c', 'Passed')
                .insertOne();
            // A cleared check is saved as Portwood code saves it: with PW_ProviderSlotsGuard on.
            PW_ProviderSlotsGuard.turnOn();
            try {
                PW_TestDataFactoryProviderSlots.backgroundCheck()
                    .put('PW_Contact__c', crew[1].Id)
                    .put('PW_Status__c', 'Clear')
                    .insertOne();
            } finally {
                PW_ProviderSlotsGuard.turnOff();
            }
            Test.startTest();
            List<PW_ClearanceViewDto> views = service()
                .getClearance(GIVEN.idsOf(crew), new List<Id>{ mentor.Id, sorter.Id });
            Test.stopTest();
            Assert.areEqual(6, views.size(), 'One per person and role');
            Assert.isTrue(views[0].cleared, 'Ana is cleared for Mentor: the course pass counts for the Training step');
            Assert.areEqual(
                new List<String>{ 'Background check', 'Safety course' },
                views[2].missingSteps,
                'Ben still needs the check step, though a Clear check record exists, and the course'
            );
            Assert.isTrue(views[1].cleared && views[3].cleared, 'Sorter has no plan, so both are cleared for it');
            Assert.areEqual(
                new List<String>{ 'Interview', 'Background check', 'Safety course' },
                views[4].missingSteps,
                'Dev is on no plan, so every required step is missing'
            );
        }
    }

    @IsTest
    static void clearanceTakesAtMostFiftyRolesAndTwoHundredPeopleWithinBudget() {
        System.runAs(GIVEN.staff('PW_Coordinator')) {
            PW_Role__c mentor = PW_TestDataFactoryPrograms.role().insertOne();
            PW_Screening_Plan__c plan = GIVEN.plan(
                'Mentor Screening',
                mentor.Id,
                new List<String>{ 'Interview:Interview', 'Background check:Background Check' }
            );
            Map<String, Id> steps = GIVEN.stepIds(plan.Id);
            List<Id> crowd = GIVEN.idsOf(PW_TestDataFactory.createContacts(200));
            List<Id> half = new List<Id>();
            for (Integer i = 0; i < 100; i++) {
                half.add(crowd[i]);
            }
            GIVEN.progress(crowd, steps.get('Interview'), 'Passed:4');
            GIVEN.progress(half, steps.get('Background check'), 'Passed:1');
            List<Id> roles = new List<Id>();
            for (Integer i = 0; i < 51; i++) {
                roles.add(mentor.Id);
            }
            Test.startTest();
            Assert.areEqual(
                'PW_Error_Too_Many',
                GIVEN.refusalOf(new Clear(new List<Id>{ crowd[0] }, roles)),
                'At most 50 roles'
            );
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            List<PW_ClearanceViewDto> views = service().getClearance(crowd, new List<Id>{ mentor.Id });
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
            Integer cleared = 0;
            for (PW_ClearanceViewDto view : views) {
                cleared += view.cleared ? 1 : 0;
                Assert.isTrue(
                    view.cleared || view.missingSteps == new List<String>{ 'Background check' },
                    'Only the check'
                );
            }
            Assert.areEqual(200, views.size(), 'A view per person');
            Assert.areEqual(100, cleared, 'Half are cleared');
            Assert.isTrue(usedQueries <= 5, 'Budget is 5 SOQL; used ' + usedQueries);
            Assert.isTrue(usedCpu <= 1500, 'Budget is 1500 ms CPU; used ' + usedCpu);
            Assert.isTrue(service().getClearance(null, null).isEmpty(), 'Nothing asked, nothing answered');
        }
    }
}
