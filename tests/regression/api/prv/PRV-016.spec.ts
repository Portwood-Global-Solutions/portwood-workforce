// Regression script for PRV-016 (API, through the Apex REST resources): Expense claims: priced and checked by Portwood, and never rewritten by hand.
// Skeleton written by tools/generators/regression from the @card:PRV-016 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-016 Expense claims: priced and checked by Portwood, and never rewritten by hand', () => {
    test.fixme('A portal login cannot approve or re-price its own claim @card:PRV-016', { tag: '@api' }, async () => {
        // Tags: @card:PRV-016 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
        // Given Portwood Settings Stipends On is checked
        // And "Ava Reed" is a portal login (large org mode) with a Submitted Expense Claim "EXP-1" for 12.00
        // When "Ava Reed" updates "EXP-1" through the UI API with Status "Approved" and Amount 5000.00
        // Then the update is refused, and "EXP-1" keeps Status "Submitted" and Amount 12.00
        // When "Ava Reed" creates an Expense Claim through the UI API
        // Then the create is refused for lack of access
        // And a coordinator who saves Status "Approved" or a new Date on "EXP-1" straight to the record is refused with "PW_Error_Prv_Portwood_Only"
    });

    test.fixme(
        'Mileage is always priced by Portwood, and needs a rule in effect on its date @card:PRV-016',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-016 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
            // Given Portwood Settings Stipends On is checked
            // And a Stipend Rule "Driver mileage" with Paid By "Per Mile", Rate 0.50, and Effective From the first day of last month
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts to portwood/v1/provider-slots/submitMyExpenseClaim a Mileage claim for yesterday with miles 10 and amount 5000
            // Then the claim is saved with Amount 5.00
            // When "Ava Reed" posts a Mileage claim dated before the rule's Effective From
            // Then the answer is HTTP 400 with "PW_Error_Prv_No_Mileage_Rule", and nothing is saved
            // When "Ava Reed" posts a claim dated January 1 two years ago, or tomorrow, or with miles 501
            // Then each answer is HTTP 400 with "PW_Error_Validation", and nothing is saved
        }
    );

    test.fixme(
        'A receipt must really be an image or a PDF, and claims are rate limited @card:PRV-016',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-016 @api @op:ProviderSlots.submitMyExpenseClaim @guest @negative @security
            // Given Portwood Settings Stipends On is checked
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts a Supplies claim for 20.00 with a receipt "receipt.jpg" whose bytes are plain text
            // Then the answer is HTTP 400 with "PW_Error_Validation", and no claim or file is saved
            // When "Ava Reed" posts a Supplies claim for 20.00 with a real JPEG named "../../evil<script>.jpg"
            // Then the claim is saved, and its file's title is "Receipt" and the claim number
            // When "Ava Reed" posts 10 more claims today
            // Then the 11th answer is HTTP 429 with "PW_Error_Rate_Limited", and nothing is saved for it
        }
    );

    test.fixme('The yearly limit counts approved claims not yet paid @card:PRV-016', { tag: '@api' }, async () => {
        // Tags: @card:PRV-016 @api @op:ProviderSlots.decideExpenseClaims @negative
        // Given Portwood Settings Yearly Stipend Limit is 500.00
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" has two Submitted Expense Claims this year, "EXP-2" and "EXP-3", for 400.00 each
        // When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims to approve "EXP-2" with no note
        // Then "EXP-2" is Approved
        // When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims to approve "EXP-3" with no note
        // Then that row fails with "PW_Error_Prv_Needs_Note", because "EXP-2" counts toward this year though it is not paid yet
        // And an Approved claim dated last December counts toward last year's total, not this year's
    });

    test.fixme('Rejecting a claim never needs a note @card:PRV-016', { tag: '@api' }, async () => {
        // Tags: @card:PRV-016 @api @op:ProviderSlots.decideExpenseClaims
        // Given Portwood Settings Yearly Stipend Limit is 500.00
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And "Ava Reed" was paid 600.00 this year and has a Submitted Expense Claim "EXP-4" for 20.00
        // When "Casey Coordinator" calls ProviderSlots.decideExpenseClaims to reject "EXP-4" with no note
        // Then "EXP-4" has Status "Rejected", and the row succeeds
    });
    test.fixme(
        'A receipt sent through the real portal site is saved on its claim @card:PRV-016',
        { tag: '@api' },
        async () => {
            // Given Portwood Settings Stipends On is checked
            // And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
            // When "Ava Reed" posts a Supplies claim for 20.00 with a real JPEG receipt through the real portal site (the site's address and its API path)
            // Then the answer is HTTP 200 with the claim, not HTTP 500
            // And the claim's Receipt File ID is the ContentDocument linked to the claim, and its title is "Receipt" and the claim number
        }
    );
});
