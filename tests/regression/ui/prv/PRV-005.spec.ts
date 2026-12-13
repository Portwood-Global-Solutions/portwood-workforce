// Regression script for PRV-005 (UI, through the screens): Connect a background check or payment provider.
// Skeleton written by tools/generators/regression from the @card:PRV-005 scenarios in
// score/acceptance/prv.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PRV-005 Connect a background check or payment provider', () => {
    test.fixme('An admin picks an adapter and the test request is answered @card:PRV-005', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-005 @api @ui @op:ProviderSlots.getSlotStatuses
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Adrian Admin" is signed in to the Console
        // When "Adrian Admin" opens the Console at "#/provider-slots", opens the Background Checks slot, picks the "Demo" adapter, clicks the blue button on the review step, and clicks Send a test request
        // Then the slot shows as ready, in words and with an icon, with the time of the last test
        // And a "Provider Request" event (PW_Provider_Request__e) with Slot "Background Check" and Action "Test" was published
        // And ProviderSlots.getSlotStatuses shows the Background Checks slot on the Demo adapter
    });

    test.fixme('A slot with no adapter stays off @card:PRV-005', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-005 @api @ui @op:ProviderSlots.getSlotStatuses
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And the Payments slot has no active adapter
        // When "Adrian Admin" opens the Console at "#/provider-slots"
        // Then the Payments slot shows as off, in words and with an icon, with a link to the Plug in a provider steps
        // And ProviderSlots.getSlotStatuses returns the Payments slot with ready false and a reasonKey
    });

    test.fixme('No slot makes an outside call from Portwood @card:PRV-005', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-005 @api @ui @op:ProviderSlots.configureSlot @op:ProviderSlots.getSlotStatuses @op:ProviderSlots.sendTestRequest
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And every slot uses the "Demo" adapter
        // When "Adrian Admin" opens the Console at "#/provider-slots" and sends a test request through each of the four slots
        // Then each slot shows the test as answered
        // And no Apex callout, Named Credential, or Remote Site Setting was used
        // And the browser made no request to any host other than the org
    });

    test.fixme('The provider slots screen shows refusals in plain words @card:PRV-005', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-005 @ui @op:ProviderSlots.configureSlot @op:ProviderSlots.sendTestRequest @negative
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And "Adrian Admin" is signed in to the Console
        // And these cases, each tried on its own:
        //   | operation       | labelKey                    | action                              | message                                                              |
        //   | configureSlot   | PW_Error_Validation         | finishes the Plug in a provider wizard | Something needs a fix. Check the answers marked in red.           |
        //   | configureSlot   | PW_Error_Prv_Bad_Adapter    | finishes the Plug in a provider wizard | Portwood can't find that Flow or Apex class. Check the name.      |
        //   | sendTestRequest | PW_Error_Prv_Slot_Not_Ready | sends a test request                | This provider isn't set up yet. Finish the Plug in a provider steps. |
        // And ProviderSlots.the case's operation is set to fail with the case's labelKey
        // When "Adrian Admin" the case's action on "#/provider-slots"
        // Then the step shows the case's message
    });

    test.fixme('The provider slots list stays usable with 200 rows @card:PRV-005', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-005 @ui @op:ProviderSlots.configureSlot @op:ProviderSlots.getSlotStatuses @op:ProviderSlots.sendTestRequest @bulk @a11y
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // And getSlotStatuses returns 200 SlotStatuses
        // When "Adrian Admin" opens the Console at "#/provider-slots"
        // Then the list is paged, sorted, and every row is reachable by keyboard
    });

    test.fixme('The provider slots screen works by keyboard only @card:PRV-005', { tag: '@ui' }, async () => {
        // Tags: @card:PRV-005 @ui @op:ProviderSlots.configureSlot @op:ProviderSlots.getSlotStatuses @op:ProviderSlots.sendTestRequest @a11y
        // Given the default Portwood Settings
        // And the Provider Adapter records that ship with Portwood, with the Manual adapter active in every slot
        // And a staff user "Adrian Admin" with the "Portwood Admin" permission set group
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a volunteer "Ava Reed" with Volunteer Status "Active"
        // And no request in this feature makes an HTTP callout
        // When "Adrian Admin" opens the Console at "#/provider-slots" and uses only the keyboard
        // Then every control is reachable with visible focus
        // And axe finds no WCAG 2.1 AA violations
    });
});
