// Regression script for ELG-001 (API, through the Apex REST resources): Eligibility service: checks.
// Skeleton written by tools/generators/regression from the @card:ELG-001 scenarios in
// score/acceptance/elg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ELG-001 Eligibility service: checks', () => {
    test.fixme(
        'Check whether each person may take each shift, and list every reason when not @card:ELG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-001 @api @op:Eligibility.checkEligibility
            // Given a Role "Warehouse Sorter" with Minimum Age 16 and Role Requirements for the Waiver Template "General Waiver 2027" and the Course "Forklift Safety"
            //   """
            //   Role = PW_Role__c (PW_Minimum_Age__c = 16)
            //   Role Requirement = PW_Role_Requirement__c (PW_Role__c, PW_Requirement__c)
            //   Requirement = PW_Requirement__c (PW_Requirement_Type__c = Waiver | Training, PW_Blocking__c = true)
            //   Waiver Signature = PW_Waiver_Acceptance__c (PW_Contact__c, PW_Waiver_Template__c, PW_Status__c, PW_Expires_On__c)
            //   Credential = PW_Qualification__c (PW_Contact__c, PW_Qualification_Type__c = Training, PW_Status__c, PW_Expires_On__c)
            //   """
            // And a Shift "Saturday Food Sort" tomorrow from 9:00 to 12:00 for that Role, with 1 Open Spot
            // And an Active volunteer "Ana Ruiz", age 30, with a Valid waiver and a Valid "Forklift Safety" Credential
            // And an Active volunteer "Ben Cole", age 15, with no Waiver Signature and an Expired "Forklift Safety" Credential
            // And an Active volunteer "Cal Diaz", age 40, with a Valid waiver and Credential and a Confirmed Assignment tomorrow from 10:00 to 13:00
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator checks Ana, Ben, and Cal against the shift
            // Then the answer has 3 results, one per person and shift
            // And Ana's result has eligible true and no reasons
            // And Ben's result has eligible false and blocking reasons with codes "BelowMinimumAge", "MissingWaiver", and "ExpiredCredential", in that order
            // And each of Ben's reasons has a messageKey, and the waiver and credential reasons have a requirementId and an actionKey
            // And Cal's result has eligible false and a blocking reason with code "Overlap"
            // And nothing is written
            // And the call stays within 10 SOQL queries and 0 DML statements
        }
    );

    test.fixme('A Do Not Place person and a full shift are both reasons @card:ELG-001', { tag: '@api' }, async () => {
        // Tags: @card:ELG-001 @api @op:Eligibility.checkEligibility
        // Given a full Shift "Saturday Food Sort" tomorrow with 1 People Needed and 1 Confirmed Assignment
        // And a volunteer "Dee Shah" with Volunteer Status "Do Not Place"
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator checks Dee against the shift
        // Then Dee's result has eligible false with reasons "DoNotPlace" (blocking) and "CapacityFull"
    });

    test.fixme('A minor whose waiver needs a guardian is told so @card:ELG-001', { tag: '@api' }, async () => {
        // Tags: @card:ELG-001 @api @op:Eligibility.checkEligibility
        // Given the Waiver Template "General Waiver 2027" has Guardian Signs for Minors checked
        // And Portwood Settings has Age Needing a Guardian 18
        // And a volunteer "Mia Ruiz", age 15, with a Waiver Signature Signed By "Self" and no Guardian
        // And a Shift tomorrow whose Role needs that waiver and has no Minimum Age
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator checks Mia against the shift
        // Then Mia's result has eligible false and a blocking reason with code "GuardianRequired"
    });

    test.fixme('An inactive Eligibility Check is skipped @card:ELG-001', { tag: '@api' }, async () => {
        // Tags: @card:ELG-001 @api @op:Eligibility.checkEligibility
        // Given the Eligibility Check "Skills" has Active unchecked
        // And a Role "Translator" with a Role Requirement for the Skill "Spanish"
        // And a Shift tomorrow for that Role with Open Spots
        // And an Active volunteer "Ana Ruiz" with no Volunteer Skill records and nothing else missing
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator checks Ana against the shift
        // Then Ana's result has eligible true and no "MissingSkill" reason
    });

    test.fixme(
        'Check whether each person is cleared for each role (screening, training, checks), ignoring dates and capacity @card:ELG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-001 @api @op:Eligibility.checkRoleClearance
            // Given a Role "Youth Mentor" with Role Requirements for a Background Check and the Course "Child Safety"
            // And a Role "Greeter" with no Role Requirements
            // And every shift of "Youth Mentor" is full
            // And a volunteer "Ana Ruiz" with a Valid Background Check Credential and a Valid "Child Safety" Credential
            // And a volunteer "Ben Cole" with a Background Check whose Status is not clear, and no "Child Safety" Credential
            // And Ana has a Confirmed Assignment that overlaps a "Youth Mentor" shift
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator checks Ana and Ben against both roles
            // Then the answer has 4 results, each with a roleId and no shiftId
            // And Ana is eligible for both roles, with no "CapacityFull" or "Overlap" reason
            // And Ben is eligible for "Greeter"
            // And Ben's "Youth Mentor" result has eligible false with reasons "BackgroundCheckNotClear" and "MissingTraining"
            // And the call stays within 8 SOQL queries and 0 DML statements
        }
    );

    test.fixme(
        'Tell the signed-in person which of these shifts they can take, and what to do about the rest @card:ELG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-001 @api @op:Eligibility.checkMyEligibility @guest
            // Given an Active volunteer "Ana Ruiz" with a Valid waiver, signed in to the portal
            // And an open Shift "Saturday Food Sort" tomorrow that needs only the waiver
            // And an open Shift "Forklift Crew" tomorrow afternoon whose Role needs the Course "Forklift Safety"
            // When Ana asks which of the two shifts she can take
            // Then the answer has 2 results, each with Ana's contactId
            // And "Saturday Food Sort" has eligible true
            // And "Forklift Crew" has eligible false with reason "MissingTraining", an actionKey, and an actionUrl to start the course
            // And the call stays within 10 SOQL queries and 0 DML statements
        }
    );

    test.fixme('The signed-in person can only ask about themselves @card:ELG-001', { tag: '@api' }, async () => {
        // Tags: @card:ELG-001 @api @op:Eligibility.checkMyEligibility @guest @security
        // Given volunteers "Ana Ruiz" and "Ben Cole"
        // And Ana is signed in to the portal
        // And an open Shift "Saturday Food Sort" tomorrow
        // When Ana asks about the shift with a body that also carries Ben's contactId
        // Then the call answers status 400 for the unknown field, or the answer has only Ana's result
        // And no result in the answer is about Ben
    });

    test.fixme('A shift the person may not see is refused @card:ELG-001', { tag: '@api' }, async () => {
        // Tags: @card:ELG-001 @api @op:Eligibility.checkMyEligibility @guest @negative @security
        // Given an Invite Only Shift "Board Retreat Setup" tomorrow
        // And an Active volunteer "Ana Ruiz" with no Invite for it, signed in to the portal
        // When Ana asks whether she can take "Board Retreat Setup"
        // Then the call is refused with "PW_Error_Not_Authorized", or the shift is answered as "PW_Error_Elg_Unknown_Shift"
        // And the answer reveals nothing about the shift
    });

    test.fixme(
        "Check eligibility is refused: We couldn't find that shift. It may have been cancelled @card:ELG-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-001 @api @op:Eligibility.checkEligibility @negative
            // Given a volunteer "Ana Ruiz"
            // And a Shift "Saturday Food Sort" that was deleted
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator checks Ana against the deleted shift's Id
            // Then the call is refused with "PW_Error_Elg_Unknown_Shift"
        }
    );

    test.fixme(
        "Check eligibility is refused: One of your organization's own sign-up checks stopped working. Tell your admin @card:ELG-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-001 @api @op:Eligibility.checkEligibility @negative
            // Given an active Eligibility Check "Local Rule" with Order 70 whose Check Class throws an error
            //   """
            //   Eligibility Check = PW_Eligibility_Check__mdt (PW_Check_Class__c = a test class that throws, PW_Order__c = 70, PW_Active__c = true, PW_Blocking__c = true)
            //   """
            // And a volunteer "Ana Ruiz" and an open Shift tomorrow
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator checks Ana against the shift
            // Then the call is refused with "PW_Error_Elg_Rule_Failed"
            // And a PW_Error_Log_Event__e event is published naming the Check Class
        }
    );

    test.fixme('Check eligibility is refused with no people or no shifts @card:ELG-001', { tag: '@api' }, async () => {
        // Tags: @card:ELG-001 @api @op:Eligibility.checkEligibility @negative
        // Given a coordinator with the PW_Coordinator permission set group
        // When the coordinator checks an empty list of people against one shift
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme(
        'Check eligibility is refused for more than 50 shifts or 200 people @card:ELG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-001 @api @op:Eligibility.checkEligibility @negative
            // Given 51 open shifts and 201 volunteers
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator checks 1 person against 51 shifts, and then 201 people against 1 shift
            // Then both calls are refused with "PW_Error_Too_Many"
        }
    );

    test.fixme(
        'Eligibility checks see nothing for a user without a Portwood permission set @card:ELG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-001 @api @op:Eligibility.checkEligibility @negative @security
            // Given a volunteer "Ana Ruiz" and an open Shift tomorrow
            // And a user with none of the PW_Coordinator, PW_Shift_Lead, PW_Event_Staff, or PW_Chapter_Coordinator permission set groups
            // When that user checks Ana against the shift
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And the answer holds no reason about Ana's waivers or credentials
        }
    );

    test.fixme(
        'Eligibility checks refuses a missing, expired, or forged session @card:ELG-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-001 @api @op:Eligibility.checkMyEligibility @guest @negative @security
            // Given an open Shift "Saturday Food Sort" tomorrow
            // And these sessions:
            //   | session                                 |
            //   | no session                              |
            //   | a blank session                         |
            //   | an expired session                      |
            //   | a revoked session                       |
            //   | a forged session                        |
            //   | a Lead session without the self scope   |
            // When checkMyEligibility is called for the shift with each session in the table
            // Then every call answers status 401 with "PW_Error_Not_Authorized"
            // And no query runs before the session check
        }
    );

    test.fixme('Check 200 people against 50 shifts in one call @card:ELG-001', { tag: '@api' }, async () => {
        // Tags: @card:ELG-001 @api @op:Eligibility.checkEligibility @bulk
        // Given 50 open shifts on 5 Roles, each Role with 2 Role Requirements, made by the factory
        // And 200 Active volunteers with mixed waivers and Credentials, made by the factory
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator checks the 200 people against the 50 shifts
        // Then the answer has 10000 results
        // And the call stays within 10 SOQL queries, 0 DML statements, 2000 ms of CPU, and 20000 rows
    });

    test.fixme('Check 200 people against 50 roles in one call @card:ELG-001', { tag: '@api' }, async () => {
        // Tags: @card:ELG-001 @api @op:Eligibility.checkRoleClearance @bulk
        // Given 50 Roles, each with 2 Role Requirements, made by the factory
        // And 200 volunteers with mixed Credentials, made by the factory
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator checks the 200 people against the 50 roles
        // Then the answer has one result per person and role
        // And the call stays within 8 SOQL queries, 0 DML statements, and 1500 ms of CPU
    });

    test.fixme('The signed-in person checks 50 shifts in one call @card:ELG-001', { tag: '@api' }, async () => {
        // Tags: @card:ELG-001 @api @op:Eligibility.checkMyEligibility @guest @bulk
        // Given an Active volunteer "Ana Ruiz" signed in to the portal
        // And 50 open shifts on 5 Roles, made by the factory
        // When Ana asks about all 50 shifts
        // Then the answer has 50 results, all with Ana's contactId
        // And the call stays within 10 SOQL queries, 0 DML statements, and 1500 ms of CPU
    });
});
