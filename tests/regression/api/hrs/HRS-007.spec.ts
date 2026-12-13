// Regression script for HRS-007 (API, through the Apex REST resources): Log and see your hours.
// Skeleton written by tools/generators/regression from the @card:HRS-007 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-007 Log and see your hours', () => {
    test.fixme('A volunteer sees their hours this year @card:HRS-007', { tag: '@api' }, async () => {
        // Tags: @card:HRS-007 @api @ui @op:Hours.getMyHoursTotals @op:Hours.listMyHours @guest
        // Given "Ana Ruiz" has Hours This Year 12.00 and Lifetime Hours 40.00
        // And Ana has 4 hours lines this year
        // And Ana is signed in to the portal
        // When Ana clicks My hours
        // Then the page shows 12 hours this year and 40 hours all time
        // And the page lists her 4 hours lines with their status
    });

    test.fixme('A volunteer submits two off-site hours @card:HRS-007', { tag: '@api' }, async () => {
        // Tags: @card:HRS-007 @api @ui @op:Hours.submitTimeEntry @guest
        // Given a Program "Youth Mentoring"
        // And Ana is signed in to the portal on My hours
        // When Ana clicks Add hours, fills in yesterday, 2 hours, Youth Mentoring, and "Phone mentoring call", and clicks Send
        // Then a Time Entry exists for Ana with Hours 2.00 and Status "Pending"
        // And the new line shows at the top of her list
    });

    test.fixme('Pending hours show as waiting @card:HRS-007', { tag: '@api' }, async () => {
        // Tags: @card:HRS-007 @api @ui @op:Hours.listMyHours @guest
        // Given Ana has a Pending Time Entry for 2.00 hours
        // And Ana is signed in to the portal
        // When Ana clicks My hours
        // Then that line says it is waiting for approval, in words and an icon, not color alone
        // And it is not counted in her totals
    });
});
