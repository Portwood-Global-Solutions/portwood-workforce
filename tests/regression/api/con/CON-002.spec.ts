// Regression script for CON-002 (API, through the Apex REST resources): Pick up a wizard where you stopped.
// Skeleton written by tools/generators/regression from the @card:CON-002 scenarios in
// score/acceptance/con.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CON-002 Pick up a wizard where you stopped', () => {
    test.fixme(
        'A draft saved through the Console resource comes back on the list @card:CON-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:CON-002 @api @op:Setup.saveWizardDraft @op:Setup.listWizardDrafts
            // Given a coordinator with the PW_Coordinator permission set group
            // When the coordinator posts a draft with title "Food Sort program", step "roles", and answers to "/services/apexrest/portwood/v1/console/setup/saveWizardDraft"
            // Then a POST to "/services/apexrest/portwood/v1/console/setup/listWizardDrafts" returns the draft with the same title, step, and answers
            // And the draft's owner is the coordinator
        }
    );
});
