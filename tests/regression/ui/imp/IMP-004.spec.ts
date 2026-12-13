// Regression script for IMP-004 (UI, through the screens): Make an impact report for funders.
// Skeleton written by tools/generators/regression from the @card:IMP-004 scenarios in
// score/acceptance/imp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IMP-004 Make an impact report for funders', () => {
    test.fixme('A coordinator gets last year totals for one program @card:IMP-004', { tag: '@ui' }, async () => {
        // Tags: @card:IMP-004 @api @ui @op:Impact.getImpactReport
        // Given a coordinator
        // And a Program "Food Pantry" with 12 volunteers who have 120 approved hours dated last year and 1,000 "Meals Served" dated last year
        // And 30 approved hours dated this year
        // When the coordinator opens the Impact report, picks last year and "Food Pantry", and clicks Show
        // Then the page shows 120 hours, 12 volunteers, the value of their time, and 1,000 meals served
        // And the 30 hours from this year are not counted
    });

    test.fixme('The CSV has one row per entry @card:IMP-004', { tag: '@ui' }, async () => {
        // Tags: @card:IMP-004 @api @ui @op:Impact.exportHoursCsv
        // Given a coordinator
        // And a Program "Food Pantry" with 7 approved Time Entries last month
        // When the coordinator opens the Impact report for last month and "Food Pantry" and clicks Download CSV
        // Then a CSV downloads with the header "Volunteer,Date,Program,Hours,Value" and 7 rows
    });

    test.fixme('The printed report uses the org logo @card:IMP-004', { tag: '@ui' }, async () => {
        // Tags: @card:IMP-004 @api @ui @op:Impact.generateFunderDocument
        // Given a coordinator
        // And Portwood Settings has Organization Name "Riverside Food Bank"
        // And Portwood Settings has Logo File set to the Id of the org's logo image (a Salesforce File)
        // When the coordinator opens the Impact report for last month and clicks Print as PDF
        // Then a PDF downloads whose first page shows the org logo and "Riverside Food Bank"
    });

    test.fixme('Printing as Word without DocGen explains what is missing @card:IMP-004', { tag: '@ui' }, async () => {
        // Tags: @card:IMP-004 @api @ui @op:Impact.generateFunderDocument @negative
        // Given a coordinator
        // And Portwood DocGen is not installed
        // And the Impact report shows last month for "Food Pantry"
        // When the coordinator clicks Print as Word
        // Then the step shows the message for "PW_Error_Rec_No_Document_Provider" in plain words
        // And Print as PDF still works
    });

    test.fixme(
        'The Impact report refuses an end date before the start date @card:IMP-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:IMP-004 @ui @op:Impact.getImpactReport @negative
            // Given a coordinator
            // When the coordinator picks 2027-03-31 to 2027-03-01 on the Impact report and clicks Show
            // Then the step shows the message for "PW_Error_Validation" on the dates
            // And no report is shown
        }
    );

    test.fixme('The Impact report works with the keyboard alone @card:IMP-004', { tag: '@ui' }, async () => {
        // Tags: @card:IMP-004 @ui @op:Impact.getImpactReport @a11y
        // Given a coordinator
        // When the coordinator uses the Impact report with only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
