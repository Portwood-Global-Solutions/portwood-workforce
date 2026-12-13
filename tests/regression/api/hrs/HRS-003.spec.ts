// Regression script for HRS-003 (API, through the Apex REST resources): Hours service: approval.
// Skeleton written by tools/generators/regression from the @card:HRS-003 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-003 Hours service: approval', () => {
    test.fixme(
        'Hours waiting for staff approval, with lines that look wrong flagged @card:HRS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.listHoursForApproval
            // Given a Shift "Saturday Food Sort" 2 days ago from 9:00 to 12:00 in the Program "Food Pantry"
            // And Completed Assignments on it with Hours Status "Pending": "Ana Ruiz" 3.00 hours and "Ben Cole" 9.00 hours
            // And a Pending Time Entry for "Dee Shah" for 2.00 hours yesterday in Food Pantry
            // And an Approved Time Entry for "Eli Stone" yesterday in Food Pantry
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator lists hours waiting for approval in Food Pantry for the last 7 days
            // Then the answer has 3 items: Ana, Ben, and Dee
            // And Ana's item has source "Shift", hours 3.00, expectedHours 3.00, and flagged false
            // And Ben's item has hours 9.00, expectedHours 3.00, flagged true, and a flagReason
            // And Dee's item has source "TimeEntry" and no expectedHours
            // And Eli's approved entry is not listed
            // And the call stays within 4 SOQL queries and 0 DML statements
        }
    );

    test.fixme(
        'The approval list with an end date before the start date is refused @card:HRS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.listHoursForApproval @negative
            // Given a coordinator with the PW_Coordinator permission set group
            // When the coordinator lists hours waiting for approval from today to 7 days ago
            // Then the call is refused with "PW_Error_Validation"
        }
    );

    test.fixme(
        'The approval list is empty for a user without a Portwood permission set @card:HRS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.listHoursForApproval @negative @security
            // Given 5 Pending Time Entries
            // And a user with no Portwood permission set
            // When that user lists hours waiting for approval
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And no Time Entry changes
        }
    );

    test.fixme(
        'The approval list stays within budget with 200 waiting lines @card:HRS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.listHoursForApproval @bulk
            // Given 100 Completed Assignments with Hours Status "Pending" and 100 Pending Time Entries, made by the factory
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator lists all hours waiting for approval
            // Then the answer has 200 items
            // And the call stays within 4 SOQL queries and 1500 ms of CPU
        }
    );

    test.fixme(
        'Approve or reject hours (staff or Flow); approval updates totals and may earn milestones @card:HRS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.decideHours
            // Given "Ana Ruiz" has 9.00 Lifetime Hours and a Milestone "10 Hours" exists
            // And Ana has a Completed Assignment with Hours 3.00 and Hours Status "Pending"
            // And "Ben Cole" has a Pending Time Entry for 6.00 hours
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator approves Ana's Assignment hours and rejects Ben's Time Entry with note "Not a Portwood shift"
            // Then Ana's Assignment has Hours Status "Approved", Hours Approved By the coordinator, and Hours Approved On today
            // And Ben's Time Entry has Status "Rejected"
            // And the answer has 2 results, both with success true
            // And Ana's Lifetime Hours is 12.00
            // And Ben's Time Entry has Why Not Approved "Not a Portwood shift"
            // And Ana is checked for new awards through Recognition.evaluateAwards, so she earns the "10 Hours" Milestone
            // And the same decision sent through the Flow action PW_ApproveHoursAction gives the same result
            // And the call stays within 10 SOQL queries and 4 DML statements
        }
    );

    test.fixme(
        'Decide hours is refused: These hours were already approved or rejected @card:HRS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.decideHours @negative
            // Given "Ana Ruiz" has a Time Entry with Status "Approved"
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator rejects Ana's Time Entry
            // Then the result for the entry has success false and errorKey "PW_Error_Hrs_Already_Decided"
            // And Ana's Time Entry still has Status "Approved"
        }
    );

    test.fixme('Rejecting hours without a reason is refused @card:HRS-003', { tag: '@api' }, async () => {
        // Tags: @card:HRS-003 @api @op:Hours.decideHours @negative
        // Given "Ben Cole" has a Pending Time Entry for 6.00 hours
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator rejects Ben's Time Entry with no note
        // Then the call is refused with "PW_Error_Hrs_Reason_Needed"
        // And Ben's Time Entry still has Status "Pending"
    });

    test.fixme('Deciding more than 200 hours lines at once is refused @card:HRS-003', { tag: '@api' }, async () => {
        // Tags: @card:HRS-003 @api @op:Hours.decideHours @negative
        // Given 201 Pending Time Entries
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator approves all 201 in one decision
        // Then the call is refused with "PW_Error_Too_Many"
        // And every Time Entry still has Status "Pending"
    });

    test.fixme('A coordinator approves 200 hours lines in one decision @card:HRS-003', { tag: '@api' }, async () => {
        // Tags: @card:HRS-003 @api @op:Hours.decideHours @bulk
        // Given 200 Pending Time Entries for 200 different people, made by the factory
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator approves all 200 in one decision
        // Then all 200 Time Entries have Status "Approved"
        // And the call stays within 10 SOQL queries, 4 DML statements, and 4000 ms of CPU
    });

    test.fixme(
        'Hours waiting on shifts the signed-in lead leads, when the org lets leads approve @card:HRS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.listLedHoursForApproval @lead
            // Given Portwood Settings has Who Approves Hours "Shift Lead"
            //   """
            //   PW_Settings__mdt.Default.PW_Hours_Approval_Mode__c = Shift Lead
            //   """
            // And a Shift "Saturday Food Sort" yesterday whose Lead Volunteer is "Lee Grant"
            // And Completed Assignments on it with Hours Status "Pending" for "Ana Ruiz" and "Ben Cole"
            // And Lee is signed in with lead tools
            // When Lee lists hours waiting on the Saturday Food Sort shift
            // Then the answer has 2 items, for Ana and Ben, each with source "Shift"
            // And the call stays within 4 SOQL queries and 0 DML statements
        }
    );

    test.fixme(
        'List led hours for approval is refused: You can only do this for shifts you lead @card:HRS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.listLedHoursForApproval @lead @negative @security
            // Given Portwood Settings has Who Approves Hours "Shift Lead"
            // And a Shift "Sunday Pantry" yesterday whose Lead Volunteer is "Kim Oduya"
            // And "Lee Grant" is signed in with lead tools
            // When Lee lists hours waiting on the Sunday Pantry shift
            // Then the call is refused with "PW_Error_Hrs_Not_Your_Shift"
        }
    );

    test.fixme(
        'Leads cannot approve hours when the org has coordinators approve @card:HRS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.listLedHoursForApproval @lead @negative
            // Given Portwood Settings has Who Approves Hours "Coordinator"
            // And a Shift yesterday whose Lead Volunteer is "Lee Grant", with Pending hours
            // And Lee is signed in with lead tools
            // When Lee lists hours waiting on that shift
            // Then the call is refused with "PW_Error_Feature_Off"
        }
    );

    test.fixme(
        "A program's Who Approves Hours wins over Portwood Settings @card:HRS-003",
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.listLedHoursForApproval @lead @negative
            // Given Portwood Settings has Who Approves Hours "Shift Lead"
            // And a Program "Food Pantry" with Who Approves Hours "Coordinator"
            // And a Shift "Saturday Food Sort" yesterday in Food Pantry whose Lead Volunteer is "Lee Grant", with Pending hours for "Ana Ruiz"
            // And Lee is signed in with lead tools
            // When Lee lists the hours waiting on "Saturday Food Sort"
            // Then the call is refused with "PW_Error_Feature_Off"
            // And a Program with Who Approves Hours "Org Default" follows Portwood Settings, so Lee could list its shift's hours
        }
    );

    test.fixme(
        'A lead approves or rejects hours on a shift they lead, when the org lets leads approve @card:HRS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.decideLedHours @lead
            // Given Portwood Settings has Who Approves Hours "Shift Lead"
            // And a Shift "Saturday Food Sort" yesterday whose Lead Volunteer is "Lee Grant"
            // And Completed Assignments on it with Hours Status "Pending" for "Ana Ruiz" (3.00 hours) and "Ben Cole" (3.00 hours)
            // And Lee is signed in with lead tools
            // When Lee approves Ana's hours, adjusted to 2.50, and rejects Ben's hours with note "Left after 10 minutes"
            // Then Ana's Assignment has Hours 2.50 and Hours Status "Approved"
            // And Ben's Assignment has Hours Status "Rejected"
            // And the answer has 2 results, both with success true
            // And the call stays within 10 SOQL queries and 3 DML statements
        }
    );

    test.fixme('A lead cannot decide hours on a shift they do not lead @card:HRS-003', { tag: '@api' }, async () => {
        // Tags: @card:HRS-003 @api @op:Hours.decideLedHours @lead @negative @security
        // Given Portwood Settings has Who Approves Hours "Shift Lead"
        // And a Shift "Sunday Pantry" yesterday whose Lead Volunteer is "Kim Oduya", with a Pending Assignment for "Ana Ruiz"
        // And "Lee Grant" is signed in with lead tools
        // When Lee approves Ana's Sunday Pantry hours
        // Then the call is refused with "PW_Error_Hrs_Not_Your_Shift"
        // And Ana's Assignment still has Hours Status "Pending"
    });

    test.fixme(
        'Hours approval refuses a missing, expired, or forged session @card:HRS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-003 @api @op:Hours.listLedHoursForApproval @op:Hours.decideLedHours @lead @negative @security
            // Given Portwood Settings has Who Approves Hours "Shift Lead"
            // And a Shift yesterday whose Lead Volunteer is "Lee Grant", with a Pending Assignment for "Ana Ruiz"
            // And these sessions:
            //   | session                                 |
            //   | no session                              |
            //   | a blank session                         |
            //   | an expired session                      |
            //   | a revoked session                       |
            //   | a forged session                        |
            //   | Ana's session without the lead scope    |
            // When listLedHoursForApproval and decideLedHours are each called with each session in the table
            // Then every call answers status 401 with "PW_Error_Not_Authorized"
            // And no query runs before the session check
            // And Ana's Assignment still has Hours Status "Pending"
        }
    );
});
