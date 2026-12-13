// Regression script for SHF-009 (API, through the Apex REST resources): Shift generation service: locations.
// Skeleton written by tools/generators/regression from the @card:SHF-009 scenarios in
// score/acceptance/shf.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('SHF-009 Shift generation service: locations', () => {
    test.fixme(
        'Locations to pick from, active ones first and then by name @card:SHF-009',
        { tag: '@api' },
        async () => {
            // Tags: @card:SHF-009 @api @op:ShiftGeneration.listLocations
            // Given a coordinator
            // And active locations "Main Warehouse" and "Eastside Pantry" and an inactive location "Old Warehouse"
            //   """
            //   PW_Location__c (Name, PW_Active__c)
            //   """
            // When the coordinator lists the locations
            // Then the answer is 3 LocationSummaries in this order: "Eastside Pantry", "Main Warehouse", "Old Warehouse"
            // And "Old Warehouse" has active false and the others have active true
            // And each LocationSummary has only locationId, name, and active
        }
    );

    test.fixme('Locations filtered to one chapter @card:SHF-009', { tag: '@api' }, async () => {
        // Tags: @card:SHF-009 @api @op:ShiftGeneration.listLocations
        // Given a coordinator
        // And a location "North Pantry" in chapter "North" and a location "South Pantry" in chapter "South"
        //   """
        //   PW_Location__c.PW_Chapter__c -> PW_Chapter__c by Name
        //   """
        // When the coordinator lists the locations for chapter "North"
        // Then the answer is 1 LocationSummary, "North Pantry"
    });

    test.fixme('Listing 200 locations stays within budget @card:SHF-009', { tag: '@api' }, async () => {
        // Tags: @card:SHF-009 @api @op:ShiftGeneration.listLocations @bulk
        // Given a coordinator
        // And 200 active locations
        // When the coordinator lists the locations
        // Then the answer has 200 LocationSummaries sorted by name
        // And the call stays within 1 SOQL query, 0 DML statements, 1000 ms of CPU, and 2000 rows
    });
});
