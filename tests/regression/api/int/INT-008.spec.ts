// Regression script for INT-008 (API, through the Apex REST resources): Intake service: paper matching across private records, Do Not Place, and one-application moves.
// Skeleton written by tools/generators/regression from the @card:INT-008 scenarios in
// score/acceptance/int.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INT-008 Intake service: paper matching across private records, Do Not Place, and one-application moves', () => {
    test.fixme(
        'A paper application finds a person the staff member cannot open, without showing them @card:INT-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-008 @api @op:Intake.submitPaperApplication @security
            // Given a chapter coordinator for the "North" chapter
            // And a Contact "Jo Park" with email "jo@example.org" that only "South" chapter staff can open
            // When the chapter coordinator enters a paper application for "Jo Park" with email "jo@example.org"
            // Then the application is linked to the existing Contact, no second Contact is made, and Matched an Existing Person is checked
            // And the answer has contactHidden true and a blank contactName
            // And no possible duplicate in the answer is a Contact the chapter coordinator cannot open
        }
    );

    test.fixme(
        'Approving a Do Not Place person is refused for that application @card:INT-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-008 @api @op:Intake.decideApplications @negative
            // Given a coordinator
            // And submitted applications from "Kim Diaz", whose Volunteer Status is Do Not Place, and from "Lee Ono"
            // When the coordinator approves both
            // Then Kim's result is refused with "PW_Error_Int_Do_Not_Place", her application stays Submitted, she stays Do Not Place, and she gets no email
            // And Lee's application is Approved and Lee is Active
        }
    );

    test.fixme(
        'Moving applications to an existing person takes one application at a time @card:INT-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:INT-008 @api @op:Intake.decideApplications @negative
            // Given a coordinator
            // And two submitted applications and an existing Contact "Maria Rivera"
            // When the coordinator approves both with mergeIntoContactId set to Maria
            // Then the call is refused with "PW_Error_Validation"
            // And neither application changes
        }
    );
});
