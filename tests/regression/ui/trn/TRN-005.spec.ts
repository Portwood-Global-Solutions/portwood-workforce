// Regression script for TRN-005 (UI, through the screens): Take a training course.
// Skeleton written by tools/generators/regression from the @card:TRN-005 scenarios in
// score/acceptance/trn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('TRN-005 Take a training course', () => {
    test.fixme('A volunteer passes a quiz and the course is complete @card:TRN-005', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-005 @api @ui @op:Training.listMyCourses @op:Training.getQuiz @op:Training.submitQuiz @guest
        // Given a course "Safe Lifting" with a video, 3 quiz questions, Passing Score 60, and Valid For (Months) 12
        // And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting"
        // And Ana is signed in to the portal
        // When Ana clicks Training, opens "Safe Lifting", takes the quiz with all 3 answers right, and taps Send
        //   """
        //   {{site}}/#/training
        //   """
        // Then Ana sees that she passed with 100%
        // And "Safe Lifting" shows as complete, with an expiry date 12 months from today
        // And Ana has a Valid Credential for "Safe Lifting"
        // And none of the quiz pages ever received the right answers before she sent hers
    });

    test.fixme('A failed quiz can be tried again @card:TRN-005', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-005 @api @ui @op:Training.getQuiz @op:Training.submitQuiz @guest
        // Given a course "Safe Lifting" with 3 quiz questions and Passing Score 60
        // And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting"
        // And Ana is signed in to the portal
        // And Ana took the quiz once and got 1 of 3 right
        // When Ana taps Try again, answers all 3 right, and taps Send
        // Then Ana sees that she passed
        // And her enrollment has Status "Passed" and Attempts 2
        // And Ana has a Valid Credential for "Safe Lifting"
    });

    test.fixme('A quiz with a missing answer says what to fix @card:TRN-005', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-005 @api @ui @op:Training.submitQuiz @guest @negative
        // Given a course "Safe Lifting" with 3 quiz questions
        // And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting"
        // And Ana is signed in to the portal with the quiz open
        // When Ana answers 2 of the 3 questions and taps Send
        // Then the step shows the message for "PW_Error_Trn_Answers_Missing"
        // And her enrollment still has Attempts 0
    });

    test.fixme('A closed quiz says it is not open @card:TRN-005', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-005 @api @ui @op:Training.getQuiz @guest @negative
        // Given a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Expired"
        // And Ana is signed in to the portal
        // When Ana clicks Training and opens the quiz for "Safe Lifting"
        // Then the step shows the message for "PW_Error_Trn_Quiz_Closed"
    });

    test.fixme('A volunteer uploads a first aid card @card:TRN-005', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-005 @api @ui @op:Training.uploadCredential @op:Training.listMyCredentials @guest
        // Given a volunteer "Ana Ruiz"
        // And Ana is signed in to the portal
        // When Ana clicks Upload on Training, picks the type "Certification", names it "First Aid Card", sets the dates, picks a 200 KB photo "first-aid.jpg", and taps Send
        // Then Ana sees "First Aid Card" in her credentials as waiting for a check
        // And Ana has a Pending Credential "First Aid Card" with a proof file
        // And the coordinator's Credentials to check list includes it
    });

    test.fixme('A file that is too big says to pick a smaller one @card:TRN-005', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-005 @api @ui @op:Training.uploadCredential @guest @negative
        // Given Ana is signed in to the portal with the Upload box open
        // When Ana picks a 2.5 MB file and taps Send
        // Then the step shows the message for "PW_Error_Trn_File_Too_Big"
        // And no Credential is saved
    });

    test.fixme('An upload with no name says what to fix @card:TRN-005', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-005 @api @ui @op:Training.uploadCredential @guest @negative
        // Given Ana is signed in to the portal with the Upload box open
        // When Ana picks a 200 KB file, leaves the name empty, and taps Send
        // Then the step shows the message for "PW_Error_Validation"
        // And no Credential is saved
    });

    test.fixme('Training sends a signed-out visitor to Sign in @card:TRN-005', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-005 @ui @guest @security
        // Given nobody is signed in to the portal
        // When a visitor opens Training
        // Then the portal shows Sign in
        // And no signed-in operation is called
    });

    test.fixme('An expired session on Training goes back to Sign in @card:TRN-005', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-005 @ui @op:Training.listMyCourses @guest @negative @security
        // Given Ana is signed in to the portal
        // And Ana's session expires while Training is open
        // When Ana reloads Training
        // Then listMyCourses answers status 401
        // And the portal clears the stored session and shows Sign in, with the message for "PW_Error_Not_Authorized"
        // And the session key never appears in the page address, in the browser history, or in a log line
    });

    test.fixme('A list of 200 courses in My training stays usable @card:TRN-005', { tag: '@ui' }, async () => {
        // Tags: @card:TRN-005 @ui @op:Training.listMyCourses @guest @bulk
        // Given a volunteer "Ana Ruiz" enrolled in 200 courses
        // And Ana is signed in to the portal
        // When Ana clicks Training
        // Then the list shows her courses a page at a time, courses to take first
        // And Ana can reach every page and every course with the keyboard alone
    });

    test.fixme(
        'Training works on a phone, zoomed in, and with the keyboard alone @card:TRN-005',
        { tag: '@ui' },
        async () => {
            // Tags: @card:TRN-005 @ui @guest @a11y
            // Given Ana is signed in to the portal
            // When Ana opens Training, a quiz, and the Upload box at 320 pixels wide, and again with the browser zoomed to 200%
            // Then nothing is cut off and nothing scrolls sideways
            // And every control is reachable with Tab and shows a visible focus ring
            // And axe finds no WCAG 2.1 AA violations
        }
    );
});
