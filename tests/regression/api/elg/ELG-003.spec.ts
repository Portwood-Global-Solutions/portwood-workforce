// Regression script for ELG-003 (API, through the Apex REST resources): Check if someone is cleared to serve.
// Skeleton written by tools/generators/regression from the @card:ELG-003 scenarios in
// score/acceptance/elg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('ELG-003 Check if someone is cleared to serve', () => {
    test.fixme('A cleared person shows green @card:ELG-003', { tag: '@api' }, async () => {
        // Tags: @card:ELG-003 @api @ui @op:Eligibility.getComplianceSummary
        // Given a volunteer "Ana Ruiz" who meets every active Requirement
        // When a coordinator opens Ana's Contact record page
        // Then the compliance card shows a Green badge with the word "Cleared" and an icon, not color alone
        // And it lists each requirement as met
    });

    test.fixme('A person missing training shows what is missing @card:ELG-003', { tag: '@api' }, async () => {
        // Tags: @card:ELG-003 @api @ui @op:Eligibility.getComplianceSummary
        // Given an active blocking Requirement of Type "Training" for the Course "Forklift Safety"
        // And a volunteer "Ben Cole" with no "Forklift Safety" Credential and everything else met
        // When a coordinator opens Ben's Contact record page
        // Then the compliance card shows a Red badge in words and with an icon
        // And it lists "Forklift Safety" as missing, with what to do next
    });

    test.fixme('A role check says yes or why not @card:ELG-003', { tag: '@api' }, async () => {
        // Tags: @card:ELG-003 @api @ui @op:Eligibility.checkRoleClearance
        // Given a Role "Youth Mentor" that needs a Background Check, and a Role "Greeter" with no Role Requirements
        // And a volunteer "Ben Cole" with no Background Check
        // And a coordinator has Ben's Contact record page open
        // When the coordinator picks "Greeter" in Check a role, then picks "Youth Mentor"
        // Then the card says yes for "Greeter"
        // And for "Youth Mentor" it says no, with the reason for "BackgroundCheckNotClear" in plain words
    });
});
