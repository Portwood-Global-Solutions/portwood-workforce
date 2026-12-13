/**
 * Tests for the Programs part of the ShiftGeneration service: SHF-001 in score/tasks/shf.yaml and
 * its scenarios in score/acceptance/shf.feature. Records are made as the coordinator, who owns them,
 * because programs are private and requirements are read-only to other staff.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationProgramsService, ApexClass:PW_ShiftGenerationProgramsSelector')
private class PW_ShiftGenerationProgramsServiceTest {
    // Records what the service queues for sharing, whether or not Chapters is deployed.
    private static final SharingDouble SHARING = new SharingDouble();

    private static PW_IShiftGenerationProgramsService service() {
        return PW_ShiftGenerationServices.programs();
    }

    private static User coordinator() {
        PW_ServiceRegistry.setOverride('PW_ChaptersSharingService', SHARING);
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static PW_RoleDraftDto roleDraft(String name) {
        PW_RoleDraftDto role = new PW_RoleDraftDto();
        role.name = name;
        role.visibility = 'Public';
        role.requirementIds = new List<Id>();
        role.skillIds = new List<Id>();
        return role;
    }

    private static PW_ProgramDraftDto programDraft(String name, List<PW_RoleDraftDto> roles) {
        PW_ProgramDraftDto draft = new PW_ProgramDraftDto();
        draft.name = name;
        draft.hoursApprover = 'Org Default';
        draft.roles = roles;
        return draft;
    }

    private static PW_Program__c draftProgram(String name) {
        return PW_TestDataFactoryPrograms.program().put('Name', name).put('PW_Status__c', 'Draft').insertOne();
    }

    private static Integer programCount() {
        return [SELECT COUNT() FROM PW_Program__c WHERE Id != NULL WITH SYSTEM_MODE];
    }

    @IsTest
    static void savesTheWizardAnswersAsADraftProgramWithRolesAndRequirements() {
        System.runAs(coordinator()) {
            PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().put('Name', 'Main Warehouse').insertOne();
            PW_Requirement__c waiver = PW_TestDataFactoryCompliance.requirement()
                .put('Name', 'Adult Waiver')
                .put('PW_Requirement_Type__c', 'Waiver')
                .insertOne();
            PW_Skill__c forklift = PW_TestDataFactoryPeople.skill().insertOne();
            PW_RoleDraftDto sorter = roleDraft('Sorter');
            sorter.locationId = warehouse.Id;
            sorter.minimumAge = 16;
            sorter.requirementIds = new List<Id>{ waiver.Id };
            sorter.skillIds = new List<Id>{ forklift.Id };
            PW_ProgramDraftDto draft = programDraft('Food Rescue', new List<PW_RoleDraftDto>{ sorter });
            draft.description = 'Sort and pack donated food.';
            draft.hoursApprover = 'Coordinator';

            Test.startTest();
            PW_ProgramViewDto view = service().saveProgramDraft(draft);
            Test.stopTest();

            PW_Program__c saved = [
                SELECT Name, PW_Status__c, PW_Hours_Approval_Mode__c
                FROM PW_Program__c
                WHERE Id = :view.programId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Food Rescue', saved.Name, 'The program is named');
            Assert.areEqual('Draft', saved.PW_Status__c, 'A new program is a draft');
            Assert.areEqual('Coordinator', saved.PW_Hours_Approval_Mode__c, 'Who approves hours is saved');
            PW_Role__c role = [
                SELECT Name, PW_Location__c, PW_Minimum_Age__c, PW_Visibility__c
                FROM PW_Role__c
                WHERE PW_Program__c = :saved.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(warehouse.Id, role.PW_Location__c, 'The role location is saved');
            Assert.areEqual(16, role.PW_Minimum_Age__c, 'The minimum age is saved');
            Assert.areEqual('Public', role.PW_Visibility__c, 'Who can see it is saved');
            PW_Role_Requirement__c link = [
                SELECT PW_Requirement__c
                FROM PW_Role_Requirement__c
                WHERE PW_Role__c = :role.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(waiver.Id, link.PW_Requirement__c, 'The role asks for the waiver');
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Role_Skill__c WHERE PW_Role__c = :role.Id WITH SYSTEM_MODE],
                'One role skill'
            );
            Assert.areEqual('Draft', view.status, 'The view is a draft');
            Assert.areEqual(1, view.roleCount, 'One role');
            Assert.areEqual(0, view.upcomingShifts, 'No shifts yet');
            Assert.areEqual(0, view.openSpots, 'No open spots yet');
            Assert.areEqual(0, view.hoursToDate, 'No hours yet');
            Assert.areEqual(role.Id, view.roles[0].roleId, 'The view lists the role');
            Assert.areEqual('Public', view.roles[0].visibility, 'The role summary carries who can see it');
        }
    }

    @IsTest
    static void savingAgainChangesTheSameProgram() {
        System.runAs(coordinator()) {
            PW_Program__c program = draftProgram('Food Rescue');
            PW_Role__c sorter = PW_TestDataFactoryPrograms.role()
                .withProgram(program.Id)
                .put('Name', 'Sorter')
                .insertOne();
            List<PW_Requirement__c> waivers = PW_TestDataFactoryCompliance.requirement().insertMany(2);
            PW_Skill__c skill = PW_TestDataFactoryPeople.skill().insertOne();
            PW_TestDataFactoryCompliance.roleRequirement()
                .withRole(sorter.Id)
                .withRequirement(waivers[0].Id)
                .insertOne();
            PW_TestDataFactoryPrograms.roleSkill().withRole(sorter.Id).withSkill(skill.Id).insertOne();
            PW_RoleDraftDto keep = roleDraft('Sorter');
            keep.roleId = sorter.Id;
            keep.requirementIds = new List<Id>{ waivers[1].Id };
            keep.skillIds = new List<Id>{ skill.Id };
            PW_ProgramDraftDto draft = programDraft(
                'Food Rescue Saturdays',
                new List<PW_RoleDraftDto>{ keep, roleDraft('Driver') }
            );
            draft.programId = program.Id;

            PW_ProgramViewDto view = service().saveProgramDraft(draft);

            Assert.areEqual(1, programCount(), 'Still one program');
            PW_Program__c saved = [
                SELECT Name, PW_Status__c
                FROM PW_Program__c
                WHERE Id = :program.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Food Rescue Saturdays', saved.Name, 'The program is renamed');
            Assert.areEqual('Draft', saved.PW_Status__c, 'It is still a draft');
            Assert.areEqual(
                2,
                [SELECT COUNT() FROM PW_Role__c WHERE PW_Program__c = :program.Id WITH SYSTEM_MODE],
                'Two roles'
            );
            PW_Role_Requirement__c link = [
                SELECT PW_Requirement__c
                FROM PW_Role_Requirement__c
                WHERE PW_Role__c = :sorter.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(waivers[1].Id, link.PW_Requirement__c, 'The requirement is swapped');
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Role_Skill__c WHERE PW_Role__c = :sorter.Id WITH SYSTEM_MODE],
                'The skill stays'
            );
            Assert.areEqual(2, view.roleCount, 'The view counts both roles');
            Assert.areEqual('Driver', view.roles[0].name, 'Roles come by name');
            Assert.areEqual('Sorter', view.roles[1].name, 'Roles come by name');
        }
    }

    @IsTest
    static void rolesLeftOutAreRemovedFromADraftAndClosedOnAnActiveProgram() {
        System.runAs(coordinator()) {
            PW_Program__c draftOne = draftProgram('Garden Days');
            PW_TestDataFactoryPrograms.role().withProgram(draftOne.Id).insertOne();
            PW_Program__c active = PW_TestDataFactoryPrograms.program().put('Name', 'Food Rescue').insertOne();
            PW_Role__c oldRole = PW_TestDataFactoryPrograms.role().withProgram(active.Id).insertOne();
            PW_ProgramDraftDto draftAnswers = programDraft(
                'Garden Days',
                new List<PW_RoleDraftDto>{ roleDraft('Weeder') }
            );
            draftAnswers.programId = draftOne.Id;
            PW_ProgramDraftDto activeAnswers = programDraft(
                'Food Rescue',
                new List<PW_RoleDraftDto>{ roleDraft('Sorter') }
            );
            activeAnswers.programId = active.Id;

            service().saveProgramDraft(draftAnswers);
            PW_ProgramViewDto activeView = service().saveProgramDraft(activeAnswers);

            List<PW_Role__c> draftRoles = [
                SELECT Name
                FROM PW_Role__c
                WHERE PW_Program__c = :draftOne.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(1, draftRoles.size(), 'The left-out role is removed from a draft');
            Assert.areEqual('Weeder', draftRoles[0].Name, 'Only the new role remains');
            PW_Role__c closed = [SELECT PW_Status__c FROM PW_Role__c WHERE Id = :oldRole.Id WITH SYSTEM_MODE];
            Assert.areEqual('Closed', closed.PW_Status__c, 'The left-out role is closed on an active program');
            Assert.areEqual('Active', activeView.status, 'Re-saving keeps the program active');
            Assert.areEqual(1, activeView.roleCount, 'The view lists the draft roles only');
        }
    }

    @IsTest
    static void refusesABlankNameOrAnEndBeforeTheStart() {
        System.runAs(coordinator()) {
            PW_ProgramDraftDto backwards = programDraft('Food Rescue', new List<PW_RoleDraftDto>());
            backwards.startDate = Date.today().addMonths(1);
            backwards.endDate = Date.today();
            assertRefused(programDraft('  ', new List<PW_RoleDraftDto>()), PW_Exception.LABEL_VALIDATION);
            assertRefused(null, PW_Exception.LABEL_VALIDATION);
            assertRefused(backwards, PW_Exception.LABEL_VALIDATION);
            Assert.areEqual(0, programCount(), 'No program is saved');
        }
    }

    @IsTest
    static void refusesProgramAnswersThatAreNotValid() {
        System.runAs(coordinator()) {
            PW_Program__c other = draftProgram('Other');
            List<PW_ProgramDraftDto> drafts = new List<PW_ProgramDraftDto>();
            PW_ProgramDraftDto badApprover = programDraft('A', new List<PW_RoleDraftDto>());
            badApprover.hoursApprover = 'Nobody';
            drafts.add(badApprover);
            PW_ProgramDraftDto badChapter = programDraft('B', new List<PW_RoleDraftDto>());
            badChapter.chapterId = other.Id;
            drafts.add(badChapter);
            List<PW_RoleDraftDto> tooMany = new List<PW_RoleDraftDto>();
            for (Integer i = 0; i < 201; i++) {
                tooMany.add(roleDraft('Role ' + i));
            }
            drafts.add(programDraft('C', tooMany));
            drafts.add(programDraft('D', new List<PW_RoleDraftDto>{ null }));

            for (PW_ProgramDraftDto draft : drafts) {
                assertRefused(draft, PW_Exception.LABEL_VALIDATION);
            }
            Assert.areEqual(1, programCount(), 'No program is saved');
        }
    }

    @IsTest
    static void refusesRoleAnswersThatAreNotValid() {
        System.runAs(coordinator()) {
            PW_Program__c other = draftProgram('Other');
            PW_Requirement__c inactive = PW_TestDataFactoryCompliance.requirement()
                .put('PW_Active__c', false)
                .insertOne();
            List<PW_RoleDraftDto> roles = new List<PW_RoleDraftDto>();
            for (Integer i = 0; i < 6; i++) {
                roles.add(roleDraft('Sorter'));
            }
            roles[0].minimumAge = 400;
            roles[1].visibility = 'Everyone';
            roles[2].requirementIds = new List<Id>{ inactive.Id };
            roles[3].skillIds = new List<Id>{ other.Id };
            roles[4].requirementIds = new List<Id>{ other.Id };
            for (Integer i = 0; i < 21; i++) {
                roles[5].skillIds.add(null);
            }
            for (PW_RoleDraftDto role : roles) {
                assertRefused(
                    programDraft('Food Rescue', new List<PW_RoleDraftDto>{ role }),
                    PW_Exception.LABEL_VALIDATION
                );
            }
            Assert.areEqual(1, programCount(), 'No program is saved');
        }
    }

    @IsTest
    static void refusesRolesFromAnotherProgram() {
        System.runAs(coordinator()) {
            PW_Program__c other = draftProgram('Other');
            PW_Role__c otherRole = PW_TestDataFactoryPrograms.role().withProgram(other.Id).insertOne();
            PW_RoleDraftDto stolen = roleDraft('Sorter');
            stolen.roleId = otherRole.Id;
            PW_ProgramDraftDto twice = programDraft('Other', new List<PW_RoleDraftDto>{ stolen, stolen });
            twice.programId = other.Id;

            assertRefused(
                programDraft('Food Rescue', new List<PW_RoleDraftDto>{ stolen }),
                PW_Exception.LABEL_VALIDATION
            );
            assertRefused(twice, PW_Exception.LABEL_VALIDATION);
            Assert.areEqual(1, programCount(), 'No program is saved');
        }
    }

    @IsTest
    static void refusesARecordTheDatabaseRejectsAndSavesNothing() {
        System.runAs(coordinator()) {
            PW_Location__c gone = PW_TestDataFactoryPrograms.location().insertOne();
            delete gone;
            PW_RoleDraftDto sorter = roleDraft('Sorter');
            sorter.locationId = gone.Id;

            assertRefused(
                programDraft('Food Rescue', new List<PW_RoleDraftDto>{ sorter }),
                PW_Exception.LABEL_VALIDATION
            );
            Assert.areEqual(0, programCount(), 'The program rolls back with its role');
            Assert.isTrue(SHARING.queued.isEmpty(), 'A failed save queues nothing');
        }
    }

    @IsTest
    static void changesNothingForAUserWithoutAPortwoodPermissionSet() {
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            assertRefused(
                programDraft('Food Rescue', new List<PW_RoleDraftDto>{ roleDraft('Sorter') }),
                PW_Exception.LABEL_NOT_AUTHORIZED
            );
            try {
                service().listPrograms(null);
                Assert.fail('Listing is refused');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'Not authorized');
            }
        }
        Assert.areEqual(0, programCount(), 'No program is saved');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Role__c WHERE Id != NULL WITH SYSTEM_MODE], 'No role is saved');
    }

    @IsTest
    static void savesADraftWithTwoHundredProgramsInTheOrgWithinBudget() {
        System.runAs(coordinator()) {
            PW_TestDataFactoryPrograms.role().insertMany(200);
            List<PW_Requirement__c> requirements = PW_TestDataFactoryCompliance.requirement().insertMany(2);
            PW_RoleDraftDto sorter = roleDraft('Sorter');
            sorter.requirementIds = new List<Id>{ requirements[0].Id };
            PW_RoleDraftDto driver = roleDraft('Driver');
            driver.requirementIds = new List<Id>{ requirements[1].Id };
            PW_ProgramDraftDto draft = programDraft('Food Rescue', new List<PW_RoleDraftDto>{ sorter, driver });

            Test.startTest();
            Integer cpuBefore = Limits.getCpuTime();
            PW_ProgramViewDto view = service().saveProgramDraft(draft);
            Integer cpu = Limits.getCpuTime() - cpuBefore;
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(2, view.roleCount, 'Two roles are saved');
            Assert.areEqual(
                2,
                [
                    SELECT COUNT()
                    FROM PW_Role_Requirement__c
                    WHERE PW_Role__r.PW_Program__c = :view.programId
                    WITH SYSTEM_MODE
                ],
                'Two role requirements'
            );
            Assert.isTrue(queries <= 5, 'Within 5 SOQL: ' + queries);
            Assert.isTrue(statements <= 4, 'Within 4 DML: ' + statements);
            Assert.isTrue(cpu <= 1500, 'Within 1500 ms CPU: ' + cpu);
        }
    }

    @IsTest
    static void publishMakesTheProgramActive() {
        System.runAs(coordinator()) {
            PW_Program__c program = draftProgram('Food Rescue');
            PW_TestDataFactoryPrograms.role().withProgram(program.Id).put('Name', 'Sorter').insertOne();

            Test.startTest();
            PW_ProgramViewDto view = service().publishProgram(program.Id);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            PW_Program__c saved = [SELECT PW_Status__c FROM PW_Program__c WHERE Id = :program.Id WITH SYSTEM_MODE];
            Assert.areEqual('Active', saved.PW_Status__c, 'Active');
            Assert.areEqual('Active', view.status, 'The view is active');
            Assert.areEqual(1, view.roleCount, 'One role');
            Assert.isTrue(queries <= 3, 'Within 3 SOQL: ' + queries);
            Assert.isTrue(statements <= 1, 'Within 1 DML: ' + statements);
        }
    }

    @IsTest
    static void publishRefusesAProgramWithNoRoles() {
        System.runAs(coordinator()) {
            PW_Program__c program = draftProgram('Food Rescue');
            try {
                service().publishProgram(program.Id);
                Assert.fail('Publishing with no roles is refused');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_ShiftGenerationProgramsService.LABEL_NO_ROLES, error.getLabelKey(), 'No roles');
            }
            PW_Program__c saved = [SELECT PW_Status__c FROM PW_Program__c WHERE Id = :program.Id WITH SYSTEM_MODE];
            Assert.areEqual('Draft', saved.PW_Status__c, 'Still a draft');
        }
    }

    @IsTest
    static void publishRefusesADeletedProgram() {
        System.runAs(coordinator()) {
            PW_Program__c program = draftProgram('Old Program');
            delete program;
            for (Id programId : new List<Id>{ program.Id, null }) {
                try {
                    service().publishProgram(programId);
                    Assert.fail('Publishing a deleted program is refused');
                } catch (PW_Exception error) {
                    Assert.areEqual(
                        PW_ShiftGenerationProgramsService.LABEL_NOT_FOUND,
                        error.getLabelKey(),
                        'Not found'
                    );
                }
            }
        }
    }

    @IsTest
    static void listsProgramsWithTheirStaffingAtAGlance() {
        System.runAs(coordinator()) {
            PW_Program__c food = PW_TestDataFactoryPrograms.program().put('Name', 'Food Rescue').insertOne();
            PW_Role__c sorter = PW_TestDataFactoryPrograms.role()
                .withProgram(food.Id)
                .put('Name', 'Sorter')
                .put('PW_Visibility__c', 'Public')
                .insertOne();
            PW_TestDataFactoryPrograms.role().withProgram(food.Id).put('Name', 'Driver').insertOne();
            draftProgram('Garden Days');
            List<PW_Shift__c> upcoming = PW_TestDataFactoryScheduling.shift()
                .withRole(sorter.Id)
                .withCapacity(6)
                .insertMany(3);
            PW_Shift__c past = PW_TestDataFactoryScheduling.shift()
                .withRole(sorter.Id)
                .withStart(Datetime.now().addDays(-3))
                .withEnd(Datetime.now().addDays(-3).addHours(3))
                .withStatus('Completed')
                .insertOne();
            PW_TestDataFactoryScheduling.shift().withRole(sorter.Id).withStatus('Cancelled').insertOne();
            List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
            for (Integer i = 0; i < 10; i++) {
                bookings.add(
                    new Map<SObjectField, Object>{ PW_Assignment__c.PW_Shift__c => upcoming[Math.mod(i, 3)].Id }
                );
            }
            PW_TestDataFactoryScheduling.assignment().insertRows(bookings);
            PW_TestDataFactoryScheduling.assignment()
                .withShift(past.Id)
                .withStatus('Completed')
                .withHours(42)
                .withHoursStatus('Approved')
                .insertOne();

            Test.startTest();
            List<PW_ProgramViewDto> views = service().listPrograms(null);
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(2, views.size(), 'Two programs');
            PW_ProgramViewDto foodView = views[0];
            Assert.areEqual('Food Rescue', foodView.name, 'Programs come by name');
            Assert.areEqual('Active', foodView.status, 'Active');
            Assert.areEqual(2, foodView.roleCount, 'Two roles');
            Assert.areEqual(3, foodView.upcomingShifts, 'Three upcoming shifts, not the past or cancelled one');
            Assert.areEqual(8, foodView.openSpots, '18 needed less 10 booked');
            Assert.areEqual(42, foodView.hoursToDate, 'Approved hours so far');
            Assert.areEqual('Driver', foodView.roles[0].name, 'Roles come by name');
            Assert.areEqual('Public', foodView.roles[1].visibility, 'Each role carries who can see it');
            PW_ProgramViewDto gardenView = views[1];
            Assert.areEqual('Draft', gardenView.status, 'Draft');
            Assert.areEqual(0, gardenView.roleCount, 'No roles');
            Assert.areEqual(0, gardenView.upcomingShifts, 'No shifts');
            Assert.areEqual(0, gardenView.openSpots, 'No spots');
            Assert.isTrue(gardenView.roles.isEmpty(), 'An empty role list');
            Assert.isTrue(queries <= 3, 'Within 3 SOQL: ' + queries);
        }
    }

    @IsTest
    static void listsTheProgramsOfOneChapter() {
        System.runAs(coordinator()) {
            List<PW_Chapter__c> chapters = PW_TestDataFactoryPrograms.chapter().insertMany(2);
            PW_TestDataFactoryPrograms.program()
                .put('Name', 'North Pantry')
                .put('PW_Chapter__c', chapters[0].Id)
                .insertOne();
            PW_TestDataFactoryPrograms.program()
                .put('Name', 'South Pantry')
                .put('PW_Chapter__c', chapters[1].Id)
                .insertOne();

            List<PW_ProgramViewDto> views = service().listPrograms(chapters[0].Id);

            Assert.areEqual(1, views.size(), 'One program in the chapter');
            Assert.areEqual('North Pantry', views[0].name, 'The North program');
        }
    }

    @IsTest
    static void aNewProgramIsQueuedForSharingOnce() {
        System.runAs(coordinator()) {
            Test.startTest();
            PW_ProgramViewDto view = service()
                .saveProgramDraft(programDraft('Book Drive', new List<PW_RoleDraftDto>{ roleDraft('Sorter') }));
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(new List<List<Id>>{ new List<Id>{ view.programId } }, SHARING.queued, 'Queued once');
            Assert.isTrue(statements <= 4, 'Within 4 DML: ' + statements);
        }
    }

    @IsTest
    static void aSaveThatMovesTheProgramToAnotherChapterQueuesIt() {
        System.runAs(coordinator()) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().insertOne();
            PW_Program__c program = draftProgram('Book Drive');
            PW_ProgramDraftDto draft = programDraft('Book Drive', new List<PW_RoleDraftDto>{ roleDraft('Sorter') });
            draft.programId = program.Id;

            service().saveProgramDraft(draft);
            Assert.isTrue(SHARING.queued.isEmpty(), 'A save that keeps the chapter queues nothing');
            service().publishProgram(program.Id);
            Assert.isTrue(SHARING.queued.isEmpty(), 'Publishing queues nothing');
            draft.chapterId = north.Id;
            service().saveProgramDraft(draft);

            Assert.areEqual(new List<List<Id>>{ new List<Id>{ program.Id } }, SHARING.queued, 'The move is queued');
        }
    }

    @IsTest
    static void aSharingFailureIsLoggedAndTheSaveStands() {
        System.runAs(coordinator()) {
            SHARING.fails = true;

            Test.startTest();
            PW_ProgramViewDto view = service()
                .saveProgramDraft(programDraft('Book Drive', new List<PW_RoleDraftDto>{ roleDraft('Sorter') }));
            Test.stopTest();

            Assert.areEqual(1, programCount(), 'The program is saved');
            List<PW_Error_Log__c> logs = [
                SELECT PW_Context_Id__c
                FROM PW_Error_Log__c
                WHERE PW_Source__c LIKE 'PW_ShiftGenerationProgramsService%'
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(1, logs.size(), 'The failure is logged');
            Assert.areEqual(String.valueOf(view.programId), logs[0].PW_Context_Id__c, 'For the program');
        }
    }

    /**
     * Stands in for the Chapters sharing service: records what is queued, or fails.
     */
    private class SharingDouble implements PW_IChaptersSharingService {
        private final List<List<Id>> queued = new List<List<Id>>();
        private Boolean fails = false;

        /**
         * Stands in for Chapters.recalculateSharing.
         * @param chapterIds the Ids
         * @return how many
         */
        public Integer recalculateSharing(List<Id> chapterIds) {
            return 0;
        }

        /**
         * Stands in for Chapters.shareChapterRecords.
         * @param recordIds the Ids
         * @return how many
         */
        public Integer shareChapterRecords(List<Id> recordIds) {
            return 0;
        }

        /**
         * Stands in for Chapters.queueSharing.
         * @param recordIds the Ids
         * @return how many
         */
        public Integer queueSharing(List<Id> recordIds) {
            if (fails) {
                throw new PW_Exception('Sharing is not available');
            }
            queued.add(recordIds);
            return recordIds.size();
        }
    }

    private static void assertRefused(PW_ProgramDraftDto draft, String labelKey) {
        try {
            service().saveProgramDraft(draft);
            Assert.fail('The draft is refused');
        } catch (PW_Exception error) {
            Assert.areEqual(labelKey, error.getLabelKey(), 'Refused with ' + labelKey);
        }
    }
}
