// Regression script for SCR-008 (API, through the Apex REST resources): Screening service: enroll the people Intake approved, as the system.
// Skeleton written by tools/generators/regression from the @card:SCR-008 scenarios in
// score/acceptance/scr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SCR-008 Screening service: enroll the people Intake approved, as the system', () => {
    test.fixme(
        'Intake can enroll an approved person even as the Automated Process user @card:SCR-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:SCR-008 @api @op:Screening.enrollApprovedVolunteers @system
            // Given a Program "Food Bank" with an active Screening Plan "Food Bank basics" of 3 steps
            // And "Ana Ruiz" has an Approved Application for "Food Bank"
            // When the system calls Screening.enrollApprovedVolunteers for "Food Bank basics" and "Ana Ruiz", running as a user with no Portwood permission set
            // Then Ana has 3 Screening Progress rows with Status "Not Started", each linked to her Application
            // And a staff user with the "Portwood Coordinator" permission set group sees them on her record
        }
    );
});
