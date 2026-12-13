/**
 * SHF-008: tests of the Programs part of the ShiftGeneration service written apart from the code by a
 * separate test writer, from the Programs contract in score/contracts/shift-generation.yaml, the SHF-001
 * scenarios in score/acceptance/shf.feature, the SHF-001 test plan, and the Program, Role, Shift, and
 * Assignment model. Programs are private, so the coordinator makes the records the coordinator works on.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationProgramsService, ApexClass:PW_ShiftGenerationProgramsSelector')
private class PW_ShiftGenerationProgramsSpecTest {
    private static User specCoordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static PW_RoleDraftDto specRole(String name, Id locationId, List<Id> requirementIds) {
        PW_RoleDraftDto role = new PW_RoleDraftDto();
        role.name = name;
        role.locationId = locationId;
        role.minimumAge = 16;
        role.visibility = 'Public';
        role.requirementIds = requirementIds;
        role.skillIds = new List<Id>();
        return role;
    }

    private static PW_ProgramDraftDto specDraft(String name, List<PW_RoleDraftDto> roles) {
        PW_ProgramDraftDto draft = new PW_ProgramDraftDto();
        draft.name = name;
        draft.description = 'Sort and pack donated food.';
        draft.hoursApprover = 'Coordinator';
        draft.roles = roles;
        return draft;
    }

    private static String specRefusal(PW_ProgramDraftDto draft) {
        try {
            PW_ShiftGenerationServices.programs().saveProgramDraft(draft);
        } catch (PW_Exception e) {
            return e.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void specSavesTheScenarioDraftWithItsRoleRequirementAndSkill() {
        PW_Location__c warehouse = PW_TestDataFactoryPrograms.location()
            .put('Name', 'Main Warehouse')
            .put('PW_Time_Zone__c', 'America/Chicago')
            .insertOne();
        PW_Requirement__c waiver = PW_TestDataFactoryCompliance.requirement()
            .put('Name', 'Adult Waiver')
            .put('PW_Requirement_Type__c', 'Waiver')
            .put('PW_Active__c', true)
            .insertOne();
        PW_Skill__c forklift = PW_TestDataFactoryPeople.skill().insertOne();
        User coordinator = specCoordinator();
        PW_ProgramViewDto view;
        Integer queries;
        Integer statements;
        Integer cpu;
        System.runAs(coordinator) {
            PW_RoleDraftDto sorter = specRole('Sorter', warehouse.Id, new List<Id>{ waiver.Id });
            sorter.skillIds = new List<Id>{ forklift.Id };
            Test.startTest();
            view = PW_ShiftGenerationServices.programs()
                .saveProgramDraft(specDraft('Food Rescue', new List<PW_RoleDraftDto>{ sorter }));
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }
        Id programId = specAssertScenarioRecords(warehouse.Id, waiver.Id, forklift.Id);
        Assert.areEqual(programId, view.programId, 'The answer names the program');
        Assert.areEqual('Draft', view.status, 'The answer has status Draft');
        Assert.areEqual(1, view.roleCount, 'The answer has roleCount 1');
        Assert.areEqual(0, view.upcomingShifts, 'The answer has upcomingShifts 0');
        Assert.areEqual(0, view.openSpots, 'The answer has openSpots 0');
        Assert.areEqual(0, view.hoursToDate, 'The answer has hoursToDate 0');
        Assert.isTrue(queries <= 5, 'Within 5 SOQL queries, took ' + queries);
        Assert.isTrue(statements <= 4, 'Within 4 DML statements, took ' + statements);
        Assert.isTrue(cpu <= 1500, 'Within 1500 ms of CPU, took ' + cpu);
    }

    private static Id specAssertScenarioRecords(Id warehouseId, Id waiverId, Id skillId) {
        PW_Program__c program = [
            SELECT Name, PW_Status__c, PW_Hours_Approval_Mode__c, PW_Description__c
            FROM PW_Program__c
            WHERE Name = 'Food Rescue'
        ];
        Assert.areEqual('Draft', program.PW_Status__c, 'A saved draft is a Draft program');
        Assert.areEqual('Coordinator', program.PW_Hours_Approval_Mode__c, 'Who Approves Hours is saved');
        Assert.areEqual('Sort and pack donated food.', program.PW_Description__c, 'The description is saved');
        PW_Role__c role = [
            SELECT Name, PW_Location__c, PW_Minimum_Age__c, PW_Visibility__c
            FROM PW_Role__c
            WHERE PW_Program__c = :program.Id
        ];
        Assert.areEqual('Sorter', role.Name, 'The role is saved by name');
        Assert.areEqual(warehouseId, role.PW_Location__c, 'The role has its location');
        Assert.areEqual(16, role.PW_Minimum_Age__c, 'The role has its minimum age');
        Assert.areEqual('Public', role.PW_Visibility__c, 'The role has its Who Can See It');
        List<PW_Role_Requirement__c> links = [
            SELECT PW_Requirement__c
            FROM PW_Role_Requirement__c
            WHERE PW_Role__c = :role.Id
        ];
        Assert.areEqual(1, links.size(), 'The role has one Role Requirement');
        Assert.areEqual(waiverId, links[0].PW_Requirement__c, 'The Role Requirement is for Adult Waiver');
        List<PW_Role_Skill__c> skills = [SELECT PW_Skill__c FROM PW_Role_Skill__c WHERE PW_Role__c = :role.Id];
        Assert.areEqual(1, skills.size(), 'A Role Skill is saved for each skillId');
        Assert.areEqual(skillId, skills[0].PW_Skill__c, 'The Role Skill names the skill');
        return program.Id;
    }

    @IsTest
    static void specRefusesDraftsThatAreNotValidAndSavesNothing() {
        User coordinator = specCoordinator();
        System.runAs(coordinator) {
            PW_ProgramDraftDto blankName = specDraft(' ', new List<PW_RoleDraftDto>());
            PW_ProgramDraftDto longName = specDraft('x'.repeat(81), new List<PW_RoleDraftDto>());
            PW_ProgramDraftDto badApprover = specDraft('Food Rescue', new List<PW_RoleDraftDto>());
            badApprover.hoursApprover = 'Somebody';
            PW_RoleDraftDto badVisibility = specRole('Sorter', null, new List<Id>());
            badVisibility.visibility = 'Everyone';
            PW_RoleDraftDto blankRole = specRole(' ', null, new List<Id>());
            PW_RoleDraftDto manySkills = specRole('Sorter', null, new List<Id>());
            List<PW_Skill__c> skills = PW_TestDataFactoryPeople.skill().insertMany(21);
            for (PW_Skill__c skill : skills) {
                manySkills.skillIds.add(skill.Id);
            }
            PW_ProgramDraftDto endsFirst = specDraft('Food Rescue', new List<PW_RoleDraftDto>());
            endsFirst.startDate = Date.today().addDays(10);
            endsFirst.endDate = Date.today();
            Map<String, PW_ProgramDraftDto> cases = new Map<String, PW_ProgramDraftDto>{
                'a blank name' => blankName,
                'a name over 80 characters' => longName,
                'a Who Approves Hours that is not on the list' => badApprover,
                'a role Who Can See It that is not on the list' => specDraft(
                    'Food Rescue',
                    new List<PW_RoleDraftDto>{ badVisibility }
                ),
                'a role with a blank name' => specDraft('Food Rescue', new List<PW_RoleDraftDto>{ blankRole }),
                'a role with more than 20 skills' => specDraft('Food Rescue', new List<PW_RoleDraftDto>{ manySkills }),
                'an end date before the start date' => endsFirst
            };
            for (String name : cases.keySet()) {
                Assert.areEqual(
                    PW_Exception.LABEL_VALIDATION,
                    specRefusal(cases.get(name)),
                    'A draft with ' + name + ' is refused with PW_Error_Validation'
                );
            }
            Assert.areEqual(
                PW_Exception.LABEL_VALIDATION,
                specRefusal(null),
                'A missing draft is refused with PW_Error_Validation'
            );
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Program__c], 'A refused draft saves no program');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Role__c], 'A refused draft saves no role');
    }

    @IsTest
    static void specRefusesARequirementThatIsNotARequirement() {
        PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().insertOne();
        User coordinator = specCoordinator();
        System.runAs(coordinator) {
            Assert.areEqual(
                PW_Exception.LABEL_VALIDATION,
                specRefusal(
                    specDraft(
                        'Food Rescue',
                        new List<PW_RoleDraftDto>{ specRole('Sorter', null, new List<Id>{ warehouse.Id }) }
                    )
                ),
                'A requirementId that names a location is refused with PW_Error_Validation'
            );
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Program__c], 'Nothing is saved');
    }

    @IsTest
    static void specSavingWithTheProgramIdChangesThatProgram() {
        User coordinator = specCoordinator();
        System.runAs(coordinator) {
            PW_ProgramDraftDto draft = specDraft(
                'Food Rescue',
                new List<PW_RoleDraftDto>{ specRole('Sorter', null, new List<Id>()) }
            );
            PW_ProgramViewDto first = PW_ShiftGenerationServices.programs().saveProgramDraft(draft);
            draft.programId = first.programId;
            draft.name = 'Food Rescue Saturdays';
            draft.roles[0].roleId = [SELECT Id FROM PW_Role__c WHERE PW_Program__c = :first.programId].Id;
            PW_ProgramViewDto second = PW_ShiftGenerationServices.programs().saveProgramDraft(draft);
            Assert.areEqual(first.programId, second.programId, 'Saving with the programId changes the same program');
            Assert.areEqual('Food Rescue Saturdays', second.name, 'The answer has the new name');
        }
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Program__c], 'No second program is made');
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Role__c], 'No second role is made');
    }

    @IsTest
    static void specAUserWithNoPortwoodAccessSeesAndChangesNothing() {
        User coordinator = specCoordinator();
        PW_Program__c existing;
        System.runAs(coordinator) {
            existing = PW_TestDataFactoryPrograms.program().put('Name', 'Garden Days').insertOne();
        }
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Boolean saved = false;
        List<PW_ProgramViewDto> seen = new List<PW_ProgramViewDto>();
        System.runAs(nobody) {
            try {
                PW_ShiftGenerationServices.programs()
                    .saveProgramDraft(
                        specDraft('Food Rescue', new List<PW_RoleDraftDto>{ specRole('Sorter', null, new List<Id>()) })
                    );
                saved = true;
            } catch (Exception e) {
                saved = false;
            }
            try {
                seen = PW_ShiftGenerationServices.programs().listPrograms(null);
            } catch (Exception e) {
                seen = new List<PW_ProgramViewDto>();
            }
        }
        Assert.isFalse(saved, 'A user with no Portwood permission set cannot save a program');
        Assert.areEqual(0, seen.size(), 'A user with no Portwood permission set sees no programs');
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Program__c],
            'Only the coordinator\'s program exists: ' + existing.Name
        );
    }

    @IsTest
    static void specSavesADraftWith200RelatedRecordsInTheOrgWithinBudget() {
        PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().insertOne();
        List<PW_Requirement__c> requirements = PW_TestDataFactoryCompliance.requirement().insertMany(200);
        User coordinator = specCoordinator();
        Integer queries;
        Integer statements;
        Integer cpu;
        System.runAs(coordinator) {
            List<PW_Program__c> others = PW_TestDataFactoryPrograms.program().insertMany(200);
            List<Map<SObjectField, Object>> roles = new List<Map<SObjectField, Object>>();
            for (PW_Program__c other : others) {
                roles.add(
                    new Map<SObjectField, Object>{ PW_Role__c.PW_Program__c => other.Id, PW_Role__c.Name => 'Sorter' }
                );
            }
            PW_TestDataFactoryPrograms.role().insertRows(roles);
            List<Id> requirementIds = new List<Id>();
            for (Integer i = 0; i < 10; i++) {
                requirementIds.add(requirements[i].Id);
            }
            List<PW_RoleDraftDto> drafts = new List<PW_RoleDraftDto>();
            for (Integer i = 0; i < 20; i++) {
                drafts.add(specRole('Role ' + i, warehouse.Id, requirementIds));
            }
            Test.startTest();
            PW_ShiftGenerationServices.programs().saveProgramDraft(specDraft('Food Rescue', drafts));
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }
        Id programId = [SELECT Id FROM PW_Program__c WHERE Name = 'Food Rescue'].Id;
        Assert.areEqual(20, [SELECT COUNT() FROM PW_Role__c WHERE PW_Program__c = :programId], 'All 20 roles save');
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Role_Requirement__c WHERE PW_Role__r.PW_Program__c = :programId],
            'All 200 Role Requirements save'
        );
        Assert.isTrue(queries <= 5, 'Within 5 SOQL queries, took ' + queries);
        Assert.isTrue(statements <= 4, 'Within 4 DML statements, took ' + statements);
        Assert.isTrue(cpu <= 1500, 'Within 1500 ms of CPU, took ' + cpu);
    }

    @IsTest
    static void specPublishMakesTheScenarioProgramActiveWithinBudget() {
        User coordinator = specCoordinator();
        PW_ProgramViewDto view;
        Integer queries;
        Integer statements;
        Integer cpu;
        Id programId;
        System.runAs(coordinator) {
            PW_Program__c program = PW_TestDataFactoryPrograms.program()
                .put('Name', 'Food Rescue')
                .put('PW_Status__c', 'Draft')
                .insertOne();
            programId = program.Id;
            PW_TestDataFactoryPrograms.role().withProgram(program.Id).put('Name', 'Sorter').insertOne();
            Test.startTest();
            view = PW_ShiftGenerationServices.programs().publishProgram(program.Id);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }
        Assert.areEqual(
            'Active',
            [SELECT PW_Status__c FROM PW_Program__c WHERE Id = :programId].PW_Status__c,
            'The program\'s Status is Active'
        );
        Assert.areEqual('Active', view.status, 'The answer has status Active');
        Assert.areEqual(1, view.roleCount, 'The answer has roleCount 1');
        Assert.isTrue(queries <= 3, 'Within 3 SOQL queries, took ' + queries);
        Assert.isTrue(statements <= 1, 'Within 1 DML statement, took ' + statements);
        Assert.isTrue(cpu <= 500, 'Within 500 ms of CPU, took ' + cpu);
    }

    @IsTest
    static void specPublishRefusesAProgramWithNoRolesAndLeavesItDraft() {
        User coordinator = specCoordinator();
        String refusal;
        Id programId;
        System.runAs(coordinator) {
            programId = PW_TestDataFactoryPrograms.program()
                .put('Name', 'Food Rescue')
                .put('PW_Status__c', 'Draft')
                .insertOne()
                .Id;
            try {
                PW_ShiftGenerationServices.programs().publishProgram(programId);
            } catch (PW_Exception e) {
                refusal = e.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Shf_No_Roles', refusal, 'Publishing with no roles is refused');
        Assert.areEqual(
            'Draft',
            [SELECT PW_Status__c FROM PW_Program__c WHERE Id = :programId].PW_Status__c,
            'The program\'s Status is still Draft'
        );
    }

    @IsTest
    static void specPublishRefusesAProgramThatIsGoneOrNotAProgram() {
        User coordinator = specCoordinator();
        List<String> refusals = new List<String>();
        System.runAs(coordinator) {
            PW_Program__c gone = PW_TestDataFactoryPrograms.program().put('PW_Status__c', 'Draft').insertOne();
            delete gone;
            for (Id programId : new List<Id>{ gone.Id, null, coordinator.Id }) {
                try {
                    PW_ShiftGenerationServices.programs().publishProgram(programId);
                    refusals.add(null);
                } catch (PW_Exception e) {
                    refusals.add(e.getLabelKey());
                }
            }
        }
        Assert.areEqual('PW_Error_Not_Found', refusals[0], 'A deleted program is refused with PW_Error_Not_Found');
        Assert.isNotNull(refusals[1], 'A blank programId is refused');
        Assert.isNotNull(refusals[2], 'An Id that is not a program is refused');
    }

    @IsTest
    static void specListsTheScenarioProgramsWithTheirStaffingAndRolesByName() {
        User coordinator = specCoordinator();
        List<PW_ProgramViewDto> views;
        Integer queries;
        Integer statements;
        Integer cpu;
        System.runAs(coordinator) {
            specMakeTheListScenario();
            Test.startTest();
            views = PW_ShiftGenerationServices.programs().listPrograms(null);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }
        Assert.areEqual(2, views.size(), 'The answer has 2 ProgramViews');
        Map<String, PW_ProgramViewDto> byName = new Map<String, PW_ProgramViewDto>();
        for (PW_ProgramViewDto view : views) {
            byName.put(view.name, view);
        }
        specAssertFoodRescue(byName.get('Food Rescue'));
        PW_ProgramViewDto garden = byName.get('Garden Days');
        Assert.areEqual('Draft', garden.status, 'Garden Days is Draft');
        Assert.areEqual(0, garden.roleCount, 'Garden Days has roleCount 0');
        Assert.areEqual(0, garden.upcomingShifts, 'Garden Days has no upcoming shifts');
        Assert.areEqual(0, garden.openSpots, 'Garden Days has no open spots');
        Assert.isNotNull(garden.roles, 'A program with no roles has a list');
        Assert.areEqual(0, garden.roles.size(), 'A program with no roles has an empty list');
        Assert.isTrue(queries <= 3, 'Within 3 SOQL queries, took ' + queries);
        Assert.areEqual(0, statements, 'listPrograms changes nothing');
        Assert.isTrue(cpu <= 1000, 'Within 1000 ms of CPU, took ' + cpu);
    }

    @IsTest
    static void specListsOnlyTheProgramsOfTheChapterAsked() {
        PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne();
        PW_Chapter__c south = PW_TestDataFactoryPrograms.chapter().put('Name', 'South').insertOne();
        User coordinator = specCoordinator();
        List<PW_ProgramViewDto> views;
        System.runAs(coordinator) {
            PW_TestDataFactoryPrograms.program().put('Name', 'North Pantry').put('PW_Chapter__c', north.Id).insertOne();
            PW_TestDataFactoryPrograms.program().put('Name', 'South Pantry').put('PW_Chapter__c', south.Id).insertOne();
            views = PW_ShiftGenerationServices.programs().listPrograms(north.Id);
        }
        Assert.areEqual(1, views.size(), 'Only the asked chapter\'s programs are listed');
        Assert.areEqual('North Pantry', views[0].name, 'The North chapter\'s program is listed');
    }

    private static void specMakeTheListScenario() {
        PW_Program__c food = PW_TestDataFactoryPrograms.program()
            .put('Name', 'Food Rescue')
            .put('PW_Status__c', 'Active')
            .insertOne();
        PW_TestDataFactoryPrograms.program().put('Name', 'Garden Days').put('PW_Status__c', 'Draft').insertOne();
        PW_Role__c sorter = PW_TestDataFactoryPrograms.role()
            .withProgram(food.Id)
            .put('Name', 'Sorter')
            .put('PW_Visibility__c', 'Public')
            .insertOne();
        PW_TestDataFactoryPrograms.role()
            .withProgram(food.Id)
            .put('Name', 'Driver')
            .put('PW_Visibility__c', 'Volunteers Only')
            .insertOne();
        List<Map<SObjectField, Object>> shifts = new List<Map<SObjectField, Object>>();
        for (Integer week = 1; week <= 3; week++) {
            Datetime starts = Datetime.now().addDays(7 * week);
            shifts.add(
                new Map<SObjectField, Object>{
                    PW_Shift__c.PW_Role__c => sorter.Id,
                    PW_Shift__c.PW_Start__c => starts,
                    PW_Shift__c.PW_End__c => starts.addHours(3),
                    PW_Shift__c.PW_Capacity__c => 6,
                    PW_Shift__c.PW_Status__c => 'Open'
                }
            );
        }
        Datetime past = Datetime.now().addDays(-14);
        shifts.add(
            new Map<SObjectField, Object>{
                PW_Shift__c.PW_Role__c => sorter.Id,
                PW_Shift__c.PW_Start__c => past,
                PW_Shift__c.PW_End__c => past.addHours(7),
                PW_Shift__c.PW_Capacity__c => 6,
                PW_Shift__c.PW_Status__c => 'Completed'
            }
        );
        List<PW_Shift__c> made = PW_TestDataFactoryScheduling.shift().insertRows(shifts);
        specBook(made);
    }

    private static void specBook(List<PW_Shift__c> made) {
        List<Contact> people = PW_TestDataFactory.createContacts(16);
        List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < 10; i++) {
            bookings.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => made[Math.mod(i, 3)].Id,
                    PW_Assignment__c.PW_Contact__c => people[i].Id,
                    PW_Assignment__c.PW_Status__c => 'Confirmed'
                }
            );
        }
        for (Integer i = 10; i < 16; i++) {
            bookings.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => made[3].Id,
                    PW_Assignment__c.PW_Contact__c => people[i].Id,
                    PW_Assignment__c.PW_Status__c => 'Completed',
                    PW_Assignment__c.PW_Hours__c => 7,
                    PW_Assignment__c.PW_Hours_Status__c => 'Approved'
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(bookings);
    }

    private static void specAssertFoodRescue(PW_ProgramViewDto food) {
        Assert.areEqual('Active', food.status, 'Food Rescue is Active');
        Assert.areEqual(2, food.roleCount, 'Food Rescue has roleCount 2');
        Assert.areEqual(3, food.upcomingShifts, 'Food Rescue has 3 upcoming shifts');
        Assert.areEqual(8, food.openSpots, 'Food Rescue has 8 open spots: 18 needed, 10 confirmed');
        Assert.areEqual(42, food.hoursToDate, 'Food Rescue has 42 approved hours');
        Assert.areEqual(2, food.roles.size(), 'Food Rescue lists its 2 roles');
        Assert.areEqual('Driver', food.roles[0].name, 'Roles are listed by name: Driver first');
        Assert.areEqual('Volunteers Only', food.roles[0].visibility, 'Driver has its Who Can See It');
        Assert.areEqual('Sorter', food.roles[1].name, 'Roles are listed by name: Sorter second');
        Assert.areEqual('Public', food.roles[1].visibility, 'Sorter has its Who Can See It');
    }
}
