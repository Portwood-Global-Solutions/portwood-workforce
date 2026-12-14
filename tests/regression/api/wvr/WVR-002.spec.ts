// Regression script for WVR-002 (API, through the Apex REST resources): Waiver service: signing.
// Skeleton written by tools/generators/regression from the @card:WVR-002 scenarios in
// score/acceptance/wvr.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('WVR-002 Waiver service: signing', () => {
    test.fixme(
        'List signed waivers for volunteers (Volunteer 360 Waivers tab) @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.listSignedWaivers
            // Given a coordinator
            // And an Active Waiver Template "Warehouse Waiver" version 2 with Valid For (Months) 12
            // And Ana Ruiz signed version 2 a month ago, with a signed PDF
            // And Ana signed version 1 two years ago, and that signature is "Expired"
            // And Ben Cole signed version 2 last week
            // When the coordinator lists the signed waivers for Ana
            // Then the answer has 2 SignedWaiverViews, both for Ana
            // And the version 2 view has status "Valid", signedByName "Ana Ruiz", forContactName "Ana Ruiz", expiresOn 11 months from today, and a signedPdf link
            // And the version 1 view has status "Expired"
            // And nothing of Ben's is in the answer
        }
    );

    test.fixme('A signature that ends within 30 days shows as expiring @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.listSignedWaivers
        // Given a coordinator
        // And Ana Ruiz has a Valid Waiver Signature on "Warehouse Waiver" with Expires On 20 days from today
        // When the coordinator lists the signed waivers for Ana
        // Then Ana's view has status "Valid", expiresSoon true, and expiresOn 20 days from today
        //   """
        //   expiresSoon = Valid and Expires On within Expiry Reminder (Days Before) (PW_Settings__mdt.PW_Expiry_Reminder_Days__c, 30)
        //   """
    });

    test.fixme('Signed waivers is refused for more than 200 people @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.listSignedWaivers @negative
        // Given a coordinator
        // And 201 volunteers
        // When the coordinator lists the signed waivers for all 201 in one call
        // Then the call is refused with "PW_Error_Too_Many"
    });

    test.fixme(
        'Signed waivers show nothing to a user without a Portwood permission set @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.listSignedWaivers @negative @security
            // Given a user with no Portwood permission set
            // And Ana Ruiz has a Valid Waiver Signature on "Warehouse Waiver"
            // When that user lists the signed waivers for Ana
            // Then the answer has no SignedWaiverViews
            // And no Waiver Signature changes
        }
    );

    test.fixme('Signed waivers for 200 people in one call @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.listSignedWaivers @bulk
        // Given a coordinator
        // And 200 volunteers, each with one Valid Waiver Signature on "Warehouse Waiver" and a signed PDF
        // When the coordinator lists the signed waivers for all 200 in one call
        // Then the answer has 200 SignedWaiverViews, each with a signedPdf link
        // And the call stays within 3 SOQL queries, 0 DML statements, and 800 ms of CPU
    });

    test.fixme(
        'The waivers the signed-in volunteer (or the minors they sign for) must sign now @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.listWaiversToSign @guest
            // Given Portwood Settings has Age Needing a Guardian 18
            //   """
            //   PW_Settings__mdt.Default.PW_Guardian_Age__c = 18
            //   """
            // And an Active Waiver Template "Warehouse Waiver" version 2 with Guardian Signs for Minors true, required by the "Food Sort" role through a Requirement of Type "Waiver"
            //   """
            //   PW_Requirement__c (PW_Requirement_Type__c = Waiver, PW_Waiver_Template__c, PW_Active__c = true) linked by PW_Role_Requirement__c
            //   """
            // And Ben Cole has a Confirmed Assignment on a "Food Sort" shift and no signature on "Warehouse Waiver"
            // And Mia Cole, age 15, whose Guardian is Ben, has a Confirmed Assignment on a "Food Sort" shift and no signature
            //   """
            //   Contact Mia: Birthdate = today - 15 years, PW_Guardian__c = Ben Cole
            //   """
            // And Ben is signed in to the portal
            // When Ben asks for the waivers to sign
            //   """
            //   POST /services/apexrest/portwood/v1/waiver/listWaiversToSign  { "session": "<Ben's session key>" }
            //   """
            // Then the answer has 2 WaiverToSign entries for "Warehouse Waiver" version 2
            // And one is for Ben, with forContactName "Ben Cole" and guardianSigning false
            // And one is for Mia, with forContactName "Mia Cole" and guardianSigning true
            // And each carries the full text and a textDigest equal to the template's Text Hash
        }
    );

    test.fixme(
        'A waiver already signed and still valid is not listed again @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.listWaiversToSign @guest
            // Given an Active Waiver Template "Warehouse Waiver" required by the "Food Sort" role
            // And Ana Ruiz has a Confirmed Assignment on a "Food Sort" shift and a Valid signature on the current version
            // And Ana is signed in to the portal
            // When Ana asks for the waivers to sign
            // Then the answer is an empty list
        }
    );

    test.fixme(
        'A volunteer cannot list the waivers of a minor who is not theirs @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.listWaiversToSign @guest @negative @security
            // Given Mia Cole, age 15, whose Guardian is Ben Cole
            // And Ana Ruiz is signed in to the portal
            // When Ana asks for the waivers to sign for Mia
            //   """
            //   { "session": "<Ana's session key>", "forContactId": "{Mia Cole}" }
            //   """
            // Then the call is refused with "PW_Error_Not_Authorized" with status 401
            // And the answer holds nothing about Mia
        }
    );

    test.fixme(
        'Store an acceptance with its audit fields and signed PDF; a kiosk may sign for the volunteer at the counter @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @guest
            // Given an Active Waiver Template "Warehouse Waiver" version 2 with Valid For (Months) 12 and Text Hash "<digest of version 2>"
            // And Ana Ruiz is signed in to the portal from IP address 203.0.113.7 in a browser that reports "Mozilla/5.0 (test)"
            // When Ana signs "Warehouse Waiver" version 2
            //   """
            //   { "session": "<Ana's session key>", "request": { "templateId": "{Warehouse Waiver v2}", "typedName": "Ana Ruiz", "inkImage": "<base64 PNG>", "consentGiven": true, "scrolledToEnd": true, "textDigestShown": "<digest of version 2>" } }
            //   """
            // Then Ana has a Waiver Signature on version 2 with these values:
            //   | Label                          | API name                    | Value                     |
            //   | Person Covered                 | PW_Contact__c               | Ana Ruiz                  |
            //   | Template Version               | PW_Template_Version__c      | 2                         |
            //   | Status                         | PW_Status__c                | Valid                     |
            //   | Signed By                      | PW_Accepted_By__c           | Self                      |
            //   | Signed On                      | PW_Accepted_On__c           | now                       |
            //   | Expires On                     | PW_Expires_On__c            | today + 12 months         |
            //   | Agreed to Sign Electronically  | PW_Electronic_Consent__c    | true                      |
            //   | Signed Name                    | PW_Typed_Name__c            | Ana Ruiz                  |
            //   | Text Hash                      | PW_Text_Digest__c           | <digest of version 2>     |
            //   | IP Address                     | PW_IP_Address__c            | 203.0.113.7               |
            //   | Browser                        | PW_User_Agent__c            | Mozilla/5.0 (test)        |
            //   | Channel                        | PW_Channel__c               | Portal                    |
            //   | Provider                       | PW_Provider__c              | Native                    |
            // And the Signature Image File ID and the PDF File ID point to files linked to Ana's Contact
            // And the answer has the acceptanceId, a signedPdf link, and expiresOn today + 12 months
            // And a PW_Waiver_Accepted__e event is published with the signature Id, Ana's Contact Id, and the template Id
        }
    );

    test.fixme('A kiosk signs for a volunteer at the counter @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @kiosk
        // Given the kiosk "Front Desk" is registered at the Location "Main Warehouse"
        // And Ana Ruiz has a Confirmed Assignment today on a shift at "Main Warehouse" and no signature on the Active "Warehouse Waiver"
        // When the kiosk signs "Warehouse Waiver" for Ana with her typed name, drawn mark, consent, and the text read to the end
        // Then Ana has a Valid Waiver Signature on the current version with Channel "Kiosk" and Signed By "Self"
        // And a PW_Waiver_Accepted__e event is published for Ana
    });

    test.fixme(
        'A kiosk cannot sign for someone with nothing at its location @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @kiosk @negative @security
            // Given the kiosk "Front Desk" is registered at the Location "Main Warehouse"
            // And Dev Shah has no Assignment today at "Main Warehouse" and has not checked in there today as a walk-in
            // When the kiosk signs "Warehouse Waiver" for Dev
            // Then the call is refused with "PW_Error_Not_Authorized" with status 401
            // And Dev has no Waiver Signature
        }
    );

    test.fixme('A guardian signs for their minor @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @guest
        // Given an Active Waiver Template "Warehouse Waiver" with Guardian Signs for Minors true
        // And Mia Cole, age 15, whose Guardian is Ben Cole
        // And Ben is signed in to the portal
        // When Ben signs "Warehouse Waiver" for Mia with his own typed name, consent, and the text read to the end
        //   """
        //   { "request": { "templateId": "{Warehouse Waiver}", "forContactId": "{Mia Cole}", "typedName": "Ben Cole", "consentGiven": true, "scrolledToEnd": true, "textDigestShown": "<current digest>", "inkImage": "<base64 PNG>" } }
        //   """
        // Then Mia has a Valid Waiver Signature with Person Covered "Mia Cole", Signed By "Guardian", Guardian "Ben Cole", and Signed Name "Ben Cole"
        //   """
        //   PW_Waiver_Acceptance__c (PW_Contact__c = Mia, PW_Accepted_By__c = Guardian, PW_Guardian__c = Ben, PW_Typed_Name__c = Ben Cole)
        //   """
        // And Ben has no new Waiver Signature of his own
        // And a PW_Waiver_Accepted__e event is published with Mia's Contact Id
    });

    test.fixme('An adult cannot sign for a minor who is not theirs @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative @security
        // Given an Active Waiver Template "Warehouse Waiver" with Guardian Signs for Minors true
        // And Mia Cole, age 15, whose Guardian is Ben Cole
        // And Ana Ruiz is signed in to the portal
        // When Ana signs "Warehouse Waiver" for Mia
        // Then the call is refused with "PW_Error_Not_Authorized" with status 401
        // And Mia has no Waiver Signature
    });

    test.fixme('A volunteer cannot sign for another adult @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative @security
        // Given an Active Waiver Template "Warehouse Waiver"
        // And Ana Ruiz and Dev Shah are adults with no Guardian link between them
        // And Ana is signed in to the portal
        // When Ana signs "Warehouse Waiver" for Dev
        // Then the call is refused with "PW_Error_Not_Authorized" with status 401
        // And Dev has no Waiver Signature
    });

    test.fixme('A minor cannot sign a guardian waiver for themselves @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
        // Given Portwood Settings has Age Needing a Guardian 18
        // And an Active Waiver Template "Warehouse Waiver" with Guardian Signs for Minors true
        // And Mia Cole, age 15, whose Guardian is Ben Cole
        // And Mia is signed in to the portal
        // When Mia signs "Warehouse Waiver" for herself
        // Then the call is refused with "PW_Error_Wvr_Guardian_Required"
        // And Mia has no Waiver Signature
    });

    test.fixme(
        'Sign waiver is refused: This waiver changed while you were reading it. Read the new version and sign again @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
            // Given an Active Waiver Template "Warehouse Waiver" version 2
            // And Ana Ruiz opened version 2 to sign, and was shown its Text Hash
            // And an admin activated version 3 while Ana was reading
            // And Ana is signed in to the portal
            // When Ana signs with the Text Hash of version 2
            // Then the call is refused with "PW_Error_Wvr_Text_Changed"
            // And Ana has no Waiver Signature on version 2 or version 3
        }
    );

    test.fixme('Sign waiver is refused when the text shown does not match @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
        // Given an Active Waiver Template "Warehouse Waiver" version 2
        // And Ana Ruiz is signed in to the portal
        // When Ana signs version 2 with a Text Hash that is not the hash of any version
        // Then the call is refused with "PW_Error_Wvr_Text_Changed"
        // And Ana has no Waiver Signature
    });

    test.fixme(
        'Sign waiver is refused: Check the box that says you agree to sign online @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
            // Given an Active Waiver Template "Warehouse Waiver"
            // And Ana Ruiz is signed in to the portal
            // When Ana signs "Warehouse Waiver" with consentGiven false
            // Then the call is refused with "PW_Error_Wvr_Consent_Missing"
            // And Ana has no Waiver Signature
        }
    );

    test.fixme(
        'Sign waiver is refused when the waiver was not read to the end @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
            // Given an Active Waiver Template "Warehouse Waiver"
            // And Ana Ruiz is signed in to the portal
            // When Ana signs "Warehouse Waiver" with scrolledToEnd false
            // Then the call is refused with "PW_Error_Wvr_Not_Scrolled"
            // And Ana has no Waiver Signature
        }
    );

    test.fixme('Sign waiver is refused for a typed name that is too long @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
        // Given an Active Waiver Template "Warehouse Waiver"
        // And Ana Ruiz is signed in to the portal
        // When Ana signs "Warehouse Waiver" with a typed name of 121 letters
        // Then the call is refused with status 400
        // And Ana has no Waiver Signature
    });

    test.fixme("The signed-in volunteer's signed waivers, with PDF links @card:WVR-002", { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.listMySignedWaivers @guest
        // Given Ana Ruiz signed "Warehouse Waiver" version 2 last month, with a signed PDF
        // And Ben Cole signed "Warehouse Waiver" version 2 last week
        // And Ana is signed in to the portal
        // When Ana asks for her signed waivers
        // Then the answer has 1 SignedWaiverView: "Warehouse Waiver" version 2, signed last month, status "Valid", with a signedPdf download link
        // And nothing of Ben's is in the answer
    });

    test.fixme('A guardian sees the waivers they signed for their minor @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.listMySignedWaivers @guest
        // Given Ben Cole signed "Warehouse Waiver" as Guardian for Mia Cole last week
        // And Ben is signed in to the portal
        // When Ben asks for his signed waivers
        // Then the answer has a SignedWaiverView with signedByName "Ben Cole" and forContactName "Mia Cole"
    });

    test.fixme(
        'Waiver signing refuses a missing, expired, or forged session @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.listWaiversToSign @op:Waiver.signWaiver @op:Waiver.listMySignedWaivers @guest @kiosk @negative @security
            // Given an Active Waiver Template "Warehouse Waiver"
            // And a volunteer "Ana Ruiz" with no signature
            // When each of these sessions calls listWaiversToSign, signWaiver for Ana, and listMySignedWaivers:
            //   | session                                                      |
            //   | no session                                                   |
            //   | a blank session                                              |
            //   | an expired session for Ana                                   |
            //   | a revoked session for Ana                                    |
            //   | a forged session                                             |
            //   | a kiosk session for a retired kiosk device                   |
            //   | a session for Ana without the self or kiosk scope (a lead session) |
            // Then every call is refused with "PW_Error_Not_Authorized" with status 401
            // And no query runs after the session check
            // And Ana has no Waiver Signature
        }
    );

    test.fixme("A kiosk cannot read anyone's signed waivers @card:WVR-002", { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.listMySignedWaivers @kiosk @negative @security
        // Given the kiosk "Front Desk" is registered at the Location "Main Warehouse"
        // And Ana Ruiz signed "Warehouse Waiver" last week
        // When the kiosk asks for signed waivers
        // Then the call is refused with "PW_Error_Not_Authorized" with status 401
    });

    test.fixme(
        'Record acceptances signed outside the portal (DocGen, paper), from Flow @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.recordExternalAcceptances @system
            // Given an Active Waiver Template "Warehouse Waiver" version 2 with Valid For (Months) 12
            // And volunteers Ana Ruiz and Ben Cole
            // When a Flow records two outside acceptances through PW_RecordSignatureAction
            //   """
            //   [ { "contactId": "{Ana Ruiz}", "templateId": "{Warehouse Waiver v2}", "signedOn": "yesterday 10:00", "signedPdfId": "{a ContentVersion}",
            //       "channel": "Portal", "provider": "DocGen", "providerReference": "DOCGEN-123" },
            //     { "contactId": "{Ben Cole}", "templateId": "{Warehouse Waiver v2}", "signedOn": "3 days ago 09:00", "channel": "Paper", "provider": "Native" } ]
            //   """
            // Then Ana has a Valid Waiver Signature on version 2 with Signed On yesterday at 10:00, Provider "DocGen", Provider Reference "DOCGEN-123", and PDF File ID set
            // And Ben has a Valid Waiver Signature on version 2 with Signed On 3 days ago and Channel "Paper"
            // And each signature's Expires On is 12 months after its Signed On
            // And the answer has 2 RecordResults with success true
            // And a PW_Waiver_Accepted__e event is published for each
        }
    );

    test.fixme(
        'An outside acceptance for a missing person is refused without stopping the others @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.recordExternalAcceptances @system @negative
            // Given an Active Waiver Template "Warehouse Waiver"
            // And a volunteer "Ana Ruiz"
            // When a Flow records outside acceptances for Ana and for a Contact Id that does not exist
            // Then Ana has a Valid Waiver Signature
            // And the answer has Ana's RecordResult with success true and the other with success false and errorKey "PW_Error_Validation"
        }
    );

    test.fixme(
        'Record external acceptances is refused for more than 200 rows @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.recordExternalAcceptances @system @negative
            // Given an Active Waiver Template "Warehouse Waiver"
            // And 201 volunteers
            // When a Flow records 201 outside acceptances in one call
            // Then the call is refused with "PW_Error_Too_Many"
            // And no Waiver Signature is created
        }
    );

    test.fixme('Record 200 outside acceptances in one call @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.recordExternalAcceptances @system @bulk
        // Given an Active Waiver Template "Warehouse Waiver"
        // And 200 volunteers
        // When a Flow records 200 outside acceptances in one call
        // Then 200 Valid Waiver Signatures are created
        // And 200 PW_Waiver_Accepted__e events are published
        // And the call stays within 3 SOQL queries, 1 DML statement, and 1500 ms of CPU
    });

    test.fixme(
        'Nightly, mark acceptances past their validity as expired and email re-sign links 30 days ahead @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.expireAcceptances @system
            // Given an Active Waiver Template "Warehouse Waiver" with Valid For (Months) 12
            // And Ana Ruiz has a Valid signature with Expires On yesterday
            // And Ben Cole has a Valid signature with Expires On exactly 30 days from today
            // And Cara Diaz has a Valid signature with Expires On 6 months from today
            // When the system expires acceptances as of today
            // Then Ana's signature has Status "Expired"
            // And Ben's and Cara's signatures still have Status "Valid"
            // And a "Waiver expiring soon" email (PW_Waiver_Expiring) with a link to sign again is queued for Ben
            // And no email is queued for Cara
            // And the answer is 1
        }
    );

    test.fixme('Who must sign which waiver, for one shift @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.listWaiverRoster
        // Given a coordinator
        // And a Shift "Saturday Food Sort" whose role requires the Active "Warehouse Waiver"
        // And Ana Ruiz, Ben Cole, and Cara Diaz have Confirmed Assignments on it
        // And Ana has a Valid signature on "Warehouse Waiver" and Ben's signature Expired last week
        // When the coordinator asks for the roster of people who have not signed for that shift
        //   """
        //   { "query": { "shiftId": "{Saturday Food Sort}", "notSignedOnly": true } }
        //   """
        // Then the answer has 2 WaiverRosterRows for "Warehouse Waiver": Ben with signed false and status "Expired", and Cara with signed false and no status
        // And Ana is not in the answer
        // And the same call with notSignedOnly false also answers Ana with signed true and status "Valid"
    });

    test.fixme('A waiver roster range longer than 92 days is refused @card:WVR-002', { tag: '@api' }, async () => {
        // Tags: @card:WVR-002 @api @op:Waiver.listWaiverRoster @negative
        // Given a coordinator
        // When the coordinator asks for the roster for a range of 120 days
        // Then the call is refused with "PW_Error_Validation"
    });

    test.fixme(
        'The nightly waiver expiry job handles 200 signatures in one batch @card:WVR-002',
        { tag: '@api' },
        async () => {
            // Tags: @card:WVR-002 @api @op:Waiver.expireAcceptances @system @bulk
            // Given 200 Valid Waiver Signatures with Expires On yesterday
            //   """
            //   Job = PW_WaiverExpiryJob (nightly 02:00, batch size 200), registered in the job catalog
            //   """
            // When PW_WaiverExpiryJob runs one batch of 200 signatures
            // Then all 200 have Status "Expired"
            // And the batch stays within the budget of Waiver.expireAcceptances: 3 SOQL queries, 2 DML statements, and 8000 ms of CPU
        }
    );
    test.fixme(
        "A waiver signed through the real portal site shows in the volunteer's list @card:WVR-002",
        { tag: '@api' },
        async () => {
            // Given a volunteer "Ava Reed" with a portal session and an Active waiver "General Volunteer Waiver"
            // When Ava signs "General Volunteer Waiver" through the real portal site (the site's address and its API path)
            // Then the answer is HTTP 200 with the signature, not HTTP 500
            // When Ava asks for her signed waivers the same way
            // Then "General Volunteer Waiver" is listed with today's date
            // And the PDF link the answer gives opens for Ava through the real site, or the answer gives no link
        }
    );
});
