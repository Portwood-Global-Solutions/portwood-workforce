// Regression script for PLC-007 (API, through the Apex REST resources): Rebuild Placement supervisor shares with a sharing recalculation class (A54).
// Skeleton written by tools/generators/regression from the @card:PLC-007 scenarios in
// score/acceptance/plc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('PLC-007 Rebuild Placement supervisor shares with a sharing recalculation class (A54)', () => {
    test.fixme(
        'Rebuilding shares gives an older Placement its Supervisor share @card:PLC-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-007 @api @security
            // Given Placement "P3" has "Leo Lead" as Staff Supervisor and no Supervisor share, as a Placement saved before PW_PlacementTrigger existed
            // And Placement "P4" has a Supervisor share to "Lee Lead", who no longer supervises it
            // When an admin runs PW_PlacementSharingRecalcJob, as Recalculate in Placement's Apex Sharing Recalculations does
            // Then P3 has one Supervisor share, to Leo, and Leo can open P3
            // And P4's share to Lee is gone, and its All Staff and Chapter Member shares are unchanged
        }
    );

    test.fixme(
        'Rebuilding shares gives none to the owner, a blank supervisor, or an inactive user @card:PLC-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-007 @api @negative @security
            // Given Placements whose Staff Supervisor is their owner, is blank, or is an inactive user
            // When an admin runs PW_PlacementSharingRecalcJob
            // Then none of them has a Supervisor share
            // And a share that fails to save is logged to PW_ErrorLog, and the run goes on
        }
    );

    test.fixme(
        'Rebuilding shares for 400 Placements runs in batches of 200 @card:PLC-007',
        { tag: '@api' },
        async () => {
            // Tags: @card:PLC-007 @api
            // Given 400 Placements with a Staff Supervisor and no Supervisor share
            // When an admin runs PW_PlacementSharingRecalcJob
            // Then each Placement has one Supervisor share, to its supervisor
            // And each batch of 200 used two queries and at most two DML statements for the shares
        }
    );
});
