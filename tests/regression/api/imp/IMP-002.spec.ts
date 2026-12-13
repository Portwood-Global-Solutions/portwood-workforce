// Regression script for IMP-002 (API, through the Apex REST resources): Impact service: report.
// Skeleton written by tools/generators/regression from the @card:IMP-002 scenarios in
// score/acceptance/imp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IMP-002 Impact service: report', () => {
    test.fixme(
        'The funder impact report for a period, programs, or a grant @card:IMP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IMP-002 @api @op:Impact.getImpactReport
            // Given Portwood Settings has Value of an Hour 34.79 and Small Group Size 10
            // And a Program "Food Pantry" where 12 volunteers each have 10 approved hours dated last month
            //   """
            //   Time Entry = PW_Time_Entry__c (PW_Contact__c, PW_Program__c, PW_Date__c, PW_Hours__c, PW_Status__c = Approved)
            //   """
            // And one of them also has 5 pending hours dated last month
            // And an Impact Metric "Meals Served" for "Food Pantry" with entries of 1,000 dated last month
            // And a Program "Tutoring" where 3 volunteers each have 4 approved hours dated last month and a metric "Students Tutored" with 9 entries
            // And a coordinator
            // When the coordinator asks for the impact report for last month, programs "Food Pantry" and "Tutoring", grant "City Hunger Grant"
            // Then the answer has hours 132, hourlyRate 34.79, and valueOfTime 4592.28
            // And unduplicatedVolunteers is 15
            // And the "Meals Served" row for "Food Pantry" has value 1000 and suppressed false
            // And the "Students Tutored" row for "Tutoring" has suppressed true and shows no value, because 3 volunteers is fewer than 10
            // And suppressedGroups is 1
            // And the pending hours are not counted
            // And the call stays within 6 SOQL queries and 0 DML statements
        }
    );

    test.fixme(
        'An impact report whose end date is before its start date is refused @card:IMP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IMP-002 @api @op:Impact.getImpactReport @negative
            // Given a coordinator
            // When the coordinator asks for the impact report from 2027-03-31 to 2027-03-01
            // Then the call is refused with "PW_Error_Validation"
        }
    );

    test.fixme(
        'The impact report over 200 time entries and 200 impact entries stays in budget @card:IMP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IMP-002 @api @op:Impact.getImpactReport @bulk
            // Given a Program "Food Pantry" with 20 volunteers and 200 approved Time Entries dated last month
            // And 200 Impact Entries for "Meals Served" in "Food Pantry" dated last month
            // And a coordinator
            // When the coordinator asks for the impact report for last month and "Food Pantry"
            // Then the answer adds up all 200 time entries and all 200 impact entries
            // And the call stays within 6 SOQL queries, 0 DML statements, and 6000 ms of CPU
        }
    );

    test.fixme(
        'A user without a Portwood permission set gets an empty impact report @card:IMP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IMP-002 @api @op:Impact.getImpactReport @negative @security
            // Given a Program "Food Pantry" with approved hours and impact entries last month
            // And a user with no Portwood permission set
            // When that user asks for the impact report for last month and "Food Pantry"
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And the answer holds no hours, people, or outcome rows
        }
    );

    test.fixme(
        'The grant hours export - volunteer, date, program, hours, value - as CSV @card:IMP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IMP-002 @api @op:Impact.exportHoursCsv
            // Given Portwood Settings has Value of an Hour 34.79
            // And a Program "Food Pantry" with 3 approved Time Entries last month: Ana Ruiz 4 hours, Ben Cole 2.5 hours, Ana Ruiz 1 hour
            // And 1 pending Time Entry for Cara Diaz last month
            // And a coordinator
            // When the coordinator exports the hours for last month and "Food Pantry" as CSV
            // Then the answer is a file link to a new ContentVersion whose file name ends in ".csv"
            // And the CSV has the header "Volunteer,Date,Program,Hours,Value"
            // And it has 3 rows: Ana Ruiz 4 hours value 139.16, Ben Cole 2.5 hours value 86.98, and Ana Ruiz 1 hour value 34.79
            // And Cara Diaz is not in it
            // And the call stays within 4 SOQL queries and 1 DML statement
        }
    );

    test.fixme(
        'Print the impact report through the document provider (PDF natively, branded with DocGen) @card:IMP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IMP-002 @api @op:Impact.generateFunderDocument
            // Given a Program "Food Pantry" with approved hours and impact entries last month
            // And Portwood Settings has Organization Name "Riverside Food Bank"
            // And Portwood DocGen is not installed
            // And a coordinator
            // When the coordinator prints the impact report for last month and "Food Pantry" as "Pdf"
            // Then the answer is a file link to a new ContentVersion whose file name ends in ".pdf"
            // And the PDF shows "Riverside Food Bank", the date range, the hours, the value of time, and the outcome rows
            // And the call stays within 7 SOQL queries and 1 DML statement
        }
    );

    test.fixme(
        'Printing the impact report as Word without a document provider is refused @card:IMP-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IMP-002 @api @op:Impact.generateFunderDocument @negative
            // Given Portwood DocGen is not installed
            // And a coordinator
            // When the coordinator prints the impact report for last month as "Word"
            // Then the call is refused with "PW_Error_Rec_No_Document_Provider"
            // And no ContentVersion is created
        }
    );
});
