// Regression script for PRV-015 (API, through the Apex REST resources): Background checks: only Portwood code sets status, consent, and dates.
// Skeleton written by tools/generators/regression from the @card:PRV-015 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-015 Background checks: only Portwood code sets status, consent, and dates', () => {
    test.fixme(
        "Only Portwood code changes a check's status, person, consent, or dates @card:PRV-015",
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-015 @api @op:ProviderSlots.reviewBackgroundCheck @negative @security
            // Given a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And "Ben Ortiz" has a Background Check "BC-2" with Status "Requested"
            // When "Sam Safety" saves Status "Clear" on "BC-2" straight to the record
            // Then the save is refused with "PW_Error_Prv_Portwood_Only"
            // When "Sam Safety" saves "BC-2" straight to the record with Person "Ava Reed"
            // Then the save is refused with "PW_Error_Prv_Portwood_Only"
            // When "Sam Safety" creates a Background Check for "Ava Reed" straight to the record with Status "Clear"
            // Then the save is refused with "PW_Error_Prv_Portwood_Only"
            // And "Sam Safety" cannot edit Authorized On, Authorization Form, Check Package, Requested On, Completed On, or Expires On on any check
            // And "BC-2" still has Status "Requested", and "Ava Reed" has no Background Check
        }
    );

    test.fixme(
        'Consent counts only for its own check and package, for 30 days @card:PRV-015',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-015 @api @op:ProviderSlots.requestBackgroundChecks @security
            // Given the Background Checks slot uses the "Demo" adapter
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And "Ben Ortiz" signed the Authorization Form for a "Standard County" check 31 days ago
            // And "Cy Lane" signed the Authorization Form for a "Standard County" check 2 days ago
            // When "Sam Safety" calls ProviderSlots.requestBackgroundChecks for "Ben Ortiz" and "Cy Lane" with package "Driving Record"
            // Then both get a Background Check with Status "Consent Needed" and a Message with a link to the consent form
            // And no Outgoing Provider Request is saved
            // When "Cy Lane" signs the Authorization Form for that "Driving Record" check, and "Sam Safety" requests it again
            // Then one Outgoing Provider Request with Action "Order" is saved, for "Cy Lane"'s "Driving Record" check
        }
    );

    test.fixme(
        'A second pre-adverse notice is refused and starts no new wait @card:PRV-015',
        { tag: '@api' },
        async () => {
            // Tags: @card:PRV-015 @api @op:ProviderSlots.reviewBackgroundCheck @negative
            // Given a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
            // And "Ben Ortiz" has a Background Check "BC-3" with Status "Needs Review"
            // And "Sam Safety" sent a Pre-Adverse Notice for "BC-3" 3 days ago
            // When "Sam Safety" calls ProviderSlots.reviewBackgroundCheck for "BC-3" with outcome "Pre-Adverse Notice" and a note
            // Then the call is refused with "PW_Error_Prv_Bad_Status_Change"
            // And "BC-3" keeps its Pre-Adverse Notice Sent On from 3 days ago, and no new email is sent
        }
    );
});
