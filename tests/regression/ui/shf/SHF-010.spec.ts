// Regression script for SHF-010 (UI, through the screens): Start a new program: pick where it happens.
// Skeleton written by tools/generators/regression from the @card:SHF-010 scenarios in
// score/acceptance/shf.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SHF-010 Start a new program: pick where it happens', () => {
    test.fixme('A coordinator picks where a new program happens @card:SHF-010', { tag: '@ui' }, async () => {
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

    test.fixme('A program can be made before any location exists @card:SHF-010', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-010 @ui @op:ShiftGeneration.listLocations @negative
        // Given a coordinator has the Console open on New Program
        // And the org has no active location
        // When the coordinator reaches the Where step
        // Then the step says in plain words that there are no places yet and that one can be added later
        // And the blue button still goes on to the next step
    });

    test.fixme('A list of 200 locations stays usable on the Where step @card:SHF-010', { tag: '@ui' }, async () => {
        // Tags: @card:SHF-010 @ui @op:ShiftGeneration.listLocations @bulk
        // Given a coordinator has the Console open on New Program
        // And the org has 200 active locations
        // When the coordinator reaches the Where step
        // Then the locations are sorted by name and can be searched by typing
        // And the coordinator can reach every location with the keyboard alone
    });
});
