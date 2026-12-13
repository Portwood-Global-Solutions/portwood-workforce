// Regression script for SHF-010 (API, through the Apex REST resources): Start a new program: pick where it happens.
// Skeleton written by tools/generators/regression from the @card:SHF-010 scenarios in
// score/acceptance/shf.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SHF-010 Start a new program: pick where it happens', () => {
    test.fixme('A coordinator picks where a new program happens @card:SHF-010', { tag: '@api' }, async () => {
        // Tags: @card:SHF-010 @api @ui @op:ShiftGeneration.listLocations @op:ShiftGeneration.saveProgramDraft @op:ShiftGeneration.publishProgram
        // Given a coordinator has the Console open on New Program
        //   """
        //   {{org}}/lightning/n/PW_Console#/programs/new
        //   """
        // And active locations "Main Warehouse" and "Eastside Pantry" and an inactive location "Old Warehouse"
        // When the coordinator names the program "Food Rescue", picks "Main Warehouse" on the Where step, adds the role "Sorter", and presses only the blue button through to Publish
        // Then the Where step offered "Eastside Pantry" and "Main Warehouse" by name, and not "Old Warehouse"
        // And the review step read back "Main Warehouse" before Publish
        // And the Role "Sorter" has Location "Main Warehouse"
    });
});
