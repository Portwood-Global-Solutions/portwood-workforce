// Regression script for PLT-001 (API, through the Apex REST resources): Kiosk mode identity bound to a kiosk device (PLT-KIOSK).
// Skeleton written by tools/generators/regression from the @card:PLT-001 scenarios in
// score/acceptance/plt.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLT-001 Kiosk mode identity bound to a kiosk device (PLT-KIOSK)', () => {
    test.fixme(
        'A kiosk session resolves to its Kiosk Device and only the kiosk scope @card:PLT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-001 @api @guest @security
            // Given an active Kiosk Device "Front Desk" at Location "Main Warehouse", paired and unlocked
            // And a kiosk session issued for "Front Desk"
            // When a portal entry point calls PW_IdentityResolver.resolve with that session
            // Then the identity has mode "Kiosk", the kiosk scope only, and the Kiosk Device "Front Desk"
            //   """
            //   PW_Kiosk_Device__c by Name
            //   """
            // And the identity names no Contact, so no signed-in volunteer operation accepts it
        }
    );

    test.fixme(
        'A kiosk session fails closed when its device is retired or locked again @card:PLT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-001 @api @guest @security @negative
            // Given a kiosk session issued for the Kiosk Device "Front Desk"
            // When "Front Desk" is retired, or locked again since the session was issued
            // Then PW_IdentityResolver.resolve answers 401 with labelKey "PW_Error_Not_Authorized" before any query of volunteer records
            // And a kiosk session for one device never resolves to another device
        }
    );

    test.fixme(
        'Resolving kiosk sessions for 200 devices stays within budget @card:PLT-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLT-001 @api @guest @bulk
            // Given 200 active Kiosk Devices, each with a kiosk session
            // When each session is resolved in one transaction
            // Then the resolver uses one SOQL query for the devices and stays within its CPU budget
        }
    );
});
