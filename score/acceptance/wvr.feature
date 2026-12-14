@module:wvr
Feature: Waiver
  Versioned waiver text and free e-signature built into Portwood. A person reads the whole waiver,
  agrees to sign online, types their name, and draws a mark. Portwood keeps the mark, the IP
  address, the browser, the time, and a hash of the exact text they saw, makes a signed PDF, lets a
  parent or guardian sign for a minor, and marks old signatures expired.

  # ---------------------------------------------------------------------------------------------
  # WVR-001 Waiver service: templates
  # ---------------------------------------------------------------------------------------------

  @card:WVR-001 @api @op:Waiver.saveTemplateDraft
  Scenario: Save the waiver wizard's draft (a new waiver, or a new version of a live one)
    Given an admin
    And a live Waiver Template "Warehouse Waiver" version 1 with Status "Active"
      """
      Waiver Template = PW_Waiver_Template__c (Name, PW_Series__c, PW_Version__c = 1, PW_Status__c = Active, PW_Body__c, PW_Body_Digest__c)
      """
    When the admin saves a draft that changes the text of "Warehouse Waiver"
      """
      { "draft": { "templateId": "{Warehouse Waiver v1}", "name": "Warehouse Waiver", "bodyHtml": "<p>New text for 2027.</p>", "validityMonths": 12, "guardianForMinors": true } }
      """
    Then a new Waiver Template "Warehouse Waiver" exists with Version 2, Status "Draft", the same Series Code as version 1, Valid For (Months) 12, and Guardian Signs for Minors true
    And version 1 still has Status "Active" and its old text
    And the answer is a WaiverTemplateView for version 2 with status "Draft" and acceptedCount 0

  @card:WVR-001 @api @op:Waiver.saveTemplateDraft
  Scenario: Save a brand new waiver as a draft
    Given an admin
    When the admin saves a draft with no templateId, named "Kitchen Waiver", with text "<p>Wear closed shoes.</p>"
    Then a Waiver Template "Kitchen Waiver" exists with Version 1 and Status "Draft"
    And no other Waiver Template has the same Series Code

  @card:WVR-001 @api @op:Waiver.saveTemplateDraft @negative
  Scenario: Save template draft is refused: Add the waiver text before you publish
    Given an admin
    When the admin saves a draft named "Kitchen Waiver" with blank text
      """
      { "draft": { "name": "Kitchen Waiver", "bodyHtml": "", "guardianForMinors": false } }
      """
    Then the call is refused with "PW_Error_Wvr_Empty_Body"
    And no Waiver Template is saved

  @card:WVR-001 @api @op:Waiver.saveTemplateDraft @negative
  Scenario: Save template draft is refused when the name is blank
    Given an admin
    When the admin saves a draft with a blank name and the text "<p>Wear closed shoes.</p>"
    Then the call is refused with "PW_Error_Validation"
    And no Waiver Template is saved

  @card:WVR-001 @api @op:Waiver.saveTemplateDraft @negative @security
  Scenario: Save template draft changes nothing for a user without a Portwood permission set
    Given a user with no Portwood permission set
      """
      None of PW_Admin, PW_Coordinator, PW_Safety_Officer
      """
    When that user saves a draft named "Kitchen Waiver" with the text "<p>Wear closed shoes.</p>"
    Then the call is refused
    And no Waiver Template is saved

  @card:WVR-001 @api @op:Waiver.activateTemplate
  Scenario: Publish a waiver version; the old version retires and its acceptances keep pointing at it
    Given an admin
    And a Waiver Template "Warehouse Waiver" version 1 with Status "Active", activated last year
    And Ana Ruiz and Ben Cole each have a Valid Waiver Signature on version 1
    And a draft "Warehouse Waiver" version 2 with new text
    When the admin activates version 2
    Then version 2 has Status "Active", Activated On now, and a Text Hash of its text
      """
      PW_Waiver_Template__c.PW_Activated_On__c, PW_Body_Digest__c = SHA-256 hex of PW_Body__c
      """
    And version 1 has Status "Retired"
    And Ana's and Ben's Waiver Signatures still point to version 1, with Template Version 1 and Status "Valid"
    And the answer is a WaiverTemplateView for version 2 with status "Active"

  @card:WVR-001 @api @op:Waiver.activateTemplate @negative
  Scenario: Activate is refused for a waiver that was deleted
    Given an admin
    And a draft Waiver Template "Old Draft" that was deleted
    When the admin activates "Old Draft"
    Then the call is refused with "PW_Error_Not_Found"

  @card:WVR-001 @api @op:Waiver.activateTemplate @negative
  Scenario: Activate is refused for a draft with no text
    Given an admin
    And a draft Waiver Template "Kitchen Waiver" with blank Waiver Text
    When the admin activates "Kitchen Waiver"
    Then the call is refused with "PW_Error_Wvr_Empty_Body"
    And "Kitchen Waiver" still has Status "Draft"

  @card:WVR-001 @api @op:Waiver.listTemplates
  Scenario: List waivers and their versions for the Waiver Editor
    Given a coordinator
    And a Waiver Template "Warehouse Waiver" with version 1 "Retired", version 2 "Active", and version 3 "Draft"
    And 4 Waiver Signatures on version 1 and 2 on version 2
    And a Waiver Template "Kitchen Waiver" version 1 "Active" with no signatures
    When the coordinator lists the waivers
    Then the answer has 4 WaiverTemplateViews
    And "Warehouse Waiver" version 1 has acceptedCount 4, version 2 has acceptedCount 2, and version 3 has acceptedCount 0
    And each view carries its status, text, Valid For (Months), and Guardian Signs for Minors

  @card:WVR-001 @api @op:Waiver.sendWaiverRequests
  Scenario: Email volunteers a link to sign a waiver (the Send Waiver Request quick action)
    Given a coordinator
    And an Active Waiver Template "Warehouse Waiver"
    And volunteers Ana Ruiz and Ben Cole, both with an email address
    When the coordinator sends a waiver request for "Warehouse Waiver" to Ana and Ben
    Then a "Please sign your waiver" email (PW_Waiver_Request) is queued for Ana and for Ben, each related to "Warehouse Waiver" and carrying a link to the portal's Waivers page
    And the answer has 2 RecordResults with success true
    And no Waiver Signature is created

  @card:WVR-001 @api @op:Waiver.sendWaiverRequests @negative
  Scenario: Send waiver requests is refused: This waiver is not live yet. Publish it first
    Given a coordinator
    And a draft Waiver Template "Kitchen Waiver"
    And a volunteer "Ana Ruiz"
    When the coordinator sends a waiver request for "Kitchen Waiver" to Ana
    Then the call is refused with "PW_Error_Wvr_Not_Active"
    And no email is queued

  @card:WVR-001 @api @op:Waiver.sendWaiverRequests @negative
  Scenario: Send waiver requests is refused for more than 200 people
    Given a coordinator
    And an Active Waiver Template "Warehouse Waiver"
    And 201 volunteers
    When the coordinator sends a waiver request for "Warehouse Waiver" to all 201 in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no email is queued

  @card:WVR-001 @api @op:Waiver.sendWaiverRequests @negative
  Scenario: A person with no email address does not stop the other requests
    Given a coordinator
    And an Active Waiver Template "Warehouse Waiver"
    And a volunteer "Ana Ruiz" with an email address and a volunteer "Dev Shah" with no email address
    When the coordinator sends a waiver request for "Warehouse Waiver" to Ana and Dev
    Then a "Please sign your waiver" email (PW_Waiver_Request) is queued for Ana
    And the answer has Ana's RecordResult with success true and Dev's with success false and an errorKey

  @card:WVR-001 @api @op:Waiver.sendWaiverRequests @bulk
  Scenario: Send waiver requests to 200 people in one call
    Given a coordinator
    And an Active Waiver Template "Warehouse Waiver"
    And 200 volunteers with email addresses
    When the coordinator sends a waiver request for "Warehouse Waiver" to all 200 in one call
    Then 200 "Please sign your waiver" emails are queued
    And the answer has 200 RecordResults with success true
    And the call stays within 7 SOQL queries, 1 DML statement, and 1500 ms of CPU

  # ---------------------------------------------------------------------------------------------
  # WVR-002 Waiver service: signing
  # ---------------------------------------------------------------------------------------------

  @card:WVR-002 @api @op:Waiver.listSignedWaivers
  Scenario: List signed waivers for volunteers (Volunteer 360 Waivers tab)
    Given a coordinator
    And an Active Waiver Template "Warehouse Waiver" version 2 with Valid For (Months) 12
    And Ana Ruiz signed version 2 a month ago, with a signed PDF
    And Ana signed version 1 two years ago, and that signature is "Expired"
    And Ben Cole signed version 2 last week
    When the coordinator lists the signed waivers for Ana
    Then the answer has 2 SignedWaiverViews, both for Ana
    And the version 2 view has status "Valid", signedByName "Ana Ruiz", forContactName "Ana Ruiz", expiresOn 11 months from today, and a signedPdf link
    And the version 1 view has status "Expired"
    And nothing of Ben's is in the answer

  @card:WVR-002 @api @op:Waiver.listSignedWaivers
  Scenario: A signature that ends within 30 days shows as expiring
    Given a coordinator
    And Ana Ruiz has a Valid Waiver Signature on "Warehouse Waiver" with Expires On 20 days from today
    When the coordinator lists the signed waivers for Ana
    Then Ana's view has status "Valid", expiresSoon true, and expiresOn 20 days from today
      """
      expiresSoon = Valid and Expires On within Expiry Reminder (Days Before) (PW_Settings__mdt.PW_Expiry_Reminder_Days__c, 30)
      """

  @card:WVR-002 @api @op:Waiver.listSignedWaivers @negative
  Scenario: Signed waivers is refused for more than 200 people
    Given a coordinator
    And 201 volunteers
    When the coordinator lists the signed waivers for all 201 in one call
    Then the call is refused with "PW_Error_Too_Many"

  @card:WVR-002 @api @op:Waiver.listSignedWaivers @negative @security
  Scenario: Signed waivers show nothing to a user without a Portwood permission set
    Given a user with no Portwood permission set
    And Ana Ruiz has a Valid Waiver Signature on "Warehouse Waiver"
    When that user lists the signed waivers for Ana
    Then the answer has no SignedWaiverViews
    And no Waiver Signature changes

  @card:WVR-002 @api @op:Waiver.listSignedWaivers @bulk
  Scenario: Signed waivers for 200 people in one call
    Given a coordinator
    And 200 volunteers, each with one Valid Waiver Signature on "Warehouse Waiver" and a signed PDF
    When the coordinator lists the signed waivers for all 200 in one call
    Then the answer has 200 SignedWaiverViews, each with a signedPdf link
    And the call stays within 3 SOQL queries, 0 DML statements, and 800 ms of CPU

  @card:WVR-002 @api @op:Waiver.listWaiversToSign @guest
  Scenario: The waivers the signed-in volunteer (or the minors they sign for) must sign now
    Given Portwood Settings has Age Needing a Guardian 18
      """
      PW_Settings__mdt.Default.PW_Guardian_Age__c = 18
      """
    And an Active Waiver Template "Warehouse Waiver" version 2 with Guardian Signs for Minors true, required by the "Food Sort" role through a Requirement of Type "Waiver"
      """
      PW_Requirement__c (PW_Requirement_Type__c = Waiver, PW_Waiver_Template__c, PW_Active__c = true) linked by PW_Role_Requirement__c
      """
    And Ben Cole has a Confirmed Assignment on a "Food Sort" shift and no signature on "Warehouse Waiver"
    And Mia Cole, age 15, whose Guardian is Ben, has a Confirmed Assignment on a "Food Sort" shift and no signature
      """
      Contact Mia: Birthdate = today - 15 years, PW_Guardian__c = Ben Cole
      """
    And Ben is signed in to the portal
    When Ben asks for the waivers to sign
      """
      POST /services/apexrest/portwood/v1/waiver/listWaiversToSign  { "session": "<Ben's session key>" }
      """
    Then the answer has 2 WaiverToSign entries for "Warehouse Waiver" version 2
    And one is for Ben, with forContactName "Ben Cole" and guardianSigning false
    And one is for Mia, with forContactName "Mia Cole" and guardianSigning true
    And each carries the full text and a textDigest equal to the template's Text Hash

  @card:WVR-002 @api @op:Waiver.listWaiversToSign @guest
  Scenario: A waiver already signed and still valid is not listed again
    Given an Active Waiver Template "Warehouse Waiver" required by the "Food Sort" role
    And Ana Ruiz has a Confirmed Assignment on a "Food Sort" shift and a Valid signature on the current version
    And Ana is signed in to the portal
    When Ana asks for the waivers to sign
    Then the answer is an empty list

  @card:WVR-002 @api @op:Waiver.listWaiversToSign @guest @negative @security
  Scenario: A volunteer cannot list the waivers of a minor who is not theirs
    Given Mia Cole, age 15, whose Guardian is Ben Cole
    And Ana Ruiz is signed in to the portal
    When Ana asks for the waivers to sign for Mia
      """
      { "session": "<Ana's session key>", "forContactId": "{Mia Cole}" }
      """
    Then the call is refused with "PW_Error_Not_Found" with status 404, and the person stays signed in
    And the answer holds nothing about Mia

  @card:WVR-002 @api @op:Waiver.signWaiver @guest
  Scenario: Store an acceptance with its audit fields and signed PDF; a kiosk may sign for the volunteer at the counter
    Given an Active Waiver Template "Warehouse Waiver" version 2 with Valid For (Months) 12 and Text Hash "<digest of version 2>"
    And Ana Ruiz is signed in to the portal from IP address 203.0.113.7 in a browser that reports "Mozilla/5.0 (test)"
    When Ana signs "Warehouse Waiver" version 2
      """
      { "session": "<Ana's session key>", "request": { "templateId": "{Warehouse Waiver v2}", "typedName": "Ana Ruiz", "inkImage": "<base64 PNG>", "consentGiven": true, "scrolledToEnd": true, "textDigestShown": "<digest of version 2>" } }
      """
    Then Ana has a Waiver Signature on version 2 with these values:
      | Label                          | API name                    | Value                     |
      | Person Covered                 | PW_Contact__c               | Ana Ruiz                  |
      | Template Version               | PW_Template_Version__c      | 2                         |
      | Status                         | PW_Status__c                | Valid                     |
      | Signed By                      | PW_Accepted_By__c           | Self                      |
      | Signed On                      | PW_Accepted_On__c           | now                       |
      | Expires On                     | PW_Expires_On__c            | today + 12 months         |
      | Agreed to Sign Electronically  | PW_Electronic_Consent__c    | true                      |
      | Signed Name                    | PW_Typed_Name__c            | Ana Ruiz                  |
      | Text Hash                      | PW_Text_Digest__c           | <digest of version 2>     |
      | IP Address                     | PW_IP_Address__c            | 203.0.113.7               |
      | Browser                        | PW_User_Agent__c            | Mozilla/5.0 (test)        |
      | Channel                        | PW_Channel__c               | Portal                    |
      | Provider                       | PW_Provider__c              | Native                    |
    And the Signature Image File ID and the PDF File ID point to files linked to Ana's Contact
    And the answer has the acceptanceId, a signedPdf link, and expiresOn today + 12 months
    And a PW_Waiver_Accepted__e event is published with the signature Id, Ana's Contact Id, and the template Id

  @card:WVR-002 @api @op:Waiver.signWaiver @kiosk
  Scenario: A kiosk signs for a volunteer at the counter
    Given the kiosk "Front Desk" is registered at the Location "Main Warehouse"
    And Ana Ruiz has a Confirmed Assignment today on a shift at "Main Warehouse" and no signature on the Active "Warehouse Waiver"
    When the kiosk signs "Warehouse Waiver" for Ana with her typed name, drawn mark, consent, and the text read to the end
    Then Ana has a Valid Waiver Signature on the current version with Channel "Kiosk" and Signed By "Self"
    And a PW_Waiver_Accepted__e event is published for Ana

  @card:WVR-002 @api @op:Waiver.signWaiver @kiosk @negative @security
  Scenario: A kiosk cannot sign for someone with nothing at its location
    Given the kiosk "Front Desk" is registered at the Location "Main Warehouse"
    And Dev Shah has no Assignment today at "Main Warehouse" and has not checked in there today as a walk-in
    When the kiosk signs "Warehouse Waiver" for Dev
    Then the call is refused with "PW_Error_Ksk_Not_Here" with status 400
    And Dev has no Waiver Signature

  @card:WVR-002 @api @op:Waiver.signWaiver @guest
  Scenario: A guardian signs for their minor
    Given an Active Waiver Template "Warehouse Waiver" with Guardian Signs for Minors true
    And Mia Cole, age 15, whose Guardian is Ben Cole
    And Ben is signed in to the portal
    When Ben signs "Warehouse Waiver" for Mia with his own typed name, consent, and the text read to the end
      """
      { "request": { "templateId": "{Warehouse Waiver}", "forContactId": "{Mia Cole}", "typedName": "Ben Cole", "consentGiven": true, "scrolledToEnd": true, "textDigestShown": "<current digest>", "inkImage": "<base64 PNG>" } }
      """
    Then Mia has a Valid Waiver Signature with Person Covered "Mia Cole", Signed By "Guardian", Guardian "Ben Cole", and Signed Name "Ben Cole"
      """
      PW_Waiver_Acceptance__c (PW_Contact__c = Mia, PW_Accepted_By__c = Guardian, PW_Guardian__c = Ben, PW_Typed_Name__c = Ben Cole)
      """
    And Ben has no new Waiver Signature of his own
    And a PW_Waiver_Accepted__e event is published with Mia's Contact Id

  @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative @security
  Scenario: An adult cannot sign for a minor who is not theirs
    Given an Active Waiver Template "Warehouse Waiver" with Guardian Signs for Minors true
    And Mia Cole, age 15, whose Guardian is Ben Cole
    And Ana Ruiz is signed in to the portal
    When Ana signs "Warehouse Waiver" for Mia
    Then the call is refused with "PW_Error_Not_Found" with status 404, and the person stays signed in
    And Mia has no Waiver Signature

  @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative @security
  Scenario: A volunteer cannot sign for another adult
    Given an Active Waiver Template "Warehouse Waiver"
    And Ana Ruiz and Dev Shah are adults with no Guardian link between them
    And Ana is signed in to the portal
    When Ana signs "Warehouse Waiver" for Dev
    Then the call is refused with "PW_Error_Not_Found" with status 404, and the person stays signed in
    And Dev has no Waiver Signature

  @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
  Scenario: A minor cannot sign a guardian waiver for themselves
    Given Portwood Settings has Age Needing a Guardian 18
    And an Active Waiver Template "Warehouse Waiver" with Guardian Signs for Minors true
    And Mia Cole, age 15, whose Guardian is Ben Cole
    And Mia is signed in to the portal
    When Mia signs "Warehouse Waiver" for herself
    Then the call is refused with "PW_Error_Wvr_Guardian_Required"
    And Mia has no Waiver Signature

  @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
  Scenario: Sign waiver is refused: This waiver changed while you were reading it. Read the new version and sign again
    Given an Active Waiver Template "Warehouse Waiver" version 2
    And Ana Ruiz opened version 2 to sign, and was shown its Text Hash
    And an admin activated version 3 while Ana was reading
    And Ana is signed in to the portal
    When Ana signs with the Text Hash of version 2
    Then the call is refused with "PW_Error_Wvr_Text_Changed"
    And Ana has no Waiver Signature on version 2 or version 3

  @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
  Scenario: Sign waiver is refused when the text shown does not match
    Given an Active Waiver Template "Warehouse Waiver" version 2
    And Ana Ruiz is signed in to the portal
    When Ana signs version 2 with a Text Hash that is not the hash of any version
    Then the call is refused with "PW_Error_Wvr_Text_Changed"
    And Ana has no Waiver Signature

  @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
  Scenario: Sign waiver is refused: Check the box that says you agree to sign online
    Given an Active Waiver Template "Warehouse Waiver"
    And Ana Ruiz is signed in to the portal
    When Ana signs "Warehouse Waiver" with consentGiven false
    Then the call is refused with "PW_Error_Wvr_Consent_Missing"
    And Ana has no Waiver Signature

  @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
  Scenario: Sign waiver is refused when the waiver was not read to the end
    Given an Active Waiver Template "Warehouse Waiver"
    And Ana Ruiz is signed in to the portal
    When Ana signs "Warehouse Waiver" with scrolledToEnd false
    Then the call is refused with "PW_Error_Wvr_Not_Scrolled"
    And Ana has no Waiver Signature

  @card:WVR-002 @api @op:Waiver.signWaiver @guest @negative
  Scenario: Sign waiver is refused for a typed name that is too long
    Given an Active Waiver Template "Warehouse Waiver"
    And Ana Ruiz is signed in to the portal
    When Ana signs "Warehouse Waiver" with a typed name of 121 letters
    Then the call is refused with status 400
    And Ana has no Waiver Signature

  @card:WVR-002 @api @op:Waiver.listMySignedWaivers @guest
  Scenario: The signed-in volunteer's signed waivers, with PDF links
    Given Ana Ruiz signed "Warehouse Waiver" version 2 last month, with a signed PDF
    And Ben Cole signed "Warehouse Waiver" version 2 last week
    And Ana is signed in to the portal
    When Ana asks for her signed waivers
    Then the answer has 1 SignedWaiverView: "Warehouse Waiver" version 2, signed last month, status "Valid", with a signedPdf download link
    And nothing of Ben's is in the answer

  @card:WVR-002 @api @op:Waiver.signWaiver @op:Waiver.listMySignedWaivers @guest @security
  Scenario: A waiver signed through the real portal site shows in the volunteer's list
    Given a volunteer "Ava Reed" with a portal session and an Active waiver "General Volunteer Waiver"
    When Ava signs "General Volunteer Waiver" through the real portal site (the site's address and its API path)
    Then the answer is HTTP 200 with the signature, not HTTP 500
    When Ava asks for her signed waivers the same way
    Then "General Volunteer Waiver" is listed with today's date
    And the PDF link the answer gives opens for Ava through the real site, or the answer gives no link

  @card:WVR-002 @api @op:Waiver.listMySignedWaivers @guest
  Scenario: A guardian sees the waivers they signed for their minor
    Given Ben Cole signed "Warehouse Waiver" as Guardian for Mia Cole last week
    And Ben is signed in to the portal
    When Ben asks for his signed waivers
    Then the answer has a SignedWaiverView with signedByName "Ben Cole" and forContactName "Mia Cole"

  @card:WVR-002 @api @op:Waiver.listWaiversToSign @op:Waiver.signWaiver @op:Waiver.listMySignedWaivers @guest @kiosk @negative @security
  Scenario: Waiver signing refuses a missing, expired, or forged session
    Given an Active Waiver Template "Warehouse Waiver"
    And a volunteer "Ana Ruiz" with no signature
    When each of these sessions calls listWaiversToSign, signWaiver for Ana, and listMySignedWaivers:
      | session                                                      |
      | no session                                                   |
      | a blank session                                              |
      | an expired session for Ana                                   |
      | a revoked session for Ana                                    |
      | a forged session                                             |
      | a kiosk session for a retired kiosk device                   |
      | a session for Ana without the self or kiosk scope (a lead session) |
    Then every call is refused with "PW_Error_Not_Authorized" with status 401
    And no query runs after the session check
    And Ana has no Waiver Signature

  @card:WVR-002 @api @op:Waiver.listMySignedWaivers @kiosk @negative @security
  Scenario: A kiosk cannot read anyone's signed waivers
    Given the kiosk "Front Desk" is registered at the Location "Main Warehouse"
    And Ana Ruiz signed "Warehouse Waiver" last week
    When the kiosk asks for signed waivers
    Then the call is refused with "PW_Error_Not_Authorized" with status 401

  @card:WVR-002 @api @op:Waiver.recordExternalAcceptances @system
  Scenario: Record acceptances signed outside the portal (DocGen, paper), from Flow
    Given an Active Waiver Template "Warehouse Waiver" version 2 with Valid For (Months) 12
    And volunteers Ana Ruiz and Ben Cole
    When a Flow records two outside acceptances through PW_RecordSignatureAction
      """
      [ { "contactId": "{Ana Ruiz}", "templateId": "{Warehouse Waiver v2}", "signedOn": "yesterday 10:00", "signedPdfId": "{a ContentVersion}",
          "channel": "Portal", "provider": "DocGen", "providerReference": "DOCGEN-123" },
        { "contactId": "{Ben Cole}", "templateId": "{Warehouse Waiver v2}", "signedOn": "3 days ago 09:00", "channel": "Paper", "provider": "Native" } ]
      """
    Then Ana has a Valid Waiver Signature on version 2 with Signed On yesterday at 10:00, Provider "DocGen", Provider Reference "DOCGEN-123", and PDF File ID set
    And Ben has a Valid Waiver Signature on version 2 with Signed On 3 days ago and Channel "Paper"
    And each signature's Expires On is 12 months after its Signed On
    And the answer has 2 RecordResults with success true
    And a PW_Waiver_Accepted__e event is published for each

  @card:WVR-002 @api @op:Waiver.recordExternalAcceptances @system @negative
  Scenario: An outside acceptance for a missing person is refused without stopping the others
    Given an Active Waiver Template "Warehouse Waiver"
    And a volunteer "Ana Ruiz"
    When a Flow records outside acceptances for Ana and for a Contact Id that does not exist
    Then Ana has a Valid Waiver Signature
    And the answer has Ana's RecordResult with success true and the other with success false and errorKey "PW_Error_Validation"

  @card:WVR-002 @api @op:Waiver.recordExternalAcceptances @system @negative
  Scenario: Record external acceptances is refused for more than 200 rows
    Given an Active Waiver Template "Warehouse Waiver"
    And 201 volunteers
    When a Flow records 201 outside acceptances in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Waiver Signature is created

  @card:WVR-002 @api @op:Waiver.recordExternalAcceptances @system @bulk
  Scenario: Record 200 outside acceptances in one call
    Given an Active Waiver Template "Warehouse Waiver"
    And 200 volunteers
    When a Flow records 200 outside acceptances in one call
    Then 200 Valid Waiver Signatures are created
    And 200 PW_Waiver_Accepted__e events are published
    And the call stays within 3 SOQL queries, 2 DML statements, and 1500 ms of CPU

  @card:WVR-002 @api @op:Waiver.expireAcceptances @system
  Scenario: Nightly, mark acceptances past their validity as expired and email re-sign links 30 days ahead
    Given an Active Waiver Template "Warehouse Waiver" with Valid For (Months) 12
    And Ana Ruiz has a Valid signature with Expires On yesterday
    And Ben Cole has a Valid signature with Expires On exactly 30 days from today
    And Cara Diaz has a Valid signature with Expires On 6 months from today
    When the system expires acceptances as of today
    Then Ana's signature has Status "Expired"
    And Ben's and Cara's signatures still have Status "Valid"
    And a "Waiver expiring soon" email (PW_Waiver_Expiring) with a link to sign again is queued for Ben
    And no email is queued for Cara
    And the answer is 1

  @card:WVR-002 @api @op:Waiver.listWaiverRoster
  Scenario: Who must sign which waiver, for one shift
    Given a coordinator
    And a Shift "Saturday Food Sort" whose role requires the Active "Warehouse Waiver"
    And Ana Ruiz, Ben Cole, and Cara Diaz have Confirmed Assignments on it
    And Ana has a Valid signature on "Warehouse Waiver" and Ben's signature Expired last week
    When the coordinator asks for the roster of people who have not signed for that shift
      """
      { "query": { "shiftId": "{Saturday Food Sort}", "notSignedOnly": true } }
      """
    Then the answer has 2 WaiverRosterRows for "Warehouse Waiver": Ben with signed false and status "Expired", and Cara with signed false and no status
    And Ana is not in the answer
    And the same call with notSignedOnly false also answers Ana with signed true and status "Valid"

  @card:WVR-002 @api @op:Waiver.listWaiverRoster @negative
  Scenario: A waiver roster range longer than 92 days is refused
    Given a coordinator
    When the coordinator asks for the roster for a range of 120 days
    Then the call is refused with "PW_Error_Validation"

  @card:WVR-002 @api @op:Waiver.expireAcceptances @system @bulk
  Scenario: The nightly waiver expiry job handles 200 signatures in one batch
    Given 200 Valid Waiver Signatures with Expires On yesterday
      """
      Job = PW_WaiverExpiryJob (nightly 02:00, batch size 200), registered in the job catalog
      """
    When PW_WaiverExpiryJob runs one batch of 200 signatures
    Then all 200 have Status "Expired"
    And the batch stays within the budget of Waiver.expireAcceptances: 3 SOQL queries, 2 DML statements, and 8000 ms of CPU

  # ---------------------------------------------------------------------------------------------
  # WVR-003 Create a waiver (Console wizard)
  # ---------------------------------------------------------------------------------------------

  @card:WVR-003 @api @ui @op:Waiver.saveTemplateDraft @op:Waiver.activateTemplate
  Scenario: An admin activates a yearly waiver for one program
    Given an admin has the Console open on New Waiver
      """
      {{org}}/lightning/n/PW_Console#/waivers/new
      """
    And a Program "Food Rescue" with a Role "Food Sort"
    When the admin types the waiver text, picks "Food Rescue", picks "Every year", reviews it, and clicks Activate
    Then a Waiver Template exists with Status "Active", Version 1, and Valid For (Months) 12
    And the "Food Rescue" roles require it through an active Requirement of Type "Waiver"
      """
      WaiverDraft.programIds = [Food Rescue]; one PW_Requirement__c (PW_Requirement_Type__c = Waiver, PW_Waiver_Template__c = this version)
      and a PW_Role_Requirement__c for "Food Sort"
      """
    And the Waivers screen lists it as live

  @card:WVR-003 @api @ui @op:Waiver.listTemplates @op:Waiver.saveTemplateDraft @op:Waiver.activateTemplate
  Scenario: A new version keeps the old signatures for the old version
    Given an admin has the Console open on Waivers
    And an Active "Warehouse Waiver" version 1 that Ana Ruiz and Ben Cole signed
    When the admin edits the text of "Warehouse Waiver", reviews it, and clicks Activate
    Then the Waivers screen shows version 2 as live and version 1 as retired with 2 signatures
    And Ana's and Ben's signatures still point to version 1
    And the Waiver Requirement now points to version 2, with the same roles

  @card:WVR-003 @api @ui @op:Waiver.activateTemplate @negative
  Scenario: A waiver with no text cannot be activated
    Given an admin has the Console open on New Waiver
    When the admin leaves the text empty and tries to move on
    Then the step shows the message for "PW_Error_Wvr_Empty_Body"
    And no Waiver Template becomes "Active"

  @card:WVR-003 @api @ui @op:Waiver.saveTemplateDraft @negative
  Scenario: A waiver with no name says what to fix
    Given an admin has the Console open on New Waiver
    When the admin types the text, leaves the name blank, and clicks Activate on the review step
    Then the step shows the message for "PW_Error_Validation"

  @card:WVR-003 @api @ui @op:Waiver.saveTemplateDraft
  Scenario: The waiver wizard reaches Activate with only the required answers
    Given an admin has the Console open on New Waiver
    When the admin gives only the required answers and presses only the blue button on every step
    Then the wizard reaches the review step and Activate
    And Waiver.saveTemplateDraft was called with the answers

  @card:WVR-003 @api @ui @op:Waiver.saveTemplateDraft @op:Setup.saveWizardDraft
  Scenario: Stop saves the waiver draft and the wizard opens where it stopped
    Given an admin has the Console open on New Waiver
    And the admin has typed the waiver text
    When the admin clicks Stop
    Then a draft Waiver Template is saved with the text
    And a Wizard Draft for the waiver wizard records the step through Setup.saveWizardDraft
    And reopening the wizard from Home starts on the step after the text, with the text filled in
    And Back on every step is a plain link, not a button

  @card:WVR-003 @ui @op:Waiver.listTemplates @bulk
  Scenario: A list of 200 waiver versions stays usable
    Given an admin has the Console open on Waivers
    And the org has 200 Waiver Template versions
    When the Waivers screen loads
    Then the list shows them a page at a time, sorted by name and version
    And the admin can reach every page and every row with the keyboard alone

  @card:WVR-003 @ui @a11y
  Scenario: The waiver wizard works with the keyboard alone
    Given an admin has the Console open on New Waiver
    When the admin finishes the wizard using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations on any step

  # ---------------------------------------------------------------------------------------------
  # WVR-004 See who signed a waiver (Console screen)
  # ---------------------------------------------------------------------------------------------

  @card:WVR-004 @api @ui @op:Waiver.listWaiverRoster
  Scenario: A coordinator sees who has not signed for Saturday
    Given a coordinator has the Console open on Waivers, Signed
      """
      {{org}}/lightning/n/PW_Console#/waivers/signed
      """
    And a Saturday Shift "Saturday Food Sort" whose role requires the Active "Warehouse Waiver"
    And Ana Ruiz, Ben Cole, and Cara Diaz have Confirmed Assignments on it
    And only Ana has a Valid signature on "Warehouse Waiver"
    When the coordinator filters to Saturday's shift and Not signed
    Then the list shows Ben and Cara as not signed
    And Ana is not in the list

  @card:WVR-004 @api @ui @op:Waiver.sendWaiverRequests
  Scenario: A coordinator sends a reminder to everyone who has not signed
    Given a coordinator has the Console open on Waivers, Signed, filtered to Not signed for "Warehouse Waiver"
    And Ben Cole, Cara Diaz, and Dev Shah are in the list
    When the coordinator checks all three and clicks Send request
    Then the screen says 3 requests were sent
    And a "Please sign your waiver" email (PW_Waiver_Request) is queued for Ben, Cara, and Dev

  @card:WVR-004 @api @ui @op:Waiver.listSignedWaivers
  Scenario: An expired signature shows as expired
    Given a coordinator has the Console open on Waivers, Signed
    And Ana Ruiz's signature on "Warehouse Waiver" has Status "Expired"
    When the coordinator looks up Ana
    Then Ana's row shows "Expired" in words and with an icon, not by color alone
    And the row offers Send request

  @card:WVR-004 @api @ui @op:Waiver.sendWaiverRequests @negative
  Scenario: Sending a request for a waiver that is not live says what to do
    Given a coordinator has the Console open on Waivers, Signed
    And a draft Waiver Template "Kitchen Waiver"
    When the coordinator sends a request for "Kitchen Waiver" to Ben Cole
    Then the step shows the message for "PW_Error_Wvr_Not_Active"
    And no email is queued

  @card:WVR-004 @api @ui @op:Waiver.sendWaiverRequests @negative
  Scenario: Sending to more than 200 people at once says to pick fewer
    Given a coordinator has the Console open on Waivers, Signed, filtered to Not signed
    And 201 people are in the list
    When the coordinator selects all 201 and clicks Send request
    Then the step shows the message for "PW_Error_Too_Many"
    And no email is queued

  @card:WVR-004 @ui @op:Waiver.listSignedWaivers @bulk
  Scenario: A list of 200 signed waivers stays usable
    Given a coordinator has the Console open on Waivers, Signed
    And 200 people have signed "Warehouse Waiver"
    When the Signed tab loads
    Then the list shows them a page at a time, sorted by Signed On, newest first
    And the coordinator can reach every page and every row with the keyboard alone

  @card:WVR-004 @ui @a11y
  Scenario: The signed waivers screen works with the keyboard alone
    Given a coordinator has the Console open on Waivers, Signed
    When the coordinator filters, checks people, and sends a request using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # WVR-005 Sign a waiver (portal page)
  # ---------------------------------------------------------------------------------------------

  @card:WVR-005 @api @ui @op:Waiver.listWaiversToSign @op:Waiver.signWaiver @guest
  Scenario: A volunteer signs a waiver by typing their name
    Given an Active "Warehouse Waiver" that Ana Ruiz must sign for her Saturday shift
    And Ana is signed in to the portal
    And Ana has Waivers open
      """
      {{site}}/#/waivers
      """
    When Ana opens "Warehouse Waiver", reads to the end, checks that she agrees to sign online, types "Ana Ruiz", draws her mark, and taps Sign
    Then the page says the waiver is signed, with a link to the signed PDF
    And "Warehouse Waiver" leaves her Waivers to sign list
    And Ana has a Valid Waiver Signature with Signed Name "Ana Ruiz" and Channel "Portal"

  @card:WVR-005 @api @ui @op:Waiver.listWaiversToSign @op:Waiver.signWaiver @guest
  Scenario: A minor waiver asks for a parent
    Given an Active "Warehouse Waiver" with Guardian Signs for Minors true
    And Mia Cole, age 15, whose Guardian is Ben Cole, must sign it
    And Ben is signed in to the portal
    When Ben opens Waivers
    Then he sees "Warehouse Waiver" for Mia, marked as needing a parent or guardian to sign
    And signing it asks for the parent's own name, not Mia's

  @card:WVR-005 @api @ui @op:Waiver.signWaiver @guest @negative
  Scenario: A minor who opens a guardian waiver is told a parent must sign
    Given an Active "Warehouse Waiver" with Guardian Signs for Minors true
    And Mia Cole, age 15, is signed in to the portal
    When Mia opens "Warehouse Waiver" and taps Sign
    Then the step shows the message for "PW_Error_Wvr_Guardian_Required"
    And Mia has no Waiver Signature

  @card:WVR-005 @api @ui @op:Waiver.listMySignedWaivers @guest
  Scenario: A signed waiver shows with its date
    Given Ana Ruiz signed "Warehouse Waiver" version 2 on the 3rd of last month
    And Ana is signed in to the portal
    When Ana opens Waivers and clicks Signed
    Then she sees "Warehouse Waiver" with the date she signed it and when it expires
    And a Download link opens the signed PDF

  @card:WVR-005 @api @ui @op:Waiver.signWaiver @guest @negative
  Scenario: Signing without the consent box says what to fix
    Given Ana Ruiz is signed in to the portal with "Warehouse Waiver" to sign
    When Ana reads to the end, types her name, leaves the agree box empty, and taps Sign
    Then the step shows the message for "PW_Error_Wvr_Consent_Missing"
    And Ana has no Waiver Signature

  @card:WVR-005 @api @ui @op:Waiver.signWaiver @guest @negative
  Scenario: Signing before reading to the end says what to fix
    Given Ana Ruiz is signed in to the portal with "Warehouse Waiver" to sign
    When Ana taps Sign without scrolling to the end of the text
    Then the step shows the message for "PW_Error_Wvr_Not_Scrolled"
    And Ana has no Waiver Signature

  @card:WVR-005 @api @ui @op:Waiver.listWaiversToSign @op:Waiver.signWaiver @guest @negative
  Scenario: A waiver that changed while reading shows the new text
    Given Ana Ruiz is signed in to the portal with "Warehouse Waiver" version 2 open to sign
    And an admin activates version 3 while Ana is reading
    When Ana taps Sign
    Then the step shows the message for "PW_Error_Wvr_Text_Changed"
    And the page shows the version 3 text to read and sign

  @card:WVR-005 @ui @guest @security
  Scenario: Waivers sends a signed-out visitor to Sign in
    Given nobody is signed in to the portal
    When a visitor opens Waivers
    Then the portal shows Sign in
    And no signed-in operation is called

  @card:WVR-005 @ui @op:Waiver.listWaiversToSign @guest @negative @security
  Scenario: An expired session on Waivers goes back to Sign in
    Given Ana Ruiz is signed in to the portal
    And Ana's session expires while Waivers is open
    When Ana reloads Waivers
    Then listWaiversToSign answers status 401
    And the portal clears the stored session and shows the message for "PW_Error_Not_Authorized" with Sign in
    And the session key never appears in the page address, in the browser history, or in a log line

  @card:WVR-005 @ui @op:Waiver.listWaiversToSign @guest @bulk
  Scenario: A list of 200 waivers to sign stays usable
    Given a group leader with 200 waivers to sign for the people they sign for
    And the group leader is signed in to the portal
    When the group leader opens Waivers
    Then the list shows them a page at a time, sorted by name
    And every page and row can be reached with the keyboard alone

  @card:WVR-005 @ui @guest @a11y
  Scenario: Signing a waiver works on a phone, zoomed in, and with the keyboard alone
    Given Ana Ruiz is signed in to the portal with "Warehouse Waiver" to sign
    When Ana signs it at 320 pixels wide, and again with the browser zoomed to 200%, using only the keyboard
    Then nothing is cut off and nothing scrolls sideways
    And she can sign by typing her name without drawing a mark with a mouse
    And every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # WVR-006 Report on waivers, training, and checks (reports and dashboard)
  # ---------------------------------------------------------------------------------------------

  @card:WVR-006 @api @ui
  Scenario: Waivers expiring in 30 days are listed
    Given a coordinator
    And Ana Ruiz has a Valid signature on "Warehouse Waiver" with Expires On 10 days from today
    And Ben Cole has a Valid signature with Expires On 45 days from today
    And Cara Diaz has a signature that already expired last week
    When the coordinator opens the "Waivers Expiring in 30 Days" report in the Portwood compliance folder
      """
      Folder PW_Compliance_Reports; report type PW_Waiver_Acceptances; {{org}}/lightning/o/Report/home
      """
    Then the report lists Ana with "Warehouse Waiver" and her Expires On date
    And Ben and Cara are not listed
    And the Portwood Compliance dashboard's waivers-expiring count is 1

  @card:WVR-006 @api @ui
  Scenario: Training due this month shows
    Given a coordinator
    And Ana Ruiz has a Course Enrollment in "Food Safety" with Status "Passed" and Expires On the 20th of this month
    And Ben Cole has a Course Enrollment in "Food Safety" that expires next year
    And Cara Diaz has a Course Enrollment in "Forklift Basics" with Status "Enrolled" and not yet completed
      """
      PW_Course_Enrollment__c (PW_Status__c, PW_Expires_On__c); report type PW_Course_Enrollments
      """
    When the coordinator opens the "Training Due This Month" report
    Then the report lists Ana for "Food Safety" and Cara for "Forklift Basics"
    And Ben is not listed

  @card:WVR-006 @api @ui
  Scenario: Background checks to review show for the safety officer
    Given a safety officer
      """
      User with PW_Safety_Officer
      """
    And Ana Ruiz has a Background Check with Status "Needs Review"
    And Ben Cole has a Background Check with Status "Clear"
    When the safety officer opens the "Background Checks to Review" report
      """
      PW_Background_Check__c (PW_Status__c = Needs Review); report type PW_Background_Checks
      """
    Then the report lists Ana's check with Status "Needs Review"
    And Ben's check is not listed
    And the Portwood Compliance dashboard shows 1 check to review, as a count with no names

  @card:WVR-006 @api @ui @negative @security
  Scenario: A user without a Portwood permission set cannot open the compliance reports
    Given a user with no Portwood permission set
    When that user opens the Portwood compliance report folder
    Then the folder and its reports are not shown to them
    And the Portwood Compliance dashboard shows no names or record details

  @card:WVR-006 @api @ui @negative @security
  Scenario: A chapter coordinator sees no background check fields in the compliance reports
    Given a chapter coordinator
      """
      User with PW_Chapter_Coordinator (no waiver or background check access)
      """
    When the chapter coordinator opens "Background Checks to Review"
    Then the report shows no background check rows or result fields
    And no report in the folder fails because a permission set hides one of its fields

  @card:WVR-006 @api @ui @bulk
  Scenario: The compliance reports run on 2,000 records
    Given a coordinator
    And 2,000 Waiver Signatures, 2,000 Course Enrollments, and 2,000 Background Checks
    When the coordinator runs each report in the Portwood compliance folder
    Then every report runs inside the standard report limits
    And each dashboard component shows the same number as its source report

  # ---------------------------------------------------------------------------------------------
  # WVR-008 Compliance report folders are for staff only
  # ---------------------------------------------------------------------------------------------

  @card:WVR-008 @api
  Scenario: Only staff can open the compliance reports
    Given a coordinator "Kim Diaz" in PW_All_Staff and a user "Una Unlisted" with no Portwood permission set group
    When each looks for the Compliance report and dashboard folders
    Then "Kim Diaz" can open both folders and run the reports, but not change the folders
    And "Una Unlisted" sees neither folder

  @card:WVR-009 @api @op:Waiver.listSignedWaivers
  Scenario: A coordinator opens a signed waiver's PDF
    Given "Ava Reed" signed the waiver "Food Bank Release" on the portal
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    When "Casey Coordinator" calls Waiver.listSignedWaivers for "Ava Reed" and opens the PDF link
    Then the signed PDF downloads, and its name comes from a user-mode read

  @card:WVR-009 @api @negative @security
  Scenario: Someone who cannot read the acceptance cannot open its PDF
    Given "Ava Reed" signed the waiver "Food Bank Release" on the portal
    And a staff user "Erin Events" with the "Portwood Event Staff" permission set group, who cannot read Waiver Acceptances
    When "Erin Events" asks for the signed PDF's file through the API
    Then the file is not found for that user

  @card:WVR-010 @api @op:Waiver.signWaiver @security
  Scenario: A volunteer signs the background check form for one check
    Given the Active waiver "Background Check Authorization" has Series Code "background-check-authorization", the Background Check Form setting
    And "Cy Lane" has a Background Check "BC-5" for package "Driving Record" with Status "Consent Needed"
    And "Cy Lane" is signed in to the portal
    When Cy calls Waiver.listWaiversToSign
    Then the answer has "Background Check Authorization" with backgroundCheckId "BC-5" and checkPackage "Driving Record"
    When Cy calls Waiver.signWaiver for it with backgroundCheckId "BC-5", her typed name, and the box checked
    Then a Waiver Signature is saved for Cy, and "BC-5" has it as its Authorization Form, with Authorized On now
    And "BC-5" is no longer in Cy's waivers to sign

  @card:WVR-010 @api @op:Waiver.signWaiver @negative @security
  Scenario: Signing the form for someone else's check is refused
    Given the Active Background Check Form waiver
    And "Ben Ortiz" has a Background Check "BC-7" with Status "Consent Needed"
    And "Cy Lane" is signed in to the portal
    When Cy calls Waiver.signWaiver for the form with backgroundCheckId "BC-7"
    Then the call fails with "PW_Error_Not_Found"
    And no Waiver Signature is saved, and "BC-7" has no Authorization Form

  @card:WVR-011 @ui
  Scenario: A volunteer signs the background check form from the consent email
    Given "Cy Lane" has a Background Check for package "Driving Record" with Status "Consent Needed", and got the consent email (PW_Check_Consent_Request)
    When Cy opens its link and signs in
    Then the Waivers page lists "Background check form: Driving Record"
    When she reads it, types her name, and taps Sign
    Then the page says it is signed, and the check has its Authorization Form
