// Regression script for IDN-008 (API, through the Apex REST resources): Portal email change: approve at the current address, verify the new one.
// Skeleton written by tools/generators/regression from the @card:IDN-008 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-008 Portal email change: approve at the current address, verify the new one', () => {
    test.fixme('Changing the portal email asks the current address first @card:IDN-008', { tag: '@api' }, async () => {
        // Tags: @card:IDN-008 @api @op:PortalIdentity.saveMyProfile @guest @security
        // Given Ana is signed in to the portal with Email "ana.ruiz@example.org"
        // And no other Contact uses "ana.r@example.net"
        // When Ana saves her profile with email "ana.r@example.net" and phone "555-0199"
        // Then Ana's Contact still has Email "ana.ruiz@example.org" and now has Phone "555-0199"
        // And one Login Challenge for Ana has Purpose "Email Change", Stage "Awaiting Current", New Email "ana.r@example.net", and Expires At 30 minutes from now
        //   """
        //   Login Challenge = PW_Login_Challenge__c (PW_Purpose__c, PW_Stage__c, PW_New_Email__c, PW_Link_Digest__c, PW_Expires_At__c)
        //   """
        // And its Link Digest is a SHA-256 hex digest, and no record or log holds the key itself
        // And a PW_Address_Change_Approve email is queued to "ana.ruiz@example.org" with a link whose key comes after "#link="
        // And the answer has messageKey "myProfile.email.checkCurrent" and pendingEmail "ana.r@example.net"
        // And the call stays within 4 SOQL queries and 4 DML statements
    });

    test.fixme(
        'The current address approves, and a link goes to the new address @card:IDN-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-008 @api @op:PortalIdentity.confirmEmailChange @guest @public
            // Given Ana asked to change her email from "ana.ruiz@example.org" to "ana.r@example.net"
            // And no session
            // When someone posts the key from the PW_Address_Change_Approve email to confirmEmailChange
            // Then the answer has messageKey "myProfile.email.checkNew"
            // And the Login Challenge has Stage "Awaiting New", a new Link Digest, and Expires At 30 minutes from now
            // And a PW_Address_Change_Verify email is queued to "ana.r@example.net"
            // And Ana's Contact still has Email "ana.ruiz@example.org"
            // And posting the approve key again answers "PW_Error_Idn_Link_Expired"
        }
    );

    test.fixme(
        'Verifying the new address changes the email and ends every session @card:IDN-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-008 @api @op:PortalIdentity.confirmEmailChange @guest @public @security
            // Given Ana's change to "ana.r@example.net" was approved from "ana.ruiz@example.org"
            // And Ana is signed in on two devices
            // And no session
            // When someone posts the key from the PW_Address_Change_Verify email to confirmEmailChange
            // Then the answer has messageKey "myProfile.email.changed"
            // And Ana's Contact has Email "ana.r@example.net"
            // And the Login Challenge has Stage "Done", Used checked, and no New Email
            // And both of Ana's Portal Sessions are revoked (RT-02)
            // And a PW_Address_Changed email is queued to "ana.ruiz@example.org"
            // And the call stays within 5 SOQL queries and 5 DML statements
        }
    );

    test.fixme('A stolen session cannot move the account to another email @card:IDN-008', { tag: '@api' }, async () => {
        // Tags: @card:IDN-008 @api @op:PortalIdentity.saveMyProfile @op:PortalIdentity.confirmEmailChange @guest @security
        // Given an attacker holds Ana's portal session but cannot read "ana.ruiz@example.org"
        // When the attacker saves Ana's profile with email "attacker@example.net"
        // Then Ana's Contact still has Email "ana.ruiz@example.org"
        // And the only email queued is PW_Address_Change_Approve to "ana.ruiz@example.org", and nothing is sent to "attacker@example.net"
        // And confirmEmailChange with any key the attacker can make answers "PW_Error_Idn_Link_Expired"
        // And 31 minutes later Ana's change can no longer be approved, and her Email is unchanged
    });

    test.fixme('Every failed email change link gets the same answer @card:IDN-008', { tag: '@api' }, async () => {
        // Tags: @card:IDN-008 @api @op:PortalIdentity.confirmEmailChange @guest @public @negative @security
        // Given Ana has an email change waiting at Stage "Awaiting Current"
        // And no session
        // When someone posts to confirmEmailChange each of: an unknown key, the used approve key, a key 31 minutes old, a key from a cancelled change, a sign-in link key, a blank key, and a key of 65 characters
        // Then every answer is "PW_Error_Idn_Link_Expired" with the same status, body, and headers
        // And no Contact, Portal Session, or other Login Challenge changes
    });

    test.fixme('A new email change cancels the one before it @card:IDN-008', { tag: '@api' }, async () => {
        // Tags: @card:IDN-008 @api @op:PortalIdentity.saveMyProfile @guest
        // Given Ana asked to change her email to "ana.r@example.net" and has not approved it
        // When Ana saves her profile with email "ana.ruiz@example.com"
        // Then the earlier Login Challenge is Used and has no New Email
        // And the key from the earlier PW_Address_Change_Approve email answers "PW_Error_Idn_Link_Expired"
        // And a new PW_Address_Change_Approve email names "ana.ruiz@example.com"
    });

    test.fixme('The new email is checked again when it is verified @card:IDN-008', { tag: '@api' }, async () => {
        // Tags: @card:IDN-008 @api @op:PortalIdentity.confirmEmailChange @guest @public @negative @security
        // Given Ana's change to "ana.r@example.net" was approved from "ana.ruiz@example.org"
        // And another volunteer "Ben Cole" now has Email "ana.r@example.net"
        // When someone posts the key from the PW_Address_Change_Verify email to confirmEmailChange
        // Then the answer is "PW_Error_Idn_Link_Expired", the same as any failed link
        // And Ana's Contact still has Email "ana.ruiz@example.org" and her sessions still work
        // And the Login Challenge is Used and has no New Email
    });

    test.fixme(
        'Email Taken answers are limited per person, so the profile cannot list who volunteers @card:IDN-008',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-008 @api @op:PortalIdentity.saveMyProfile @guest @negative @security
            // Given Ana is signed in to the portal
            // And six other volunteers each have an email
            // When Ana saves her profile six times today, each with one of their emails
            // Then the first five answers are "PW_Error_Idn_Email_Taken" and the sixth is "PW_Error_Rate_Limited"
            // And the Rate Limit Bucket for Ana holds a SHA-256 hex digest of her Contact Id, never an email address
            // And no other Contact changes
        }
    );
});
