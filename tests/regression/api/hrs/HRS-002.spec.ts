// Regression script for HRS-002 (API, through the Apex REST resources): Hours service: entry.
// Skeleton written by tools/generators/regression from the @card:HRS-002 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-002 Hours service: entry', () => {
    test.fixme('Staff log hours for one person @card:HRS-002', { tag: '@api' }, async () => {
        // Tags: @card:HRS-002 @api @op:Hours.logHours
        // Given a volunteer "Ana Ruiz" with 10.00 Lifetime Hours
        // And a Program "Food Pantry" with Who Approves Hours "Coordinator"
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator logs 2.5 hours for Ana on yesterday's date in Food Pantry with "Sorted donations at the back dock"
        //   """
        //   request = { contactIds: [<Ana>], entries: [{ programId: <Food Pantry>, entryDate: <yesterday>, hours: 2.5, description: "Sorted donations at the back dock" }] }
        //   """
        // Then a Time Entry exists for Ana with Date yesterday, Hours 2.50, Program "Food Pantry", What Was Done "Sorted donations at the back dock"
        //   """
        //   Time Entry = PW_Time_Entry__c (PW_Contact__c, PW_Date__c, PW_Hours__c, PW_Program__c, PW_Description__c, PW_Status__c)
        //   """
        // And the Time Entry has Status "Approved", Approved By the coordinator, and Approved On today, because staff logged it
        // And Ana's Lifetime Hours is 12.50
        // And the answer lists that line with source "TimeEntry" and status "Approved"
        // And the call stays within 8 SOQL queries and 2 DML statements
    });

    test.fixme(
        'Log hours is refused: That is more hours than fit in one day @card:HRS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-002 @api @op:Hours.logHours @negative
            // Given a volunteer "Ana Ruiz"
            // And a coordinator with the PW_Coordinator permission set group
            // And Portwood Settings has Most Hours in a Day 12, the default
            // When the coordinator logs 13 hours for Ana on yesterday's date
            // Then the call is refused with "PW_Error_Hrs_Hours_Too_High"
            // And no Time Entry is created
        }
    );

    test.fixme(
        'Logging hours changes nothing for a user without a Portwood permission set @card:HRS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-002 @api @op:Hours.logHours @negative @security
            // Given a volunteer "Ana Ruiz"
            // And a user with no Portwood permission set
            // When that user logs 2 hours for Ana on yesterday's date
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And no Time Entry is created
        }
    );

    test.fixme('The signed-in person submits off-site hours for approval @card:HRS-002', { tag: '@api' }, async () => {
        // Tags: @card:HRS-002 @api @op:Hours.submitTimeEntry @guest
        // Given a Program "Youth Mentoring" with Who Approves Hours "Coordinator"
        // And Ana is signed in to the portal
        // When Ana submits 2 hours for yesterday in Youth Mentoring with "Phone mentoring call"
        // Then a Time Entry exists for Ana with Hours 2.00, Date yesterday, Program "Youth Mentoring", and Status "Pending"
        // And the answer has source "TimeEntry", status "Pending", and Ana's contactId
        // And Ana's Lifetime Hours do not change until the entry is approved
        // And the call stays within 3 SOQL queries and 1 DML statement
    });

    test.fixme(
        "Submitting hours against another person's placement is refused @card:HRS-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-002 @api @op:Hours.submitTimeEntry @guest @negative @security
            // Given a Placement for "Ben Cole"
            // And "Ana Ruiz" is signed in to the portal
            // When Ana submits 2 hours for yesterday against Ben's Placement
            // Then the call is refused with "PW_Error_Not_Authorized"
            // And no Time Entry is created
        }
    );

    test.fixme(
        "The signed-in person's hours lines and their approval status @card:HRS-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-002 @api @op:Hours.listMyHours @guest
            // Given "Ana Ruiz" has a Completed Assignment 10 days ago with Hours 3.00 and Hours Status "Approved"
            // And Ana has a Time Entry 5 days ago for 2.00 hours with Status "Pending"
            // And Ana has a Time Entry 3 days ago for 1.00 hour with Status "Rejected"
            // And "Ben Cole" has a Time Entry 4 days ago for 6.00 hours
            // And Ana is signed in to the portal
            // When Ana asks for her hours for the last 30 days
            // Then the answer lists 3 lines, newest first
            // And the lines are source "Shift" status "Approved" 3.00, source "TimeEntry" status "Pending" 2.00, and source "TimeEntry" status "Rejected" 1.00
            // And no line belongs to Ben
        }
    );

    test.fixme(
        'My hours with an end date before the start date is refused @card:HRS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-002 @api @op:Hours.listMyHours @guest @negative
            // Given Ana is signed in to the portal
            // When Ana asks for her hours from today to 30 days ago
            // Then the call is refused with "PW_Error_Validation" and status 400
        }
    );

    test.fixme(
        "The signed-in person's totals and the value of their time (My Dashboard, hours statement) @card:HRS-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-002 @api @op:Hours.getMyHoursTotals @guest
            // Given Portwood Settings has Value of an Hour 34.79
            //   """
            //   PW_Settings__mdt.Default.PW_Volunteer_Hour_Value__c = 34.79
            //   """
            // And "Ana Ruiz" has Hours This Year 12.00, Lifetime Hours 40.00, Shifts Completed 9, No-Shows 1, First Service Date 2 years ago, and Last Shift Date 3 days ago
            // And Ana is signed in to the portal
            // When Ana opens her totals
            // Then the answer has hoursThisYear 12.00, lifetimeHours 40.00, shiftsCompleted 9, and noShows 1
            // And valueOfTime is 1391.60 (40.00 hours times 34.79)
            // And firstServedOn is 2 years ago and lastServedOn is 3 days ago
            // And the answer is about Ana only, whatever Id is sent
        }
    );

    test.fixme(
        'Totals for people (Volunteer 360 header, volunteer summary card) @card:HRS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-002 @api @op:Hours.getHoursTotals
            // Given "Ana Ruiz" with Hours This Year 12.00 and Lifetime Hours 40.00
            // And "Ben Cole" with Hours This Year 0 and Lifetime Hours 0
            // And Portwood Settings has Value of an Hour 34.79
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator asks for totals for Ana and Ben
            // Then the answer has two entries in the same order
            // And Ana's entry has hoursThisYear 12.00, lifetimeHours 40.00, and valueOfTime 1391.60
            // And Ben's entry has hoursThisYear 0, lifetimeHours 0, valueOfTime 0, and no firstServedOn
        }
    );

    test.fixme('Totals for more than 200 people are refused @card:HRS-002', { tag: '@api' }, async () => {
        // Tags: @card:HRS-002 @api @op:Hours.getHoursTotals @negative
        // Given 201 Contacts
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator asks for totals for all 201
        // Then the call is refused with "PW_Error_Too_Many"
    });

    test.fixme('Totals for 200 people in one call @card:HRS-002', { tag: '@api' }, async () => {
        // Tags: @card:HRS-002 @api @op:Hours.getHoursTotals @bulk
        // Given 200 Contacts with rolled-up hours, made by the factory
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator asks for totals for all 200
        // Then the answer has 200 entries
        // And the call stays within 2 SOQL queries, 0 DML statements, and 500 ms of CPU
    });

    test.fixme(
        'Nightly and on demand, roll hours from Assignments and Time Entries up to each Contact @card:HRS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-002 @api @op:Hours.recalculateTotals @system
            // Given the year starts in January
            // And "Ana Ruiz" has Completed Assignments with Hours Status "Approved": 3.00 hours on a day earlier this year and 4.00 hours on a day last year
            // And Ana has an Approved Time Entry for 2.00 hours earlier this year and a Pending Time Entry for 6.00 hours earlier this year
            // And Ana has one Assignment with Status "No Show" earlier this year
            // And Ana's rolled-up fields are all blank
            // When the totals are recalculated for Ana
            // Then Ana's Lifetime Hours is 9.00 and Hours This Year is 5.00
            // And Ana's Shifts Completed is 2 and No-Shows is 1
            // And Ana's First Service Date is the day of last year's shift and Last Shift Date is the day of this year's shift
            //   """
            //   Contact.PW_Lifetime_Hours__c, PW_Hours_This_Year__c, PW_Shifts_Completed__c,
            //   PW_No_Show_Count__c, PW_First_Service_Date__c, PW_Last_Shift_Date__c
            //   """
            // And the Pending 6.00 hours are not counted
            // And the answer is 1, the number of Contacts updated
        }
    );

    test.fixme('Recalculate totals for 200 people in one call @card:HRS-002', { tag: '@api' }, async () => {
        // Tags: @card:HRS-002 @api @op:Hours.recalculateTotals @system @bulk
        // Given 200 Contacts, each with 3 Completed Assignments and 2 Approved Time Entries, made by the factory
        // When the totals are recalculated for all 200
        // Then each Contact's Lifetime Hours equals the sum of their approved hours
        // And the answer is 200
        // And the call stays within 4 SOQL queries, 1 DML statement, and 5000 ms of CPU
    });

    test.fixme(
        'The nightly hours rollup job updates 200 people in one batch @card:HRS-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-002 @api @op:Hours.recalculateTotals @system @bulk
            // Given 200 Contacts with approved hours whose rolled-up fields are out of date
            // When PW_HoursRollupJob runs one batch of 200
            // Then every one of the 200 Contacts has up-to-date Lifetime Hours and Hours This Year
            // And the batch stays within the budget of recalculateTotals: 4 SOQL queries and 1 DML statement
        }
    );

    test.fixme('Hours entry refuses a missing, expired, or forged session @card:HRS-002', { tag: '@api' }, async () => {
        // Tags: @card:HRS-002 @api @op:Hours.submitTimeEntry @op:Hours.listMyHours @op:Hours.getMyHoursTotals @guest @negative @security
        // Given these sessions:
        //   | session                                |
        //   | no session                             |
        //   | a blank session                        |
        //   | an expired session                     |
        //   | a revoked session                      |
        //   | a forged session                       |
        //   | a lead-only session without the self scope |
        // When submitTimeEntry, listMyHours, and getMyHoursTotals are each called with each session in the table
        // Then every call answers status 401 with "PW_Error_Not_Authorized"
        // And no query runs before the session check
        // And no Time Entry is created
    });
});
