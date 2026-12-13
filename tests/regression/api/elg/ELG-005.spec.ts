// Regression script for ELG-005 (API, through the Apex REST resources): Eligibility: read screening clearance in system mode on portal paths.
// Skeleton written by tools/generators/regression from the @card:ELG-005 scenarios in
// score/acceptance/elg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ELG-005 Eligibility: read screening clearance in system mode on portal paths', () => {
    test.fixme(
        'A cleared volunteer can take a screened shift from the portal @card:ELG-005',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-005 @api @op:Eligibility.checkMyEligibility @guest
            // Given the role "Mentor" needs the plan "Mentor Screening", and "Ana Ruiz" passed every required step
            // And a Saturday "Mentor" shift
            // When Ana, signed in to the portal, asks whether she can take it
            // Then the answer says she is eligible, read through Screening.getClearanceAsSystem
            // And "Ben Cole", with a Not Started required step, is told to finish screening
        }
    );

    test.fixme(
        'Check 200 people for a screened role from the portal path in one call @card:ELG-005',
        { tag: '@api' },
        async () => {
            // Tags: @card:ELG-005 @api @op:Eligibility.checkMyEligibility @bulk
            // Given 200 volunteers on "Mentor Screening", half of them cleared
            // When the group check runs for them and a Saturday "Mentor" shift
            // Then the 100 cleared volunteers are eligible and the rest are not, within the budget
        }
    );
});
