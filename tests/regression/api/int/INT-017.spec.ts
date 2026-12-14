// Regression script for INT-017 (API, through the Apex REST resources): Intake service: count public applications that could not be saved.
// Skeleton written by tools/generators/regression from the @card:INT-017 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-017 Intake service: count public applications that could not be saved', () => {
    test.fixme('Staff count public applications that could not be saved @card:INT-017', { tag: '@api' }, async () => {
        // Tags: @card:INT-017 @api @op:Intake.getLostApplications
        // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And an active intake form "Volunteer With Us"
        // And 2 Portwood Error Log entries with Source "PW_IntakeApplicationsService.submitApplication", Severity "ERROR", and the Id of "Volunteer With Us" as Context ID, the newest an hour ago
        // And 1 such entry from 8 days ago, and 1 entry with Severity "WARNING"
        // When "Casey Coordinator" calls Intake.getLostApplications
        // Then the answer is days 7, count 2, lastAt an hour ago, and formNames ["Volunteer With Us"]
        // And the answer holds no log message, stack, or Id
    });

    test.fixme(
        'A lost application is never shown to the person who applied, or to staff without access @card:INT-017',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-017 @api @op:Intake.getLostApplications @op:Intake.submitApplication @public @negative @security
            // Given an active intake form "Volunteer With Us"
            // And a public application on it that could not be saved, logged by submitApplication
            // Then the site guest's answer was the usual thank-you, the same as for an application that was saved
            // And no portal resource answers getLostApplications
            // When a staff user with no Read on Applications calls Intake.getLostApplications
            // Then the answer is "PW_Error_Not_Authorized" with no count
        }
    );
});
