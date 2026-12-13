// Regression script for RET-005 (API, through the Apex REST resources): Report on who is coming back.
// Skeleton written by tools/generators/regression from the @card:RET-005 scenarios in
// score/acceptance/ret.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('RET-005 Report on who is coming back', () => {
    test.fixme('People by lifecycle stage shows @card:RET-005', { tag: '@api' }, async () => {
        // Tags: @card:RET-005 @api @ui
        // Given a coordinator
        // And volunteers with Volunteer Status: 5 "Prospect", 3 "Applicant", 20 "Active", 8 "Inactive", and 1 "Do Not Place"
        // When the coordinator opens the "People by lifecycle stage" report in the Portwood Retention Reports folder
        //   """
        //   {{org}}/lightning/o/Report/home; folder PW_Retention_Reports; report type PW_Contacts_With_Retention
        //   """
        // Then the report shows 5 Prospect, 3 Applicant, 20 Active, 8 Inactive, and 1 Do Not Place
        // And the Retention dashboard's lifecycle chart shows the same numbers
    });

    test.fixme('Lapse risk lists the top 50 @card:RET-005', { tag: '@api' }, async () => {
        // Tags: @card:RET-005 @api @ui
        // Given a coordinator
        // And 60 volunteers with Lapse Risk "High" and 40 with Lapse Risk "Low"
        // When the coordinator opens the "People at risk" report
        // Then the report lists 50 people, all with Lapse Risk "High", longest since their last shift first
        // And no one with Lapse Risk "Low" is listed
    });

    test.fixme('Reliability shows by program @card:RET-005', { tag: '@api' }, async () => {
        // Tags: @card:RET-005 @api @ui
        // Given a coordinator
        // And programs "Food Rescue" and "Tutoring"
        // And 10 volunteers serving in "Food Rescue" with Reliability Score 90 and 10 serving in "Tutoring" with Reliability Score 70
        // When the coordinator opens the "Reliability by program" report
        // Then the report shows average reliability 90 for "Food Rescue" and 70 for "Tutoring"
        // And the Retention dashboard's reliability chart shows the same numbers
    });

    test.fixme(
        'Someone without a Portwood permission set cannot open the retention reports @card:RET-005',
        { tag: '@api' },
        async () => {
            // Tags: @card:RET-005 @api @ui @negative @security
            // Given a user with no Portwood permission set
            // When that user opens Reports and looks for the Portwood Retention Reports folder
            // Then the folder and its reports are not shown to them
            // And the Retention dashboard folder is not shown to them
        }
    );

    test.fixme('Every retention report runs for a coordinator @card:RET-005', { tag: '@api' }, async () => {
        // Tags: @card:RET-005 @api @ui @negative @security
        // Given a coordinator
        //   """
        //   Only PW_Coordinator assigned; no report may use a field that permission set hides
        //   """
        // When the coordinator runs each report in the Portwood Retention Reports folder
        // Then each report runs without an error and shows every column it was built with
    });

    test.fixme('Retention reports run with 2,000 volunteers @card:RET-005', { tag: '@api' }, async () => {
        // Tags: @card:RET-005 @api @ui @bulk
        // Given a coordinator
        // And 2,000 volunteers with Volunteer Status, Lapse Risk, Reliability Score, and Assignments
        // When the coordinator runs each report in the Portwood Retention Reports folder and opens the Retention dashboard
        // Then every report finishes inside the standard report limits
        // And each dashboard chart shows the same numbers as its source report
    });
});
