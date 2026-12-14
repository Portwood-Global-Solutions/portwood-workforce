// Regression script for GRP-017 (API, through the Apex REST resources): Groups service: portal leaders cannot take an email, make a minor a guardian, or tell which Ids exist.
// Skeleton written by tools/generators/regression from the @card:GRP-017 scenarios in
// score/acceptance/grp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('GRP-017 Groups service: portal leaders cannot take an email, make a minor a guardian, or tell which Ids exist', () => {
    test.fixme(
        'A group leader cannot add a new person with an email another volunteer uses @card:GRP-017',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-017 @api @op:Groups.addMyGroupMembers @guest @negative @security
            // Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
            // And a volunteer "Ana Ruiz" with email "ana.ruiz@example.org" who is in no group Maria leads
            // And Maria is signed in to the portal
            // When Maria adds a new person "Ana Ruiz", born 30 years ago, with email " Ana.Ruiz@Example.org " and role "Member"
            // Then the call is refused with "PW_Error_Idn_Email_Taken" and status 400
            // And only Ana's own Contact has the email "ana.ruiz@example.org"
            // And a sign-in link asked for "ana.ruiz@example.org" signs in to Ana's own Contact
        }
    );

    test.fixme(
        'Asking about emails through Add member stops after 5 a day @card:GRP-017',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-017 @api @op:Groups.addMyGroupMembers @guest @negative @security
            // Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
            // And 6 volunteers whose emails Maria has guessed
            // And Maria is signed in to the portal
            // When Maria adds a new person with each of the 6 emails, one call each
            // Then the first 5 calls are refused with "PW_Error_Idn_Email_Taken"
            // And the 6th is refused with "PW_Error_Rate_Limited" and status 429
            // And for the rest of the day a call that adds a new person with an unused email is refused with "PW_Error_Rate_Limited" too
        }
    );

    test.fixme(
        'A group leader who is a minor is not made the guardian of a child they add @card:GRP-017',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-017 @api @op:Groups.addMyGroupMembers @guest @negative @security
            // Given Portwood Settings has Age Needing a Guardian 18
            // And a Volunteer Group "Young Family" led by "Tess Young", born 15 years ago
            // And Tess is signed in to the portal
            // When Tess adds "Kit Young", born 6 years ago, with role "Minor"
            // Then the call is refused with "PW_Error_Grp_Minor_Needs_Guardian" and status 400
            // And no Contact "Kit Young" is created
            // And no Contact has Tess as Guardian
        }
    );

    test.fixme(
        'A parent with no birthdate on file is still made the guardian of a child they add @card:GRP-017',
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-017 @api @op:Groups.addMyGroupMembers @guest
            // Given Portwood Settings has Age Needing a Guardian 18
            // And a Volunteer Group "Rivera Family" led by "Maria Rivera", who has no Birthdate and no Guardian
            // And Maria is signed in to the portal
            // When Maria adds "Leo Rivera", born 15 years ago, with role "Minor"
            // Then a new Contact "Leo Rivera" exists with Guardian Maria
            // And Leo has a Group Member record in "Rivera Family" with Member Type "Minor"
        }
    );

    test.fixme(
        "Another family's Ids look the same as missing ones and keep the leader signed in @card:GRP-017",
        { tag: '@api' },
        async () => {
            // Tags: @card:GRP-017 @api @op:Groups.addMyGroupMembers @op:Groups.removeMyGroupMember @guest @negative @security
            // Given a Volunteer Group "Rivera Family" led by "Maria Rivera"
            // And a Volunteer Group "Chen Family" led by "Wei Chen" with member "Lin Chen"
            // And a Group Member record of "Rivera Family" that was deleted
            // And Maria is signed in to the portal
            // When Maria adds Lin by her Contact Id, removes Lin's Group Member record, and removes the deleted Group Member record
            // Then each call is refused with "PW_Error_Not_Found", status 404, and the same message
            // And Maria's session still works
            // And nothing in "Chen Family" changes
        }
    );

    test.fixme('Staff get Not Found for a group or person they cannot see @card:GRP-017', { tag: '@api' }, async () => {
        // Tags: @card:GRP-017 @api @op:Groups.saveGroup @op:Groups.addMembers @negative @security
        // Given a Chapter Coordinator of the "North" chapter
        // And a Volunteer Group "South Crew" and a volunteer "Sam South" that sharing hides from them
        // When they save a group "North Crew" with Sam as the leader, add Sam to a North group, and add a North volunteer to "South Crew"
        // Then each call is refused with "PW_Error_Not_Found"
        // And no Volunteer Group or Group Member is created
    });
});
