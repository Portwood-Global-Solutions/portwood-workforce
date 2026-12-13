// Regression script for REC-004 (UI, through the screens): See your badges and milestones.
// Skeleton written by tools/generators/regression from the @card:REC-004 scenarios in
// score/acceptance/rec.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('REC-004 See your badges and milestones', () => {
    test.fixme('A volunteer sees their 50-hour badge @card:REC-004', { tag: '@ui' }, async () => {
        // Tags: @card:REC-004 @api @ui @op:Recognition.getMyRecognition @guest
        // Given milestones "50 Hours" at 50 hours with Badge "Half Century", and "100 Hours" at 100 hours
        // And a volunteer "Ana Ruiz" with Lifetime Hours 58 who reached "50 Hours" on the first of this month and earned "Half Century" the same day
        // And Ana is signed in to the portal
        // When Ana clicks My badges
        //   """
        //   {{site}}/#/recognition
        //   """
        // Then she sees the "Half Century" badge with the date she earned it
        // And she sees the "50 Hours" milestone as reached
        // And she sees that "100 Hours" is next, 42 hours away
    });

    test.fixme('A volunteer hides themselves from the leaderboard @card:REC-004', { tag: '@ui' }, async () => {
        // Tags: @card:REC-004 @api @ui @op:Recognition.getLeaderboard @op:Recognition.setLeaderboardChoice @guest
        // Given Portwood Settings has Leaderboard On true
        // And volunteers "Ana Ruiz" and "Ben Cole", both with Show on Leaderboard true
        // And Ana is signed in to the portal
        // And Ana has My badges open on the Leaderboard
        // When Ana turns off Show me
        // Then the switch shows Show me as off
        // And Ana's Show on Leaderboard is false
        // And the leaderboard no longer lists "Ana R."
        // And Ben, signed in to the portal, no longer sees "Ana R." on the leaderboard
    });

    test.fixme('The leaderboard is hidden when the org turns it off @card:REC-004', { tag: '@ui' }, async () => {
        // Tags: @card:REC-004 @api @ui @op:Recognition.getMyRecognition @op:Recognition.getLeaderboard @guest
        // Given Portwood Settings has Leaderboard On false
        // And a volunteer "Ana Ruiz" with the "Half Century" badge
        // And Ana is signed in to the portal
        // When Ana clicks My badges
        // Then she sees her badges and milestones
        // And she sees no Leaderboard and no Show me switch
        // And a direct call to getLeaderboard with her session is refused with "PW_Error_Feature_Off" with status 400
    });

    test.fixme('My badges sends a signed-out visitor to Sign in @card:REC-004', { tag: '@ui' }, async () => {
        // Tags: @card:REC-004 @ui @guest @security
        // Given nobody is signed in to the portal
        // When a visitor opens My badges
        // Then the portal shows Sign in
        // And no signed-in operation is called
    });

    test.fixme('An expired session on My badges goes back to Sign in @card:REC-004', { tag: '@ui' }, async () => {
        // Tags: @card:REC-004 @ui @op:Recognition.getMyRecognition @guest @negative @security
        // Given Ana is signed in to the portal
        // And Ana's session expires while My badges is open
        // When Ana reloads My badges
        // Then getMyRecognition answers status 401
        // And the portal clears the stored session and shows Sign in
        // And the session key never appears in the page address, in the browser history, or in a log line
    });

    test.fixme('A leaderboard of 200 people stays usable @card:REC-004', { tag: '@ui' }, async () => {
        // Tags: @card:REC-004 @ui @op:Recognition.getLeaderboard @guest @bulk
        // Given Portwood Settings has Leaderboard On true
        // And 200 volunteers shown on the leaderboard, Ana among them
        // And Ana is signed in to the portal
        // When Ana opens the Leaderboard
        // Then the list shows the entries a page at a time, ranked by hours
        // And Ana can reach every page and her own entry with the keyboard alone
    });

    test.fixme(
        'My badges works on a phone, zoomed in, and with the keyboard alone @card:REC-004',
        { tag: '@ui' },
        async () => {
            // Tags: @card:REC-004 @ui @guest @a11y
            // Given Ana is signed in to the portal
            // When Ana opens My badges at 320 pixels wide, and again with the browser zoomed to 200%
            // Then nothing is cut off and nothing scrolls sideways
            // And every control is reachable with Tab and shows a visible focus ring
            // And axe finds no WCAG 2.1 AA violations
        }
    );
});
