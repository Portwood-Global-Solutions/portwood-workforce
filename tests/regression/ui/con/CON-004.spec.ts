// Regression script for CON-004 (UI, through the screens): Wizard engine: labeled publish errors and custom step content.
// Skeleton written by tools/generators/regression from the @card:CON-004 scenarios in
// score/acceptance/con.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CON-004 Wizard engine: labeled publish errors and custom step content', () => {
    test.fixme(
        'A refused Publish reopens the step that fixes it, with its message @card:CON-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:CON-004 @ui
            // Given a coordinator has the Console open on New Program with the name "Food Rescue" and no role
            // And the wizard maps "PW_Error_Shf_No_Roles" to its Roles step
            // When the coordinator presses Publish on the review step and the service refuses with "PW_Error_Shf_No_Roles"
            // Then the wizard opens the Roles step with the message for "PW_Error_Shf_No_Roles" on it, in plain words
            // And focus moves to the message
            // And the name "Food Rescue" is still filled in
        }
    );

    test.fixme(
        'A refused Publish with no mapping shows the general message on the review step @card:CON-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:CON-004 @ui @negative
            // Given a wizard that maps no label keys
            // When Publish is refused with "PW_Error_Stale_Record"
            // Then the review step shows the message for "PW_Error_Stale_Record" in plain words, not the raw error
            // And every answer is kept
        }
    );

    test.fixme(
        'A wizard whose draft cannot be saved says so in its own words @card:CON-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:CON-004 @ui
            // Given a coordinator has the Console open on New Schedule with "Sorter" picked
            // And saving the wizard draft fails
            // When the coordinator presses the red Stop button
            // Then the step shows the schedule wizard's own draft message, found through draftErrorKey
            // And the answers stay on the step, so nothing typed is lost
        }
    );

    test.fixme(
        'A wizard with no draft message of its own falls back to the general one @card:CON-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:CON-004 @ui @negative
            // Given a wizard whose labels have no draft message
            // And saving the wizard draft fails
            // When the person presses Stop
            // Then the step shows the general message that the draft could not be saved, in plain words
        }
    );

    test.fixme('A step can show a preview instead of a question @card:CON-004', { tag: '@ui' }, async () => {
        // Tags: @card:CON-004 @ui
        // Given a wizard with a step whose content is a preview of the shifts it will make
        // When the person reaches that step
        // Then the step shows the preview, with Back as a plain link, the blue button, and the red Stop button
        // And the blue button goes on to the next step without asking anything
    });
});
