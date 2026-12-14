// Regression script for GRP-018 (API, through the Apex REST resources): Groups service: portal age and role rules, limits, and the leader's member type.
// Skeleton written by tools/generators/regression from the @card:GRP-018 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe("GRP-018 Groups service: portal age and role rules, limits, and the leader's member type", () => {
    test.fixme('A group leader must give a birthdate for each new person @card:GRP-018', { tag: '@api' }, async () => {
        // Tags: @card:GRP-018 @api @op:Groups.addMyGroupMembers @guest @negative
        // Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
        // And Maria is signed in to the portal
        // When Maria adds a new person "Sofia Rivera" with role "Member" and no birthdate
        // Then the call is refused with "PW_Error_Grp_Birthdate_Needed" and status 400
        // And no Contact "Sofia Rivera" is created
    });

    test.fixme('A group leader cannot add someone as a Leader @card:GRP-018', { tag: '@api' }, async () => {
        // Tags: @card:GRP-018 @api @op:Groups.addMyGroupMembers @guest @negative @security
        // Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
        // And Maria is signed in to the portal
        // When Maria adds a new person "Ben Cole", born 30 years ago, with role "Leader"
        // Then the call is refused with "PW_Error_Validation" and status 400
        // And no Contact "Ben Cole" is created
    });

    test.fixme(
        'A group leader who makes new people more than 10 times a day is told to wait @card:GRP-018',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-018 @api @op:Groups.addMyGroupMembers @guest @negative @security
            // Given a Volunteer Group "Harbor Credit Union Crew" led by "Pat Morgan", who manages a household with "Kim Morgan"
            // And Pat has made new people in 10 calls today
            // And Pat is signed in to the portal
            // When Pat adds a new person "Ben Cole", born 30 years ago, with role "Member"
            // Then the call is refused with "PW_Error_Rate_Limited" and status 429
            // And a call that adds Kim by her Contact Id still works
        }
    );

    test.fixme(
        'A group of 250 answers its first 200 members and counts them all @card:GRP-018',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-018 @api @op:Groups.getMyGroup @guest @bulk
            // Given a Volunteer Group "Harbor Credit Union Crew" led by "Pat Morgan" with 249 other members made by the factory
            // And Pat is signed in to the portal
            // When Pat opens his group
            // Then the answer lists 200 members, Pat first, then by name
            // And details.memberCount is 250
            // And the call stays within 4 SOQL queries
        }
    );

    test.fixme(
        "Picking a member as the group's leader makes them the Leader member @card:GRP-018",
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-018 @api @op:Groups.saveGroup
            // Given a coordinator
            // And a Volunteer Group "Rivera Family" led by "Maria Rivera" with member "Carlos Rivera" of Member Type "Member"
            // When the coordinator saves "Rivera Family" with Carlos as the leader
            // Then Carlos's Group Member record has Member Type "Leader"
            // And Maria's Group Member record has Member Type "Member"
            // And the group still has 2 Group Member records
            // And the call stays within 3 SOQL queries and 2 DML statements
        }
    );
});
