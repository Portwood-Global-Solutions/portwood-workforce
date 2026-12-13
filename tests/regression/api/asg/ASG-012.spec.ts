// Regression script for ASG-012 (API, through the Apex REST resources): Assignment service: keep the staff rating note.
// Skeleton written by tools/generators/regression from the @card:ASG-012 scenarios in
// score/acceptance/asg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ASG-012 Assignment service: keep the staff rating note', () => {
    test.fixme('A staff rating keeps its note @card:ASG-012', { tag: '@api' }, async () => {
        // Tags: @card:ASG-012 @api @op:Assignment.rateAssignments
        // Given a Completed Assignment for "Ana Ruiz" on a shift that ended yesterday
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator rates Ana 5 with note "Great with new people"
        // Then Ana's Assignment has Staff Rating 5 and Rating Note "Great with new people"
        //   """
        //   Rating Note = PW_Assignment__c.PW_Rating_Note__c
        //   """
        // And a portal user cannot read the Rating Note
    });

    test.fixme(
        'A rating note longer than 1,000 characters is refused for that line only @card:ASG-012',
        { tag: '@api' },
        async () => {
            // Tags: @card:ASG-012 @api @op:Assignment.rateAssignments @negative
            // Given Completed Assignments for "Ana Ruiz" and "Ben Cole" on a shift that ended yesterday
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator rates Ana 4 with a note of 1,001 characters and Ben 4 with note "Steady"
            // Then Ana's RecordResult has success false and errorKey "PW_Error_Validation"
            // And Ben's Assignment has Staff Rating 4 and Rating Note "Steady"
        }
    );
});
