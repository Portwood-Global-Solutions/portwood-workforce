// Regression script for INT-018 (API, through the Apex REST resources): Applications: a warning when public applications could not be saved.
// Skeleton written by tools/generators/regression from the @card:INT-018 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-018 Applications: a warning when public applications could not be saved', () => {
    test.fixme(
        'Coordinators see that public applications could not be saved @card:INT-018',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-018 @api @ui @op:Intake.getLostApplications
            // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And an active intake form "Volunteer With Us"
            // And 2 Portwood Error Log entries with Source "PW_IntakeApplicationsService.submitApplication", Severity "ERROR", and the Id of "Volunteer With Us" as Context ID, the newest an hour ago
            // And 1 such entry from 8 days ago, and 1 entry with Severity "WARNING"
            // When "Casey Coordinator" opens Applications in the Console
            // Then a warning says 2 applications sent from the Apply page in the last 7 days could not be saved, the last an hour ago, on "Volunteer With Us"
            // And it says the people who sent them saw the usual thank-you, and to ask a Portwood admin to look at Portwood Error Logs
            // And it shows no log message, stack, or Id
        }
    );

    test.fixme('No banner shows when nothing was lost @card:INT-018', { tag: '@api' }, async () => {
        // Tags: @card:INT-018 @api @ui @op:Intake.getLostApplications
        // Given a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And no Portwood Error Log entry with Source "PW_IntakeApplicationsService.submitApplication" in the last 7 days
        // When "Casey Coordinator" opens Applications in the Console
        // Then getLostApplications answers count 0 and no warning shows
    });
});
