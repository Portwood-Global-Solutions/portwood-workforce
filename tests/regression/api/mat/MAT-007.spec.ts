// Regression script for MAT-007 (API, through the Apex REST resources): Matching service: save how far a volunteer will travel.
// Skeleton written by tools/generators/regression from the @card:MAT-007 scenarios in
// score/acceptance/mat.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MAT-007 Matching service: save how far a volunteer will travel', () => {
    test.fixme('A volunteer saves how far they will travel @card:MAT-007', { tag: '@api' }, async () => {
        // Tags: @card:MAT-007 @api @op:Matching.saveMySkillsAndAvailability @guest
        // Given "Ava Reed" has a portal session
        // When Ava saves her skills and availability with maxDistanceKm 25
        //   """
        //   Contact (PW_Max_Distance_Km__c)
        //   """
        // Then Ava's Contact has Max Travel Distance (km) 25
        // And getMySkillsAndAvailability answers maxDistanceKm 25
        // And saving maxDistanceKm 0 is refused with "PW_Error_Validation"
    });
});
