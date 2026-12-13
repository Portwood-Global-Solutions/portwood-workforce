// Regression script for SHF-001 (API, through the Apex REST resources): Shift generation service: programs.
// Skeleton written by tools/generators/regression from the @card:SHF-001 scenarios in
// score/acceptance/shf.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SHF-001 Shift generation service: programs', () => {
    test.fixme(
        "Save the New program wizard's answers as a draft program with its roles and requirements @card:SHF-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft
            // Given a coordinator
            //   """
            //   User with the PW_Coordinator permission set group
            //   """
            // And a location "Main Warehouse" and an active requirement "Adult Waiver" of Type "Waiver"
            // When the coordinator saves the New program wizard's answers:
            //   """
            //   { "draft": {
            //       "name": "Food Rescue",
            //       "description": "Sort and pack donated food.",
            //       "hoursApprover": "Coordinator",
            //       "roles": [ {
            //         "name": "Sorter",
            //         "locationId": "{Main Warehouse}",
            //         "minimumAge": 16,
            //         "visibility": "Public",
            //         "requirementIds": [ "{Adult Waiver}" ],
            //         "skillIds": [] } ] } }
            //   """
            // Then a Program "Food Rescue" exists with Status "Draft" and Who Approves Hours "Coordinator"
            //   """
            //   PW_Program__c (Name, PW_Status__c = Draft, PW_Hours_Approval_Mode__c = Coordinator)
            //   """
            // And the program has one Role "Sorter" with Location "Main Warehouse", Minimum Age 16, and Who Can See It "Public"
            //   """
            //   PW_Role__c (PW_Program__c, PW_Location__c, PW_Minimum_Age__c, PW_Visibility__c)
            //   """
            // And the role has one Role Requirement for "Adult Waiver"
            //   """
            //   PW_Role_Requirement__c (PW_Role__c, PW_Requirement__c)
            //   """
            // And the answer is a ProgramView with status "Draft", roleCount 1, upcomingShifts 0, openSpots 0, and hoursToDate 0
        }
    );

    test.fixme('Saving a draft again changes the same program @card:SHF-001', { tag: '@api' }, async () => {
        // Tags: @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft
        // Given a coordinator
        // And a Draft program "Food Rescue" with one Role "Sorter"
        // When the coordinator saves the draft again with its programId, renamed "Food Rescue Saturdays", and a second role "Driver"
        // Then there is still one Program, now named "Food Rescue Saturdays", with Status "Draft"
        // And it has two Roles, "Sorter" and "Driver"
    });

    test.fixme('Save program draft is refused when the name is blank @card:SHF-001', { tag: '@api' }, async () => {
        // Tags: @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft @negative
        // Given a coordinator
        // When the coordinator saves a program draft with an empty name and no roles
        // Then the call is refused with "PW_Error_Validation"
        // And no Program is saved
    });

    test.fixme(
        'Save program draft is refused when the end date is before the start date @card:SHF-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft @negative
            // Given a coordinator
            // When the coordinator saves a program draft "Food Rescue" starting next month and ending this month
            // Then the call is refused with "PW_Error_Validation"
            // And no Program is saved
        }
    );

    test.fixme(
        'Save program draft changes nothing for a user without a Portwood permission set @card:SHF-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft @negative @security
            // Given a user with no Portwood permission set
            //   """
            //   None of PW_Admin, PW_Coordinator, PW_Chapter_Coordinator
            //   """
            // When that user saves a program draft "Food Rescue" with one role "Sorter"
            // Then the call is refused
            // And no Program or Role is saved
        }
    );

    test.fixme('Save a program draft with 200 programs already in the org @card:SHF-001', { tag: '@api' }, async () => {
        // Tags: @card:SHF-001 @api @op:ShiftGeneration.saveProgramDraft @bulk
        // Given a coordinator
        // And 200 programs already in the org, each with a role
        // When the coordinator saves a program draft "Food Rescue" with two roles, each with one requirement
        // Then the program, its two roles, and their two Role Requirements are saved
        // And the call stays within 5 SOQL queries, 4 DML statements, and 1500 ms of CPU
    });

    test.fixme('Make a program active, ready for shifts @card:SHF-001', { tag: '@api' }, async () => {
        // Tags: @card:SHF-001 @api @op:ShiftGeneration.publishProgram
        // Given a coordinator
        // And a Draft program "Food Rescue" with one Role "Sorter"
        // When the coordinator publishes "Food Rescue"
        // Then the program's Status is "Active"
        // And the answer is a ProgramView with status "Active" and roleCount 1
    });

    test.fixme(
        'Publish program is refused: Add at least one role before you publish @card:SHF-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-001 @api @op:ShiftGeneration.publishProgram @negative
            // Given a coordinator
            // And a Draft program "Food Rescue" with no roles
            // When the coordinator publishes "Food Rescue"
            // Then the call is refused with "PW_Error_Shf_No_Roles"
            // And the program's Status is still "Draft"
        }
    );

    test.fixme('Publish program is refused for a program that was deleted @card:SHF-001', { tag: '@api' }, async () => {
        // Tags: @card:SHF-001 @api @op:ShiftGeneration.publishProgram @negative
        // Given a coordinator
        // And a program "Old Program" that was deleted
        // When the coordinator publishes "Old Program"
        // Then the call is refused with "PW_Error_Not_Found"
    });

    test.fixme(
        "Programs with their staffing at a glance (Programs list, wizards' first step) @card:SHF-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-001 @api @op:ShiftGeneration.listPrograms
            // Given a coordinator
            // And an Active program "Food Rescue" with Roles "Sorter" and "Driver"
            // And "Food Rescue" has 3 upcoming shifts with 6 People Needed each, 10 Confirmed Assignments across them, and 42 approved hours so far
            // And a Draft program "Garden Days" with no roles
            // When the coordinator lists the programs
            // Then the answer has 2 ProgramViews
            // And "Food Rescue" has status "Active", roleCount 2, upcomingShifts 3, openSpots 8, and hoursToDate 42
            // And "Food Rescue" lists its roles "Driver" and "Sorter" by name, each with its Who Can See It
            // And "Garden Days" has status "Draft", roleCount 0, upcomingShifts 0, openSpots 0, and no roles
        }
    );

    test.fixme('Programs filtered to one chapter @card:SHF-001', { tag: '@api' }, async () => {
        // Tags: @card:SHF-001 @api @op:ShiftGeneration.listPrograms
        // Given a coordinator
        // And a program "North Pantry" in chapter "North" and a program "South Pantry" in chapter "South"
        //   """
        //   PW_Program__c.PW_Chapter__c -> PW_Chapter__c by Name
        //   """
        // When the coordinator lists the programs for chapter "North"
        // Then the answer has 1 ProgramView, "North Pantry"
    });
});
