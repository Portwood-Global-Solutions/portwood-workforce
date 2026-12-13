// Regression script for REC-003 (UI, through the screens): Thank volunteers with badges and milestones.
// Skeleton written by tools/generators/regression from the @card:REC-003 scenarios in
// score/acceptance/rec.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('REC-003 Thank volunteers with badges and milestones', () => {
    test.fixme('A coordinator adds a 100-hour milestone @card:REC-003', { tag: '@ui' }, async () => {
        // Tags: @card:REC-003 @api @ui @op:Recognition.listMilestones @op:Recognition.saveMilestone
        // Given a coordinator has the Console open on Recognition
        //   """
        //   {{org}}/lightning/n/PW_Console#/recognition
        //   """
        // And the org has a "50 Hours" milestone and a badge "Century"
        // When the coordinator clicks Milestones, adds "100 Hours" reached at 100 hours with the badge "Century" and Email certificate on, and saves
        // Then the milestones list shows "50 Hours" and "100 Hours"
        // And a Milestone "100 Hours" exists with Type "Hours", Reached At 100, Badge "Century", and Email Certificate true
    });

    test.fixme('A milestone with no number says what to fix @card:REC-003', { tag: '@ui' }, async () => {
        // Tags: @card:REC-003 @api @ui @op:Recognition.saveMilestone @negative
        // Given a coordinator has the Console open on Recognition
        // When the coordinator adds a milestone named "Big Helper" with no hours and no shifts, and saves
        // Then the step shows the message for "PW_Error_Rec_No_Threshold"
        // And no Milestone is saved
    });

    test.fixme('A coordinator gives a badge to three people @card:REC-003', { tag: '@ui' }, async () => {
        // Tags: @card:REC-003 @api @ui @op:Recognition.awardBadge @op:Recognition.listRecentAwards
        // Given a coordinator has the Console open on Recognition
        // And a badge "Food Rescue Hero"
        // And volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz"
        // When the coordinator clicks Give badge, picks "Food Rescue Hero", picks Ana, Ben, and Cara, and confirms
        // Then the screen says the badge went to 3 people
        // And the recent awards list shows "Food Rescue Hero" for Ana, Ben, and Cara, dated today
        // And Ana, Ben, and Cara each have a Volunteer Badge "Food Rescue Hero" Given By the coordinator
    });

    test.fixme('Certificates are made for this year @card:REC-003', { tag: '@ui' }, async () => {
        // Tags: @card:REC-003 @api @ui @op:Recognition.listReachedMilestones @op:Recognition.issueCertificates
        // Given a coordinator has the Console open on Recognition
        // And a document provider is set up
        // And volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz" who each reached "100 Hours" this year with no certificate
        // And a volunteer "Dev Shah" who reached "100 Hours" last year
        // When the coordinator clicks Certificates, picks this year, and confirms
        // Then the screen says 3 certificates were made, with a download link for each
        // And Ana, Ben, and Cara each have a Certificate File ID on their Volunteer Milestone
        // And a "Milestone certificate" email (PW_Milestone_Award_Pdf) is queued for Ana, Ben, and Cara
        // And Dev's Volunteer Milestone has no Certificate File ID
    });

    test.fixme('Certificates without a document provider say what to fix @card:REC-003', { tag: '@ui' }, async () => {
        // Tags: @card:REC-003 @api @ui @op:Recognition.issueCertificates @negative
        // Given a coordinator has the Console open on Recognition
        // And no document provider is set up
        // And a volunteer "Ana Ruiz" who reached "100 Hours" this year
        // When the coordinator clicks Certificates, picks this year, and confirms
        // Then the step shows the message for "PW_Error_Rec_No_Document_Provider"
        // And no file is saved
    });

    test.fixme('A list of 200 milestones stays usable @card:REC-003', { tag: '@ui' }, async () => {
        // Tags: @card:REC-003 @ui @op:Recognition.listMilestones @bulk
        // Given a coordinator has the Console open on Recognition
        // And the org has 200 milestones
        // When the coordinator clicks Milestones
        // Then the list shows the milestones a page at a time, sorted by Reached At
        // And the coordinator can reach every page and every row with the keyboard alone
    });

    test.fixme('The Recognition screen works with the keyboard alone @card:REC-003', { tag: '@ui' }, async () => {
        // Tags: @card:REC-003 @ui @a11y
        // Given a coordinator has the Console open on Recognition
        // When the coordinator adds a milestone and gives a badge using only the keyboard
        // Then every control is reachable with Tab and shows a visible focus ring
        // And axe finds no WCAG 2.1 AA violations on the screen, the Give badge box, or the Certificates box
    });
});
