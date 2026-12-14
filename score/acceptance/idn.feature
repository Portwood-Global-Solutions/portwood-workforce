@module:idn
Feature: Portal identity
  How volunteers sign in to the portal without a password: they ask for an email with a one-time
  link and an 8-digit code, trade either one for a session on their device, see and sign out their
  devices, and keep their own contact details up to date. Staff can sign a person out everywhere
  and, in large org mode, make Experience Cloud users. The org stores only digests of every link,
  code, and session key, and the answer to "send me a link" is the same for every email.

  # ---------------------------------------------------------------------------
  # IDN-001: sign in, sign out, who am I, and sessions
  # ---------------------------------------------------------------------------

  @card:IDN-001 @api @op:PortalIdentity.requestSignIn @public
  Scenario: Email a one-time link and 8-digit code; identical answer and timing for every email; rate-limited by email and IP
    Given an Active volunteer "Ana Ruiz" with Email "ana.ruiz@example.org"
    And Portwood Settings has Magic Link Minutes 15
      """
      Settings = PW_Settings__mdt, record Default
        PW_Link_Minutes__c = 15
      Login Challenge = PW_Login_Challenge__c
        PW_Contact__c, PW_Email_Digest__c, PW_Otp_Digest__c, PW_Link_Digest__c,
        PW_Expires_At__c, PW_Attempts__c, PW_Consumed__c
      """
    When someone with no session asks for a sign-in email for "ana.ruiz@example.org"
    Then the answer has status 200 with a messageKey and codeLength 8
    And a Login Challenge exists for Ana with Expires At 15 minutes from now, Wrong Tries 0, and Used false
    And its Email Digest, Code Digest, and Link Digest are 64-character SHA-256 hex digests
    And a PW_Login_Link email is queued for Ana through PW_MagicLinkEmailJob with an 8-digit code and a link whose key comes after "#"
    And no field on the Login Challenge holds the plain code or the plain link key
    And the call stays within 4 SOQL queries and 6 DML statements

  @card:IDN-001 @api @op:PortalIdentity.requestSignIn @public @security
  Scenario: A known and an unknown email get the same answer in the same time
    Given an Active volunteer "Ana Ruiz" with Email "ana.ruiz@example.org"
    And no Contact has the Email "nobody.here@example.org"
    When someone with no session asks for a sign-in email for each address, 20 times each from different IP addresses
    Then every answer has the same HTTP status, the same JSON body, and the same headers apart from the date
    And the median time of the two sets of answers differs by less than 150 milliseconds
    And both kinds of request wrote one Login Challenge and queued one Queueable; the unknown email's challenge has no Person
    And no email is queued for "nobody.here@example.org"

  @card:IDN-001 @api @op:PortalIdentity.exchangeCode @public @negative @security
  Scenario: A challenge made for an unknown email can never become a session
    Given no Contact has the Email "nobody.here@example.org"
    And someone with no session asked for a sign-in email for "nobody.here@example.org"
    When someone trades email "nobody.here@example.org" with any 8-digit code
    Then the call is refused with "PW_Error_Idn_Code_Wrong" and status 400
    And no Portal Session is created

  @card:IDN-001 @api @op:PortalIdentity.requestSignIn @public @negative @security
  Scenario: Sign-in requests past the limit for one email are refused
    Given an Active volunteer "Ana Ruiz" with Email "ana.ruiz@example.org"
    And 5 sign-in requests for "ana.ruiz@example.org" were made in the last 15 minutes from 5 different IP addresses
    When someone with no session asks for a sixth sign-in email for "ana.ruiz@example.org"
    Then the call is refused with "PW_Error_Rate_Limited" and status 429
    And no new Login Challenge is created and no email is queued
    And the same happens to an eleventh request in one day, however far apart the ten before it were
    And each Rate Limit Bucket for that email has a Key Digest that is a SHA-256 hex digest, never the email itself
      """
      Rate Limit Bucket = PW_Rate_Limit_Bucket__c (PW_Bucket_Digest__c, PW_Window_Start__c, PW_Count__c)
      """

  @card:IDN-001 @api @op:PortalIdentity.requestSignIn @public @negative @security
  Scenario: Sign-in requests past the limit for one IP address are refused
    Given 30 sign-in requests for 30 different emails were made in the last 15 minutes from the IP address "203.0.113.7"
    When someone with no session at "203.0.113.7" asks for a sign-in email for "new.person@example.org"
    Then the call is refused with "PW_Error_Rate_Limited" and status 429
    And no Login Challenge is created

  @card:IDN-001 @api @op:PortalIdentity.requestSignIn @public @negative
  Scenario: A sign-in request with a badly formed email is refused
    When someone with no session asks for a sign-in email for "not-an-email"
    Then the call is refused with "PW_Error_Validation" and status 400
    And no Login Challenge is created and no email is queued

  @card:IDN-001 @api @op:PortalIdentity.requestSignIn @public @security
  Scenario: A return path outside the portal is dropped
    Given an Active volunteer "Ana Ruiz" with Email "ana.ruiz@example.org"
    When someone with no session asks for a sign-in email for Ana with returnPath "https://evil.example.com/steal"
    Then the answer has status 200
    And the link in the queued email carries no return path

  @card:IDN-001 @api @op:PortalIdentity.exchangeLink @public
  Scenario: Trade the emailed link for a 30-day session on this device
    Given an Active volunteer "Ana Ruiz" with First Name "Ana"
    And Portwood Settings has Portal Sign-In Days 30
    And Ana has an unused Login Challenge made 2 minutes ago whose Link Digest is the SHA-256 digest of the link key "k1"
    When someone with no session trades the link key "k1" with deviceLabel "Ana's phone"
    Then the answer has a sessionKey, expiresAt 30 days from now, and firstName "Ana"
    And a Portal Session exists for Ana with Sign-In Type "Magic Link", Device "Ana's phone", Revoked false, and Expires At 30 days from now
      """
      Portal Session = PW_Portal_Session__c
        PW_Contact__c, PW_Session_Digest__c, PW_Expires_At__c, PW_Revoked__c,
        PW_Device_Label__c, PW_Last_Used_At__c, PW_Mode__c
      """
    And its Session Key Digest equals the SHA-256 hex digest of the returned sessionKey
    And no field on any record holds the plain sessionKey
    And the Login Challenge now has Used true
    And the call stays within 4 SOQL queries and 3 DML statements

  @card:IDN-001 @api @op:PortalIdentity.exchangeLink @op:PortalIdentity.exchangeCode @public @negative
  Scenario: A blank or badly formed link key, email, code, or device label is refused
    When someone with no session trades a blank link key, then a link key 65 characters long, then a code "48a9" for "ana.ruiz@example.org", then a deviceLabel 81 characters long
    Then each call is refused with "PW_Error_Validation" and status 400
    And no Login Challenge changes and no Portal Session is created

  @card:IDN-001 @api @op:PortalIdentity.exchangeLink @public @negative @security
  Scenario: Exchange link is refused: This sign-in link has expired or was used. Ask for a new one
    Given Portwood Settings has Magic Link Minutes 15
    And Ana has a Login Challenge for the link key "old" that expired 1 minute ago
    And Ana has a Login Challenge for the link key "used" with Used true
    When someone with no session trades the link key "old", then the link key "used", then the link key "never-issued"
    Then each call is refused with "PW_Error_Idn_Link_Expired" and status 400, with the same body
    And no Portal Session is created

  @card:IDN-001 @api @op:PortalIdentity.exchangeLink @public @security
  Scenario: A sign-in link works only once
    Given Ana has an unused Login Challenge for the link key "k1"
    And someone has already traded "k1" for a session
    When someone with no session trades "k1" again with deviceLabel "Another laptop"
    Then the call is refused with "PW_Error_Idn_Link_Expired"
    And Ana still has exactly one Portal Session

  @card:IDN-001 @api @op:PortalIdentity.exchangeLink @public @negative @security
  Scenario: Link trades past the limit for one IP address are refused
    Given 30 link trades with wrong keys were made in the last 15 minutes from the IP address "203.0.113.9"
    When someone with no session at "203.0.113.9" trades another link key
    Then the call is refused with "PW_Error_Rate_Limited" and status 429

  @card:IDN-001 @api @op:PortalIdentity.exchangeCode @public
  Scenario: Trade the email and 8-digit code for a session; attempts are counted and limited
    Given an Active volunteer "Ana Ruiz" with Email "ana.ruiz@example.org"
    And Portwood Settings has Max Code Tries 5
    And Ana has an unused Login Challenge made 1 minute ago for the code "482913" with Wrong Tries 2
    When someone with no session trades email "ana.ruiz@example.org" and code "482913" with deviceLabel "Library computer"
    Then the answer has a sessionKey and expiresAt 30 days from now
    And a Portal Session exists for Ana with Sign-In Type "Magic Link" and Device "Library computer"
    And the Login Challenge now has Used true
    And the call stays within 4 SOQL queries and 3 DML statements

  @card:IDN-001 @api @op:PortalIdentity.exchangeCode @public @negative @security
  Scenario: Exchange code is refused: That code didn't work. Check the email and try again
    Given an Active volunteer "Ana Ruiz" with Email "ana.ruiz@example.org"
    And Ana has an unused Login Challenge for the code "482913" with Wrong Tries 0
    When someone with no session trades email "ana.ruiz@example.org" and code "000000"
    Then the call is refused with "PW_Error_Idn_Code_Wrong" and status 400
    And the Login Challenge now has Wrong Tries 1 and Used false
    And no Portal Session is created

  @card:IDN-001 @api @op:PortalIdentity.exchangeCode @public @negative @security
  Scenario: The sixth wrong code uses up the challenge even when the right code follows
    Given Portwood Settings has Max Code Tries 5
    And Ana has an unused Login Challenge for the code "482913" with Wrong Tries 5
    When someone with no session trades email "ana.ruiz@example.org" and the right code "482913"
    Then the call is refused with "PW_Error_Idn_Link_Expired"
    And no Portal Session is created

  @card:IDN-001 @api @op:PortalIdentity.exchangeCode @public @negative @security
  Scenario: A code for an unknown email gets the same refusal as a wrong code
    Given no Contact has the Email "nobody.here@example.org"
    When someone with no session trades email "nobody.here@example.org" and code "123456"
    Then the call is refused with "PW_Error_Idn_Code_Wrong" and status 400, with the same body a wrong code for a known email gets

  @card:IDN-001 @api @op:PortalIdentity.signOut @guest @lead
  Scenario: End this device's session
    Given Ana is signed in to the portal on "Ana's phone" and on "Ana's laptop"
    When Ana signs out on "Ana's phone"
    Then the answer has accepted true
    And the "Ana's phone" Portal Session has Revoked true
    And the "Ana's laptop" Portal Session still has Revoked false
    And the next call with the phone's session key is refused with "PW_Error_Not_Authorized" and status 401

  @card:IDN-001 @api @op:PortalIdentity.whoAmI @guest @lead
  Scenario: Who this session belongs to
    Given an Active volunteer "Lee Park" with Email "lee.park@example.org", Lead Volunteer true, Manages Household true, Is Minor false, and Preferred Language "es"
      """
      Contact: PW_Is_Lead__c = true, PW_Manages_Household__c = true,
               PW_Is_Minor__c = false, PW_Preferred_Language__c = es
      """
    And Lee leads the Volunteer Group "Park Family Crew"
    And Lee is signed in with lead tools
    When Lee's portal asks who is signed in
    Then the answer has firstName "Lee", lastName "Park", email "lee.park@example.org", lead true, groupLeader true, householdManager true, preferredLanguage "es", and minor false
    And the answer has no Contact Id, birthdate, or session digest
    And the call stays within 3 SOQL queries and 0 DML statements

  @card:IDN-001 @api @op:PortalIdentity.listMySessions @guest
  Scenario: The signed-in volunteer's devices
    Given Ana has a live Portal Session on "Ana's phone" used 5 minutes ago and one on "Ana's laptop" used 3 days ago
    And Ana has a revoked session on "Old tablet" and a session on "Work PC" that expired yesterday
    And another volunteer "Ben Cole" has a live session on "Ben's phone"
    And Ana is signed in on "Ana's phone"
    When Ana opens the list of her devices
    Then the answer lists exactly "Ana's phone" and "Ana's laptop", newest use first
    And "Ana's phone" has current true and "Ana's laptop" has current false
    And no line carries a session key or a digest

  @card:IDN-001 @api @op:PortalIdentity.revokeMySession @guest
  Scenario: Sign out one of the signed-in volunteer's devices
    Given Ana is signed in on "Ana's phone" and also has a live session on "Ana's laptop"
    When Ana signs out "Ana's laptop" from her phone
    Then the "Ana's laptop" Portal Session has Revoked true
    And the answer lists only "Ana's phone", with current true
    And the call stays within 2 SOQL queries and 1 DML statement

  @card:IDN-001 @api @op:PortalIdentity.revokeMySession @guest @negative @security
  Scenario: A volunteer cannot sign out another volunteer's device
    Given Ana is signed in on "Ana's phone"
    And another volunteer "Ben Cole" has a live session on "Ben's phone"
    When Ana asks to sign out the session Id of "Ben's phone"
    Then the call is refused with "PW_Error_Not_Found" and Ana stays signed in
    And "Ben's phone" still has Revoked false

  @card:IDN-001 @api @op:PortalIdentity.revokeMySession @guest @negative
  Scenario: Signing out a device that is gone is refused
    Given Ana is signed in on "Ana's phone"
    And a Portal Session Id that was deleted
    When Ana asks to sign out that session Id
    Then the call is refused with "PW_Error_Not_Found"

  @card:IDN-001 @api @op:PortalIdentity.issueWelcomeLinks @system
  Scenario: Make one-time welcome links for newly approved volunteers
    Given Active volunteers "Ana Ruiz" and "Ben Cole" with emails, and a volunteer "Cy Long" with no email
    And Portwood Settings has Welcome Link Days 7, the default
    When the system asks for welcome links for Ana, Ben, and Cy
    Then the answer has 2 rows, for Ana and Ben, each with a loginLink whose key comes after "#" and expiresAt 7 days from now
    And Ana and Ben each have a Login Challenge whose Link Digest is the SHA-256 digest of their link key, and no field holds the plain key
    And Cy is not in the answer and has no Login Challenge
    And trading Ana's link key once gives a session, and trading it again is refused with "PW_Error_Idn_Link_Expired"
    And the call stays within 2 SOQL queries and 1 DML statement

  @card:IDN-001 @api @op:PortalIdentity.issueWelcomeLinks @system @bulk
  Scenario: Make welcome links for 200 people in one call
    Given 200 Active volunteers with emails
    When the system asks for welcome links for all 200
    Then the answer has 200 rows and 200 Login Challenges exist
    And the call stays within 2 SOQL queries, 1 DML statement, and 2000 ms of CPU

  @card:IDN-001 @api @op:PortalIdentity.issueWelcomeLinks @system @negative
  Scenario: Welcome links for more than 200 people at once are refused
    Given 201 Active volunteers with emails
    When the system asks for welcome links for all 201
    Then the call is refused with "PW_Error_Too_Many"
    And no Login Challenge is created

  @card:IDN-001 @api @op:PortalIdentity.revokeSessions
  Scenario: Staff sign volunteers out of every device
    Given a coordinator
    And Ana has live sessions on "Ana's phone" and "Ana's laptop" and a revoked session on "Old tablet"
    And Ben has a live session on "Ben's phone"
    And another volunteer "Cara Diaz" has a live session on "Cara's phone"
    When the coordinator signs Ana and Ben out of every device
    Then the answer is 3
    And every Portal Session for Ana and Ben has Revoked true
    And Cara's session still has Revoked false

  @card:IDN-001 @api @op:PortalIdentity.revokeSessions @bulk
  Scenario: Staff sign 200 volunteers out of every device at once
    Given a coordinator
    And 200 volunteers, each with 2 live Portal Sessions
    When the coordinator signs all 200 out of every device in one call
    Then the answer is 400
    And all 400 Portal Sessions have Revoked true
    And the call stays within 1 SOQL query, 1 DML statement, and 800 ms of CPU

  @card:IDN-001 @api @op:PortalIdentity.revokeSessions @negative
  Scenario: Signing out more than 200 volunteers at once is refused
    Given a coordinator
    And 201 volunteers with live sessions
    When the coordinator signs all 201 out of every device in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Portal Session changes

  @card:IDN-001 @api @op:PortalIdentity.revokeSessions @negative @security
  Scenario: A user without a Portwood permission set cannot sign volunteers out
    Given a user with no Portwood permission set
    And Ana has a live session on "Ana's phone"
    When that user asks to sign Ana out of every device
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And Ana's session still has Revoked false

  @card:IDN-001 @api @op:PortalIdentity.signOut @op:PortalIdentity.whoAmI @op:PortalIdentity.listMySessions @op:PortalIdentity.revokeMySession @guest @lead @negative @security
  Scenario: PortalIdentity sign in refuses a missing, expired, or forged session
    Given Ana has a live Portal Session on "Ana's phone"
    And these sessions:
      | session                                  | how it is made                                                  |
      | no session                               | the session field is left out of the POST body                  |
      | a blank session                          | the session field is ""                                         |
      | an expired session                       | a Portal Session for Ana with Expires At 1 minute ago            |
      | a revoked session                        | a Portal Session for Ana with Revoked true                       |
      | a forged session                         | 64 random hex characters no Portal Session digest matches       |
      | a near-miss session                      | Ana's real key with its last character changed                  |
      | a session without the self scope         | a live Portal Session with Sign-In Type "Kiosk"                 |
    When each of these sessions calls whoAmI, signOut, listMySessions, and revokeMySession
    Then every call is refused with "PW_Error_Not_Authorized" and status 401, with the same body
    And the PortalIdentity service is never called and no record changes
    And the near-miss key is refused in the same way and time as the forged key

  # ---------------------------------------------------------------------------
  # IDN-002: my profile, referrals, and portal users
  # ---------------------------------------------------------------------------

  @card:IDN-002 @api @op:PortalIdentity.getMyProfile @guest
  Scenario: The signed-in volunteer's contact details
    Given an Active volunteer "Ana Ruiz" with Email "ana.ruiz@example.org", Phone "555-0100", Mailing City "Springfield", Emergency Contact Name "Rosa Ruiz", Birthdate 1990-04-02, and Preferred Language "en_US"
    And Ana is signed in to the portal
    When Ana opens her profile
    Then the answer has firstName "Ana", lastName "Ruiz", email "ana.ruiz@example.org", phone "555-0100", mailingCity "Springfield", emergencyContactName "Rosa Ruiz", and preferredLanguage "en_US"
    And the answer has no birthdate, Contact Id, or any field outside MyProfile
    And the call stays within 1 SOQL query and 0 DML statements

  @card:IDN-002 @api @op:PortalIdentity.saveMyProfile @guest
  Scenario: Save the signed-in volunteer's contact details; a new email must not belong to someone else
    Given Ana is signed in to the portal with Email "ana.ruiz@example.org"
    When Ana saves her profile with the same email, phone "555-0199", and emergencyContactPhone "555-0142"
    Then Ana's Contact has Phone "555-0199" and Emergency Contact Phone "555-0142"
      """
      Contact: Phone, PW_Emergency_Contact_Phone__c
      """
    And the answer shows the saved values, with no messageKey and no pendingEmail
    And the call stays within 2 SOQL queries and 1 DML statement

  @card:IDN-002 @api @op:PortalIdentity.saveMyProfile @guest @negative
  Scenario: Save my profile is refused: Another volunteer already uses that email. Ask a coordinator for help
    Given Ana is signed in to the portal with Email "ana.ruiz@example.org"
    And another volunteer "Ben Cole" has Email "ben.cole@example.org"
    When Ana saves her profile with email "ben.cole@example.org"
    Then the call is refused with "PW_Error_Idn_Email_Taken" and status 400
    And Ana's Email is still "ana.ruiz@example.org"
    And Ben's Contact is unchanged

  @card:IDN-002 @api @op:PortalIdentity.saveMyProfile @guest @negative
  Scenario: A profile with a blank last name is refused
    Given Ana is signed in to the portal
    When Ana saves her profile with lastName ""
    Then the call is refused with "PW_Error_Validation" and status 400
    And Ana's Contact is unchanged

  @card:IDN-002 @api @op:PortalIdentity.saveMyProfile @guest @negative @security
  Scenario: A profile save that names another person's Id changes nothing
    Given Ana is signed in to the portal
    And another volunteer "Ben Cole" with Phone "555-0300"
    When Ana saves her profile with an extra field contactId set to Ben's Contact Id and phone "555-0999"
    Then the call is refused with "PW_Error_Validation" and status 400
    And Ben's Phone is still "555-0300" and Ana's Contact is unchanged

  @card:IDN-002 @api @op:PortalIdentity.referFriend @guest
  Scenario: Send a friend an invitation to volunteer; rate-limited
    Given Ana is signed in to the portal
    When Ana refers friendName "Dev Shah" with friendEmail "dev.shah@example.org" and note "Come sort food with me"
    Then the answer has accepted true
    And one PW_Friend_Invite email is queued to "dev.shah@example.org" naming Ana as the friend who sent it
      """
      Message = PW_Message__c: PW_Email_Address__c = dev.shah@example.org,
        PW_Status__c = Queued, PW_Channel__c = Email
      """
    And the call stays within 4 SOQL queries and 2 DML statements

  @card:IDN-002 @api @op:PortalIdentity.referFriend @guest @security
  Scenario: A referral to someone who already volunteers gets the same answer
    Given Ana is signed in to the portal
    And another volunteer "Ben Cole" has Email "ben.cole@example.org"
    When Ana refers friendName "Ben" with friendEmail "ben.cole@example.org"
    Then the answer has accepted true and the same messageKey a new friend's referral gets

  @card:IDN-002 @api @op:PortalIdentity.referFriend @guest @negative @security
  Scenario: Referrals past the limit are refused
    Given Ana is signed in to the portal
    And Portwood Settings has Friend Invites per Day 10, the default
    And Ana has sent 10 referrals in the last 24 hours
    When Ana refers one more friend
    Then the call is refused with "PW_Error_Rate_Limited" and status 429
    And no invitation email is queued

  @card:IDN-002 @api @op:PortalIdentity.referFriend @guest @negative
  Scenario: A referral with a badly formed email is refused
    Given Ana is signed in to the portal
    When Ana refers friendName "Dev Shah" with friendEmail "dev at example"
    Then the call is refused with "PW_Error_Validation" and status 400

  @card:IDN-002 @api @op:PortalIdentity.createPortalUsers @system
  Scenario: In large org mode, make Experience Cloud users for approved volunteers with the profile the org picked
    Given Portwood Settings has Sign-In Mode "Large"
      """
      PW_Settings__mdt.PW_Identity_Mode__c = Large
      """
    And Portwood Settings has Portal User Profile "Portwood Portal User", the Experience Cloud profile the org picked
    And two Active volunteers "Ana Ruiz" and "Ben Cole" with emails and no portal user
    And a coordinator
    When the coordinator makes portal users for Ana and Ben
    Then the answer has 2 results, both with success true
    And each of them has an active User linked to their Contact, with their email and the profile "Portwood Portal User"
    And each new User has the permission set group "PW_Volunteer_Portal" and the permission set "PW_Portal_Member", so the User is a member of the portal site
    And the call stays within 3 SOQL queries and 1 DML statement

  @card:IDN-002 @api @op:PortalIdentity.createPortalUsers @bulk
  Scenario: Make portal users for 200 approved volunteers in one call
    Given Portwood Settings has Sign-In Mode "Large"
    And 200 Active volunteers with unique emails and no portal user
    And a coordinator
    When the coordinator makes portal users for all 200 in one call
    Then the answer has 200 results, all with success true
    And 200 active Users exist, one per Contact
    And the call stays within 3 SOQL queries, 1 DML statement, and 3000 ms of CPU

  @card:IDN-002 @api @op:PortalIdentity.createPortalUsers @negative
  Scenario: Making portal users for more than 200 people at once is refused
    Given Portwood Settings has Sign-In Mode "Large"
    And 201 Active volunteers with no portal user
    When the coordinator makes portal users for all 201 in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no User is created

  @card:IDN-002 @api @op:PortalIdentity.createPortalUsers @negative @security
  Scenario: A user without a Portwood permission set cannot make portal users
    Given Portwood Settings has Sign-In Mode "Large"
    And a user with no Portwood permission set
    And an Active volunteer "Ana Ruiz" with no portal user
    When that user asks to make a portal user for Ana
    Then the call is refused with "PW_Error_Not_Authorized" before the service runs
    And no User is created

  @card:IDN-002 @api @op:PortalIdentity.getMyProfile @op:PortalIdentity.saveMyProfile @op:PortalIdentity.referFriend @guest @negative @security
  Scenario: PortalIdentity profile refuses a missing, expired, or forged session
    Given Ana has a live Portal Session on "Ana's phone"
    And these sessions:
      | session                          | how it is made                                            |
      | no session                       | the session field is left out of the POST body            |
      | a blank session                  | the session field is ""                                   |
      | an expired session               | a Portal Session for Ana with Expires At 1 minute ago      |
      | a revoked session                | a Portal Session for Ana with Revoked true                 |
      | a forged session                 | 64 random hex characters no Portal Session digest matches |
      | a session without the self scope | a live Portal Session with Sign-In Type "Lead"            |
    When each of these sessions calls getMyProfile, saveMyProfile, and referFriend
    Then every call is refused with "PW_Error_Not_Authorized" and status 401, with the same body
    And the PortalIdentity service is never called, no Contact changes, and no email is queued

  # ---------------------------------------------------------------------------
  # IDN-003: Manage portal sign-ins (Console)
  # ---------------------------------------------------------------------------

  @card:IDN-003 @api @ui @op:PortalIdentity.revokeSessions
  Scenario: An admin ends every session for one person
    Given an admin
    And Ana has live sessions on "Ana's phone" and "Ana's laptop"
    When the admin opens Portal access, finds "Ana Ruiz", and clicks End sessions
    Then the screen says 2 sessions were ended
    And both of Ana's Portal Sessions have Revoked true

  @card:IDN-003 @card:IDN-002 @api @ui @op:PortalIdentity.createPortalUsers @negative
  Scenario: Portal users are created only in large org mode
    Given an admin
    And Portwood Settings has Sign-In Mode "Small"
    And an Active volunteer "Ana Ruiz" with an email
    When the admin asks to make a portal user for Ana
    Then the call is refused with "PW_Error_Feature_Off"
    And the Portal access screen shows no Create portal users button, and the message for "PW_Error_Feature_Off" when the call is made anyway
    And no User is created

  @card:IDN-003 @api @ui @op:PortalIdentity.createPortalUsers @negative
  Scenario: A person without an email cannot get a portal user
    Given an admin
    And Portwood Settings has Sign-In Mode "Large"
    And an Active volunteer "Ana Ruiz" with an email and an Active volunteer "Sam Lee" with no email
    When the admin makes portal users for Ana and Sam
    Then Ana's result has success true and Sam's result has success false with errorKey "PW_Error_Validation"
    And the screen lists Sam with the message for "PW_Error_Validation" in plain words
    And only Ana has a User

  @card:IDN-003 @ui @op:PortalIdentity.revokeSessions @op:PortalIdentity.createPortalUsers @a11y
  Scenario: The Portal access screen works with the keyboard alone
    Given an admin
    And 200 volunteers in the fixtures
    When the admin uses Portal access with only the keyboard
    Then every control is reachable with visible focus and the list of 200 rows is paged and sorted
    And axe finds no WCAG 2.1 AA violations
    And when the mock transport answers revokeSessions with "PW_Error_Too_Many", its message shows in plain words on the step

  # ---------------------------------------------------------------------------
  # IDN-004: Sign in to the volunteer portal
  # ---------------------------------------------------------------------------

  @card:IDN-004 @api @ui @op:PortalIdentity.requestSignIn @op:PortalIdentity.exchangeLink @public
  Scenario: A volunteer signs in with the emailed link
    Given an Active volunteer "Ana Ruiz" with Email "ana.ruiz@example.org"
    And Ana has asked for a sign-in email on the Sign in page
    When Ana opens the link from the email
    Then the portal shows "Ana" in the header and her dashboard
    And a Portal Session exists for Ana with Sign-In Type "Magic Link"
    And the address bar no longer shows the link key

  @card:IDN-004 @api @ui @op:PortalIdentity.requestSignIn @op:PortalIdentity.exchangeCode @public
  Scenario: A volunteer signs in with the eight-digit code
    Given an Active volunteer "Ana Ruiz" with Email "ana.ruiz@example.org"
    And Ana has asked for a sign-in email on the Sign in page
    When Ana types the 8-digit code from the email and clicks Sign in
    Then the portal shows "Ana" in the header and her dashboard
    And a Portal Session exists for Ana with Sign-In Type "Magic Link"

  @card:IDN-004 @api @ui @op:PortalIdentity.requestSignIn @public @security
  Scenario: An unknown email sees the same message as a known one
    Given no Contact has the Email "nobody.here@example.org"
    When someone types "nobody.here@example.org" on the Sign in page and clicks Send my link
    Then the page shows the same "Check your email" message and the same code box a known email gets
    And no email is queued

  @card:IDN-004 @ui @op:PortalIdentity.exchangeLink @public @security
  Scenario: The sign-in link key never reaches the server or stays in the address bar
    Given Ana has a sign-in email whose link carries the key after "#"
    When Ana opens the link
    Then the page reads the key from the part after "#" and posts it in the body of exchangeLink
    And no network request has the key in its URL or query string
    And the address bar shows the page without the key, and Back does not bring it back
    And the key is not written to the browser console

  @card:IDN-004 @api @ui @op:PortalIdentity.exchangeLink @public @negative
  Scenario: The Sign in page explains an expired link in plain words
    Given Ana has a sign-in link that expired 1 minute ago
    When Ana opens the expired link
    Then the page shows the message for "PW_Error_Idn_Link_Expired" with a button to send a new link
    And no Portal Session is created

  @card:IDN-004 @api @ui @op:PortalIdentity.exchangeCode @public @negative
  Scenario: The Sign in page explains a wrong code in plain words
    Given Ana has asked for a sign-in email on the Sign in page
    When Ana types the code "000000" and clicks Sign in
    Then the code step shows the message for "PW_Error_Idn_Code_Wrong"
    And Ana can type the code again without asking for a new email

  @card:IDN-004 @ui @op:PortalIdentity.requestSignIn @public @negative
  Scenario: The Sign in page explains too many requests in plain words
    Given the mock transport answers requestSignIn with "PW_Error_Rate_Limited" and status 429
    When someone types "ana.ruiz@example.org" and clicks Send my link
    Then the step shows the message for "PW_Error_Rate_Limited" in plain words

  @card:IDN-004 @ui @op:PortalIdentity.requestSignIn @public @a11y
  Scenario: The Sign in page works with the keyboard, on a small phone, and zoomed in
    Given no session in the browser
    When someone asks for a sign-in email using only the keyboard, at 320 px wide and at 200% zoom
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations
    And the requestSignIn call sends no session field

  # ---------------------------------------------------------------------------
  # IDN-005: Update your profile (portal)
  # ---------------------------------------------------------------------------

  @card:IDN-005 @api @ui @op:PortalIdentity.getMyProfile @op:PortalIdentity.saveMyProfile @guest
  Scenario: A volunteer changes their phone number
    Given Ana is signed in to the portal with Phone "555-0100"
    When Ana opens My profile, changes her phone to "555-0199", and clicks Save
    Then the page says her profile is saved and shows "555-0199"
    And Ana's Contact has Phone "555-0199"

  @card:IDN-005 @api @ui @op:PortalIdentity.listMySessions @op:PortalIdentity.revokeMySession @guest
  Scenario: A volunteer signs out a lost phone
    Given Ana is signed in on "Ana's laptop" and also has a live session on "Ana's phone"
    When Ana opens My profile, finds "Ana's phone" under her devices, and clicks Sign out
    Then "Ana's phone" is gone from the list and "Ana's laptop" shows as this device
    And the "Ana's phone" Portal Session has Revoked true

  @card:IDN-005 @api @ui @op:PortalIdentity.referFriend @guest
  Scenario: A friend referral sends one invite
    Given Ana is signed in to the portal
    When Ana opens Refer a friend, enters "Dev Shah" and "dev.shah@example.org", and clicks Send
    Then the page thanks Ana
    And exactly one invitation email is queued to "dev.shah@example.org"

  @card:IDN-005 @ui @op:PortalIdentity.getMyProfile @guest @security
  Scenario: My profile sends a signed-out person to Sign in
    Given the browser holds a session that the server answers with 401
    When the person opens My profile
    Then the stored session is cleared and the Sign in page shows
    And no later signed-in operation is called
    And the session only ever travelled in a POST body, never in a URL or a log line

  @card:IDN-005 @ui @op:PortalIdentity.saveMyProfile @guest @negative @a11y
  Scenario: My profile works with the keyboard and shows errors on the step
    Given Ana is signed in to the portal
    And another volunteer "Ben Cole" has Email "ben.cole@example.org"
    When Ana, using only the keyboard at 320 px wide, changes her email to "ben.cole@example.org" and presses Enter on Save
    Then the step shows the message for "PW_Error_Idn_Email_Taken" in plain words next to the email
    And every control is reachable with visible focus and axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # IDN-006 Portal identity service: large org mode login (RT-06, decision record 0001 F1)
  # ---------------------------------------------------------------------------------------------

  @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @security
  Scenario: A large org mode volunteer signs in with a username and password
    Given Portwood Settings Sign-In Mode is "Large"
    And a volunteer "Ana Ruiz" with an Experience Cloud user, a site member through PW_Portal_Member
    When Ana's browser posts the plain HTML sign-in form, username and password in the POST body, to the login resource
    Then the answer is HTTP 303 See Other with Location set to the site's frontdoor address
    And the answer body holds no address, session, or token
    And the answer has Cache-Control "no-store"

  @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @security
  Scenario: Every failed password sign-in gets the same answer
    Given Portwood Settings Sign-In Mode is "Large"
    And a volunteer "Ana Ruiz" with an Experience Cloud user
    When a visitor posts Ana's username with a wrong password, then an unknown username, then a deactivated user's username
    Then all three answers are the same HTTP status, body, and headers, with Cache-Control "no-store"
    And no log line, Error Log, or Rate Limit Bucket holds a username or a password, only the username's digest

  @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @security
  Scenario: Too many tries for one username answers 429 before Site.login
    Given Portwood Settings Sign-In Mode is "Large"
    And a volunteer "Ana Ruiz" with an Experience Cloud user
    When a visitor posts Ana's username with a wrong password 6 times in 15 minutes
    Then the 6th answer is HTTP 429 with labelKey "PW_Error_Rate_Limited", and Site.login was not called for it
    And after 20 tries in one day, Ana's username answers 429 for the rest of the day, even with the right password

  @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @security
  Scenario: Too many tries from one network answers 429, and X-Forwarded-For changes nothing
    Given Portwood Settings Sign-In Mode is "Large"
    When one network posts 31 sign-ins in 15 minutes, each for a different username, with a different X-Forwarded-For header each time
    Then the 31st answer is HTTP 429 with labelKey "PW_Error_Rate_Limited"
    And the count is kept per network (an IPv6 address counts by its /64), taken from the connection, never from X-Forwarded-For

  @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @negative
  Scenario: The password sign-in takes its answers only from the POST body
    Given Portwood Settings Sign-In Mode is "Large"
    When a visitor sends the username and password in the query string, or a username over 80 characters, or a password over 128
    Then the answer is HTTP 400 with labelKey "PW_Error_Validation"
    And Site.login is not called

  @card:IDN-006 @api @op:PortalIdentity.loginLargeOrg @guest @negative
  Scenario: Small org mode refuses the password sign-in
    Given Portwood Settings Sign-In Mode is "Small"
    When a visitor posts a username and password to the login resource
    Then the answer is HTTP 400 with labelKey "PW_Error_Feature_Off" and Cache-Control "no-store"
    And Site.login is not called

  # ---------------------------------------------------------------------------------------------
  # IDN-008 Portal email change: approve at the current address, verify the new one (A13)
  # ---------------------------------------------------------------------------------------------

  @card:IDN-008 @api @op:PortalIdentity.saveMyProfile @guest @security
  Scenario: Changing the portal email asks the current address first
    Given Ana is signed in to the portal with Email "ana.ruiz@example.org"
    And no other Contact uses "ana.r@example.net"
    When Ana saves her profile with email "ana.r@example.net" and phone "555-0199"
    Then Ana's Contact still has Email "ana.ruiz@example.org" and now has Phone "555-0199"
    And one Login Challenge for Ana has Purpose "Email Change", Stage "Awaiting Current", New Email "ana.r@example.net", and Expires At 30 minutes from now
      """
      Login Challenge = PW_Login_Challenge__c (PW_Purpose__c, PW_Stage__c, PW_New_Email__c, PW_Link_Digest__c, PW_Expires_At__c)
      """
    And its Link Digest is a SHA-256 hex digest, and no record or log holds the key itself
    And a PW_Address_Change_Approve email is queued to "ana.ruiz@example.org" with a link whose key comes after "#link="
    And the answer has messageKey "myProfile.email.checkCurrent" and pendingEmail "ana.r@example.net"
    And the call stays within 4 SOQL queries and 4 DML statements

  @card:IDN-008 @api @op:PortalIdentity.confirmEmailChange @guest @public
  Scenario: The current address approves, and a link goes to the new address
    Given Ana asked to change her email from "ana.ruiz@example.org" to "ana.r@example.net"
    And no session
    When someone posts the key from the PW_Address_Change_Approve email to confirmEmailChange
    Then the answer has messageKey "myProfile.email.checkNew"
    And the Login Challenge has Stage "Awaiting New", a new Link Digest, and Expires At 30 minutes from now
    And a PW_Address_Change_Verify email is queued to "ana.r@example.net"
    And Ana's Contact still has Email "ana.ruiz@example.org"
    And posting the approve key again answers "PW_Error_Idn_Link_Expired"

  @card:IDN-008 @api @op:PortalIdentity.confirmEmailChange @guest @public @security
  Scenario: Verifying the new address changes the email and ends every session
    Given Ana's change to "ana.r@example.net" was approved from "ana.ruiz@example.org"
    And Ana is signed in on two devices
    And no session
    When someone posts the key from the PW_Address_Change_Verify email to confirmEmailChange
    Then the answer has messageKey "myProfile.email.changed"
    And Ana's Contact has Email "ana.r@example.net"
    And the Login Challenge has Stage "Done", Used checked, and no New Email
    And both of Ana's Portal Sessions are revoked (RT-02)
    And a PW_Address_Changed email is queued to "ana.ruiz@example.org"
    And the call stays within 5 SOQL queries and 5 DML statements

  @card:IDN-008 @api @op:PortalIdentity.saveMyProfile @op:PortalIdentity.confirmEmailChange @guest @security
  Scenario: A stolen session cannot move the account to another email
    Given an attacker holds Ana's portal session but cannot read "ana.ruiz@example.org"
    When the attacker saves Ana's profile with email "attacker@example.net"
    Then Ana's Contact still has Email "ana.ruiz@example.org"
    And the only email queued is PW_Address_Change_Approve to "ana.ruiz@example.org", and nothing is sent to "attacker@example.net"
    And confirmEmailChange with any key the attacker can make answers "PW_Error_Idn_Link_Expired"
    And 31 minutes later Ana's change can no longer be approved, and her Email is unchanged

  @card:IDN-008 @api @op:PortalIdentity.confirmEmailChange @guest @public @negative @security
  Scenario: Every failed email change link gets the same answer
    Given Ana has an email change waiting at Stage "Awaiting Current"
    And no session
    When someone posts to confirmEmailChange each of: an unknown key, the used approve key, a key 31 minutes old, a key from a cancelled change, a sign-in link key, a blank key, and a key of 65 characters
    Then every answer is "PW_Error_Idn_Link_Expired" with the same status, body, and headers
    And no Contact, Portal Session, or other Login Challenge changes

  @card:IDN-008 @api @op:PortalIdentity.saveMyProfile @guest
  Scenario: A new email change cancels the one before it
    Given Ana asked to change her email to "ana.r@example.net" and has not approved it
    When Ana saves her profile with email "ana.ruiz@example.com"
    Then the earlier Login Challenge is Used and has no New Email
    And the key from the earlier PW_Address_Change_Approve email answers "PW_Error_Idn_Link_Expired"
    And a new PW_Address_Change_Approve email names "ana.ruiz@example.com"

  @card:IDN-008 @api @op:PortalIdentity.confirmEmailChange @guest @public @negative @security
  Scenario: The new email is checked again when it is verified
    Given Ana's change to "ana.r@example.net" was approved from "ana.ruiz@example.org"
    And another volunteer "Ben Cole" now has Email "ana.r@example.net"
    When someone posts the key from the PW_Address_Change_Verify email to confirmEmailChange
    Then the answer is "PW_Error_Idn_Link_Expired", the same as any failed link
    And Ana's Contact still has Email "ana.ruiz@example.org" and her sessions still work
    And the Login Challenge is Used and has no New Email

  @card:IDN-008 @api @op:PortalIdentity.saveMyProfile @guest @negative @security
  Scenario: Email Taken answers are limited per person, so the profile cannot list who volunteers
    Given Ana is signed in to the portal
    And six other volunteers each have an email
    When Ana saves her profile six times today, each with one of their emails
    Then the first five answers are "PW_Error_Idn_Email_Taken" and the sixth is "PW_Error_Rate_Limited"
    And the Rate Limit Bucket for Ana holds a SHA-256 hex digest of her Contact Id, never an email address
    And no other Contact changes

  @card:IDN-008 @ui @op:PortalIdentity.saveMyProfile @op:PortalIdentity.confirmEmailChange @guest
  Scenario: My profile and the confirm page say which inbox to check
    Given Ana is signed in to the portal
    When Ana changes her email on My profile and clicks Save
    Then My profile says to check "ana.ruiz@example.org" to approve the change, and still shows that address as her email
    When Ana opens the approve link from that email
    Then the confirm page posts the key in the request body, removes it from the address bar, and says to check the new address
    When Ana opens the verify link from the new address
    Then the confirm page says the email changed and sends her to Sign in

  # ---------------------------------------------------------------------------------------------
  # IDN-009 Sign-in codes are 8 digits (A13)
  # ---------------------------------------------------------------------------------------------

  @card:IDN-009 @api @op:PortalIdentity.exchangeCode @guest @public @negative @security
  Scenario: A code that is not 8 digits is refused like a wrong code
    Given Ana asked for a sign-in email and has a live 8-digit code
    And no session
    When someone trades Ana's email with a 6-digit code, a 9-digit code, and a code with a letter in it
    Then each answer is "PW_Error_Idn_Code_Wrong" with the same status and body a wrong 8-digit code gets
    And each counts as one wrong try on Ana's code

  @card:IDN-009 @api @op:PortalIdentity.exchangeCode @guest @public @security
  Scenario: With the default limits a code cannot be guessed in a day
    Given the default Portwood Settings: Max Wrong Tries 5, Requests per Hour 10, and Org Wrong Tries 50
    When the red team counts the most codes one address can be sent in a day and the wrong tries each allows
    Then one address allows at most 1,200 counted guesses a day, against 100,000,000 possible codes
    And the chance of a right guess in a day is at most 1 in 83,333 (it was 1 in 833 with 6 digits)
    And the RT-17 case, a guess compared just as the org limit fills, is counted and refused

  # ---------------------------------------------------------------------------------------------
  # IDN-010 Find people for portal sign-ins by name (A13)
  # ---------------------------------------------------------------------------------------------

  @card:IDN-010 @ui @op:People.listPeople @op:PortalIdentity.revokeSessions
  Scenario: An admin finds a person by name to end their sessions
    Given an admin with the PW_Admin permission set group
    And Active volunteers "Ana Ruiz" and "Ana Lopez", and Ana Ruiz is signed in on two devices
    When the admin opens Portal access, types "Ana R", picks "Ana Ruiz", and clicks End sessions
    Then both of Ana Ruiz's Portal Sessions are revoked and Ana Lopez's are not
    And no Contact Id was typed or shown

  @card:IDN-010 @api @op:People.listPeople
  Scenario: Portal access finds people by part of a name
    Given an admin with the PW_Admin permission set group
    And Active volunteers "Ana Ruiz" and "Ana Lopez" and "Ben Cole"
    When the admin calls People.listPeople with search text "Ana R"
    Then the answer lists "Ana Ruiz" and not "Ana Lopez" or "Ben Cole"

  # ---------------------------------------------------------------------------------------------
  # IDN-011 One set of words for the sign-in email (A22)
  # ---------------------------------------------------------------------------------------------

  @card:IDN-011 @api @op:PortalIdentity.requestSignIn @public
  Scenario: The sign-in email has one set of words
    Given "Ana Ruiz" has a portal sign-in email address
    When anyone asks to sign in as Ana
    Then PW_MagicLinkEmailJob sends one email whose subject is PW_Email_Magic_Link_Subject and whose body is PW_Email_Magic_Link_Body with her code and link
    And the org has no custom label PW_Email_Login_Link_Subject or PW_Email_Login_Link_Body, and no template PW_Login_Link

  @card:IDN-012 @api @op:PortalIdentity.issueWelcomeLinks @system
  Scenario: Welcome links work when the system approves an application
    Given Contacts "Ana Ruiz" (Active, with an email) and "Ben Ortiz" (Active, with no email)
    When the system calls PortalIdentity.issueWelcomeLinks for both, running as a user with no Portwood permission set
    Then the answer has one welcome link, for "Ana Ruiz", that signs her in once within Welcome Link Days
    And "Ben Ortiz" gets no link

  @card:IDN-013 @api @guest @security
  Scenario: Two visitors on different networks get different network keys
    Given the portal site in a scratch org with the scratch-only network probe
    When two visitors on different networks call the probe through the site
    Then PW_SourceNetwork gives them different keys, each from their own address
    And a visitor who adds an X-Forwarded-For header of their own keeps their own key

  @card:IDN-014 @api @op:PortalIdentity.requestSignIn @op:PortalIdentity.exchangeLink @public @security
  Scenario: Two Contacts with one email: the link signs in to the one made first
    Given a volunteer "Ana Ruiz" with email "ana.ruiz@example.org"
    And a second Contact "Ana R" with email "ANA.RUIZ@example.org", made later and changed after Ana's
    When Ana asks for a sign-in link for "ana.ruiz@example.org" and trades it for a session
    Then the session is for Ana's first Contact
    And the answer to the sign-in request is the same as for any other email
