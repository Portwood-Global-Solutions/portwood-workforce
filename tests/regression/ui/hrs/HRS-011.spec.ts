// Regression script for HRS-011 (UI, through the screens): See a volunteer at a glance.
// Skeleton written by tools/generators/regression from the @card:HRS-011 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-011 See a volunteer at a glance', () => {
    test.fixme('The summary shows hours this year and all time @card:HRS-011', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-011 @api @ui @op:Hours.getHoursTotals
        // Given a Contact "Ana Ruiz" with Hours This Year 12.00 and Lifetime Hours 40.00
        // And the volunteer summary component pwVolunteerSummary is on the Contact record page
        // When a coordinator opens Ana's Contact record
        // Then the summary shows 12 hours this year and 40 hours all time
    });

    test.fixme('A red badge says what is missing @card:HRS-011', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-011 @api @ui @op:Eligibility.getComplianceSummary
        // Given a Contact "Ben Cole" whose Waiver Signature has expired
        // And pwVolunteerSummary is on the Contact record page
        // When a coordinator opens Ben's Contact record
        // Then the compliance badge is red and says, in words, that the waiver is missing
        // And the badge has an icon and words, not color alone
    });

    test.fixme('Open in Console goes to the person schedule @card:HRS-011', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-011 @ui
        // Given pwVolunteerSummary is on Ana Ruiz's Contact record page
        // When a coordinator clicks Open in Console
        // Then the Console opens on Ana's schedule, at the Console route for her Contact Id
    });

    test.fixme('The volunteer summary works by keyboard alone @card:HRS-011', { tag: '@ui' }, async () => {
        // Tags: @card:HRS-011 @ui @a11y
        // Given pwVolunteerSummary is on Ana Ruiz's Contact record page
        // When a coordinator tabs through the component
        // Then every control is reachable with visible focus
        // And the Jest accessibility check (sa11y) finds no violations
    });
});
