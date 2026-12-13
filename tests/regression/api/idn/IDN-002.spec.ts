// Regression script for IDN-002 (API, through the Apex REST resources): Portal identity service: profile.
// Skeleton written by tools/generators/regression from the @card:IDN-002 scenarios in
// score/acceptance/idn.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('IDN-002 Portal identity service: profile', () => {
    test.fixme("The signed-in volunteer's contact details @card:IDN-002", { tag: '@api' }, async () => {
        // Tags: @card:IDN-002 @api @op:PortalIdentity.getMyProfile @guest
        // Given an Active volunteer "Ana Ruiz" with Email "ana.ruiz@example.org", Phone "555-0100", Mailing City "Springfield", Emergency Contact Name "Rosa Ruiz", Birthdate 1990-04-02, and Preferred Language "en"
        // And Ana is signed in to the portal
        // When Ana opens her profile
        // Then the answer has firstName "Ana", lastName "Ruiz", email "ana.ruiz@example.org", phone "555-0100", mailingCity "Springfield", emergencyContactName "Rosa Ruiz", and preferredLanguage "en"
        // And the answer has no birthdate, Contact Id, or any field outside MyProfile
        // And the call stays within 1 SOQL query and 0 DML statements
    });

    test.fixme(
        "Save the signed-in volunteer's contact details; a new email must not belong to someone else @card:IDN-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-002 @api @op:PortalIdentity.saveMyProfile @guest
            // Given Ana is signed in to the portal with Email "ana.ruiz@example.org"
            // And no other Contact uses "ana.r@example.net"
            // When Ana saves her profile with email "ana.r@example.net", phone "555-0199", and emergencyContactPhone "555-0142"
            // Then Ana's Contact has Email "ana.r@example.net", Phone "555-0199", and Emergency Contact Phone "555-0142"
            //   """
            //   Contact: Email, Phone, PW_Emergency_Contact_Phone__c
            //   """
            // And the answer shows the saved values
            // And the call stays within 2 SOQL queries and 1 DML statement
        }
    );

    test.fixme(
        'Save my profile is refused: Another volunteer already uses that email. Ask a coordinator for help @card:IDN-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-002 @api @op:PortalIdentity.saveMyProfile @guest @negative
            // Given Ana is signed in to the portal with Email "ana.ruiz@example.org"
            // And another volunteer "Ben Cole" has Email "ben.cole@example.org"
            // When Ana saves her profile with email "ben.cole@example.org"
            // Then the call is refused with "PW_Error_Idn_Email_Taken" and status 400
            // And Ana's Email is still "ana.ruiz@example.org"
            // And Ben's Contact is unchanged
        }
    );

    test.fixme('A profile with a blank last name is refused @card:IDN-002', { tag: '@api' }, async () => {
        // Tags: @card:IDN-002 @api @op:PortalIdentity.saveMyProfile @guest @negative
        // Given Ana is signed in to the portal
        // When Ana saves her profile with lastName ""
        // Then the call is refused with "PW_Error_Validation" and status 400
        // And Ana's Contact is unchanged
    });

    test.fixme(
        "A profile save that names another person's Id changes nothing @card:IDN-002",
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-002 @api @op:PortalIdentity.saveMyProfile @guest @negative @security
            // Given Ana is signed in to the portal
            // And another volunteer "Ben Cole" with Phone "555-0300"
            // When Ana saves her profile with an extra field contactId set to Ben's Contact Id and phone "555-0999"
            // Then the call is refused with "PW_Error_Validation" and status 400
            // And Ben's Phone is still "555-0300" and Ana's Contact is unchanged
        }
    );

    test.fixme('Send a friend an invitation to volunteer; rate-limited @card:IDN-002', { tag: '@api' }, async () => {
        // Tags: @card:IDN-002 @api @op:PortalIdentity.referFriend @guest
        // Given Ana is signed in to the portal
        // When Ana refers friendName "Dev Shah" with friendEmail "dev.shah@example.org" and note "Come sort food with me"
        // Then the answer has accepted true
        // And one PW_Friend_Invite email is queued to "dev.shah@example.org" naming Ana as the friend who sent it
        //   """
        //   Message = PW_Message__c: PW_Email_Address__c = dev.shah@example.org,
        //     PW_Status__c = Queued, PW_Channel__c = Email
        //   """
        // And the call stays within 2 SOQL queries and 2 DML statements
    });

    test.fixme(
        'A referral to someone who already volunteers gets the same answer @card:IDN-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-002 @api @op:PortalIdentity.referFriend @guest @security
            // Given Ana is signed in to the portal
            // And another volunteer "Ben Cole" has Email "ben.cole@example.org"
            // When Ana refers friendName "Ben" with friendEmail "ben.cole@example.org"
            // Then the answer has accepted true and the same messageKey a new friend's referral gets
        }
    );

    test.fixme('Referrals past the limit are refused @card:IDN-002', { tag: '@api' }, async () => {
        // Tags: @card:IDN-002 @api @op:PortalIdentity.referFriend @guest @negative @security
        // Given Ana is signed in to the portal
        // And Portwood Settings has Friend Invites per Day 10, the default
        // And Ana has sent 10 referrals in the last 24 hours
        // When Ana refers one more friend
        // Then the call is refused with "PW_Error_Rate_Limited" and status 429
        // And no invitation email is queued
    });

    test.fixme('A referral with a badly formed email is refused @card:IDN-002', { tag: '@api' }, async () => {
        // Tags: @card:IDN-002 @api @op:PortalIdentity.referFriend @guest @negative
        // Given Ana is signed in to the portal
        // When Ana refers friendName "Dev Shah" with friendEmail "dev at example"
        // Then the call is refused with "PW_Error_Validation" and status 400
    });

    test.fixme(
        'In large org mode, make Experience Cloud users for approved volunteers with the profile the org picked @card:IDN-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-002 @api @op:PortalIdentity.createPortalUsers @system
            // Given Portwood Settings has Sign-In Mode "Large"
            //   """
            //   PW_Settings__mdt.PW_Identity_Mode__c = Large
            //   """
            // And Portwood Settings has Portal User Profile "Portwood Portal User", the Experience Cloud profile the org picked
            // And two Active volunteers "Ana Ruiz" and "Ben Cole" with emails and no portal user
            // And a coordinator
            // When the coordinator makes portal users for Ana and Ben
            // Then the answer has 2 results, both with success true
            // And each of them has an active User linked to their Contact, with their email and the profile "Portwood Portal User"
            // And each new User has the permission set group "PW_Volunteer_Portal" and the permission set "PW_Portal_Member", so the User is a member of the portal site
            // And the call stays within 3 SOQL queries and 1 DML statement
        }
    );

    test.fixme('Make portal users for 200 approved volunteers in one call @card:IDN-002', { tag: '@api' }, async () => {
        // Tags: @card:IDN-002 @api @op:PortalIdentity.createPortalUsers @bulk
        // Given Portwood Settings has Sign-In Mode "Large"
        // And 200 Active volunteers with unique emails and no portal user
        // And a coordinator
        // When the coordinator makes portal users for all 200 in one call
        // Then the answer has 200 results, all with success true
        // And 200 active Users exist, one per Contact
        // And the call stays within 3 SOQL queries, 1 DML statement, and 3000 ms of CPU
    });

    test.fixme(
        'Making portal users for more than 200 people at once is refused @card:IDN-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-002 @api @op:PortalIdentity.createPortalUsers @negative
            // Given Portwood Settings has Sign-In Mode "Large"
            // And 201 Active volunteers with no portal user
            // When the coordinator makes portal users for all 201 in one call
            // Then the call is refused with "PW_Error_Too_Many"
            // And no User is created
        }
    );

    test.fixme(
        'A user without a Portwood permission set cannot make portal users @card:IDN-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-002 @api @op:PortalIdentity.createPortalUsers @negative @security
            // Given Portwood Settings has Sign-In Mode "Large"
            // And a user with no Portwood permission set
            // And an Active volunteer "Ana Ruiz" with no portal user
            // When that user asks to make a portal user for Ana
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And no User is created
        }
    );

    test.fixme(
        'PortalIdentity profile refuses a missing, expired, or forged session @card:IDN-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:IDN-002 @api @op:PortalIdentity.getMyProfile @op:PortalIdentity.saveMyProfile @op:PortalIdentity.referFriend @guest @negative @security
            // Given Ana has a live Portal Session on "Ana's phone"
            // And these sessions:
            //   | session                          | how it is made                                            |
            //   | no session                       | the session field is left out of the POST body            |
            //   | a blank session                  | the session field is ""                                   |
            //   | an expired session               | a Portal Session for Ana with Expires At 1 minute ago      |
            //   | a revoked session                | a Portal Session for Ana with Revoked true                 |
            //   | a forged session                 | 64 random hex characters no Portal Session digest matches |
            //   | a session without the self scope | a live Portal Session with Sign-In Type "Lead"            |
            // When each of these sessions calls getMyProfile, saveMyProfile, and referFriend
            // Then every call is refused with "PW_Error_Not_Authorized" and status 401, with the same body
            // And the PortalIdentity service is never called, no Contact changes, and no email is queued
        }
    );

    test.fixme('Portal users are created only in large org mode @card:IDN-002', { tag: '@api' }, async () => {
        // Tags: @card:IDN-003 @card:IDN-002 @api @ui @op:PortalIdentity.createPortalUsers @negative
        // Given an admin
        // And Portwood Settings has Sign-In Mode "Small"
        // And an Active volunteer "Ana Ruiz" with an email
        // When the admin asks to make a portal user for Ana
        // Then the call is refused with "PW_Error_Feature_Off"
        // And the Portal access screen shows no Create portal users button, and the message for "PW_Error_Feature_Off" when the call is made anyway
        // And no User is created
    });
});
