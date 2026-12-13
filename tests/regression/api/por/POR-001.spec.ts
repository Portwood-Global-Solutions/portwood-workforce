// Regression script for POR-001 (API, through the Apex REST resources): Get around the volunteer portal.
// Skeleton written by tools/generators/regression from the @card:POR-001 scenarios in
// score/acceptance/por.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('POR-001 Get around the volunteer portal', () => {
    test.fixme('The portal shows the org name, logo, and colors @card:POR-001', { tag: '@api' }, async () => {
        // Tags: @card:POR-001 @api @ui @op:Setup.getPortalBranding @public
        // Given the default Portwood Settings
        // And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
        // And a logo file "riverside-logo.png" is set as the portal logo
        // And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
        // And nobody is signed in to the portal
        // When the visitor opens the portal at "#/"
        // Then the portal posts to portwood/v1/setup/getPortalBranding with no session field
        // And the answer is HTTP 200 with a PortalBranding whose organizationName is "Riverside Helpers" and primaryColor is "#1B5FAA"
        // And the page header shows the "riverside-logo.png" logo with the text "Riverside Helpers"
        // And the page's primary buttons use the color "#1B5FAA"
    });

    test.fixme(
        'A signed-in volunteer sees their name and the volunteer menu @card:POR-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:POR-001 @api @ui @op:PortalIdentity.whoAmI @guest
            // Given the default Portwood Settings
            // And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
            // And a logo file "riverside-logo.png" is set as the portal logo
            // And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
            // And "Ava Reed" is signed in to the portal by magic link
            // When "Ava Reed" opens the portal at "#/" and opens the menu
            // Then the portal posts to portwood/v1/portal-identity/whoAmI and the answer is HTTP 200 with firstName "Ava" and lead false
            // And the menu shows the signed-in pages and a Sign out button
            // And the menu has no lead tools entries
        }
    );

    test.fixme('A lead volunteer also sees the lead tools in the menu @card:POR-001', { tag: '@api' }, async () => {
        // Tags: @card:POR-001 @api @ui @op:PortalIdentity.whoAmI @lead
        // Given the default Portwood Settings
        // And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
        // And a logo file "riverside-logo.png" is set as the portal logo
        // And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
        // And a volunteer "Leo Lead" with Lead Volunteer checked
        // And a Shift "Saturday Sort" with Lead Volunteer "Leo Lead" that starts today
        // And "Leo Lead" has a portal session with Sign-In Type "Lead"
        // When "Leo Lead" opens the portal at "#/" and opens the menu
        // Then the portal posts to portwood/v1/portal-identity/whoAmI and the answer is HTTP 200 with lead true
        // And the menu shows the lead tools entries
    });

    test.fixme('Who am I refuses a missing, expired, or forged session @card:POR-001', { tag: '@api' }, async () => {
        // Tags: @card:POR-001 @api @op:PortalIdentity.whoAmI @guest @lead @negative @security
        // Given the default Portwood Settings
        // And Portwood Settings Organization Name is "Riverside Helpers" and Brand Color is "#1B5FAA"
        // And a logo file "riverside-logo.png" is set as the portal logo
        // And a volunteer "Ava Reed" with Volunteer Status "Active" and email "ava.reed@example.org"
        // And these cases, each tried on its own:
        //   | session                                                                   |
        //   | no session                                                                |
        //   | a blank session                                                           |
        //   | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
        //   | a portal session with Sign-In Type "Magic Link" that was revoked          |
        //   | a forged session key that matches no Portal Session                       |
        //   | a portal session with Sign-In Type "Kiosk" (no self or lead scope)        |
        // And "Ava Reed" has the case's session
        // When the portal posts to portwood/v1/portal-identity/whoAmI with that session
        // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
        // And the answer carries no name or email
    });
});
