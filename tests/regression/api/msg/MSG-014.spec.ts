// Regression script for MSG-014 (API, through the Apex REST resources): One way out for Portwood email, and a scratch-org mailbox for regression scripts.
// Skeleton written by tools/generators/regression from the @card:MSG-014 scenarios in
// score/acceptance/msg.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('MSG-014 One way out for Portwood email, and a scratch-org mailbox for regression scripts', () => {
    test.fixme(
        'A regression script signs in through the real sign-in email @card:MSG-014',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-014 @api @guest @security
            // Given a scratch org with force-app/scratch-only deployed and the scratch mailbox on
            // And a volunteer "Ava Reed" with an email address
            // When a script calls PortalIdentity.requestSignIn for Ava's address as the site guest
            // Then the sign-in email is saved in the scratch mailbox, and the org's daily email count does not change
            // When the script takes that mail and trades its link through PortalIdentity.exchangeLink
            // Then portwood/v1 calls made with the session act for "Ava Reed" only
            // And the mail is deleted, and no code, link, or mail body appears in the report or the console
        }
    );

    test.fixme(
        'Only a scratch org with the mailbox on keeps Portwood email from going out @card:MSG-014',
        { tag: '@api' },
        async () => {
            // Tags: @card:MSG-014 @api @security
            // Given the scratch mailbox is off
            // When Portwood sends a sign-in email
            // Then it goes out through Salesforce email, and nothing is saved in the scratch mailbox
            // And no file under force-app/core or force-app/portal calls Messaging.sendEmail except PW_EmailOutlet
            // And no packaged folder holds PW_ScratchMailbox, PW_Scratch_Mail__c, or PW_Scratch_Mailbox__c
        }
    );
});
