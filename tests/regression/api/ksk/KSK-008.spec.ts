// Regression script for KSK-008 (API, through the Apex REST resources): Kiosk service: offline check-out hours follow the online rules.
// Skeleton written by tools/generators/regression from the @card:KSK-008 scenarios in
// score/acceptance/ksk.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('KSK-008 Kiosk service: offline check-out hours follow the online rules', () => {
    test.fixme(
        'An offline check-out sets hours and Hours Status like an online one @card:KSK-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-008 @api @op:Kiosk.syncOfflineActions @kiosk
            // Given the program "Food Rescue" has Who Approves Hours "Coordinator"
            // And Ana checked in offline at 9:00 and out offline at 12:30 on the kiosk at "Main Warehouse" today
            // When the kiosk replays its offline actions
            // Then Ana's Assignment has Hours 3.50 and Hours Status "Pending"
            // And with Who Approves Hours "Automatic", the same replay gives Hours Status "Approved"
        }
    );

    test.fixme(
        'An offline check-out past the daily limit is kept, capped, and left for approval @card:KSK-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:KSK-008 @api @op:Kiosk.syncOfflineActions @kiosk @negative
            // Given Portwood Settings has Most Hours in a Day 12, the default
            // And the program "Food Rescue" has Who Approves Hours "Automatic"
            // And Ben already has 10 hours today, and checked out offline after a 4-hour shift
            // And Ana checked out offline after a 3-hour shift
            // When the kiosk replays both offline check-outs
            // Then both rows are done
            // And Ben's Assignment has Hours 2.00 and Hours Status "Pending", for a coordinator to approve
            // And Ana's Assignment has Hours 3.00 and Hours Status "Approved"
        }
    );

    test.fixme('Replay 200 offline check-outs in one call @card:KSK-008', { tag: '@api' }, async () => {
        // Tags: @card:KSK-008 @api @op:Kiosk.syncOfflineActions @kiosk @bulk
        // Given 200 people checked in and out offline on the kiosk at "Main Warehouse" today
        // When the kiosk replays all 400 offline actions in two calls of 200
        // Then all 200 Assignments have Hours and Hours Status set
        // And each call stays within 5 SOQL queries, 2 DML statements, and 3000 ms of CPU
    });
});
