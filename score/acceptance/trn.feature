@module:trn
Feature: Training
  Teaches and checks what volunteers need to know: courses by video, reading, or in person, short
  quizzes taken in the portal, credentials that a pass creates with an expiry date, outside
  certificates (first aid, food handler) that volunteers upload and staff check, and a nightly pass
  that expires lapsed credentials and reminds people before they lapse.

  # ---------------------------------------------------------------------------------------------
  # TRN-001 Training service: courses
  # ---------------------------------------------------------------------------------------------

  @card:TRN-001 @api @op:Training.saveCourse
  Scenario: Save a course and its quiz questions
    Given a coordinator
    When the coordinator saves a course:
      """
      { "draft": {
          "name": "Safe Lifting", "delivery": "Video", "contentUrl": "https://example.org/safe-lifting",
          "passingScore": 80, "validForMonths": 12,
          "questions": [
            { "prompt": "Bend at the...", "options": ["Knees", "Waist"], "correctIndex": 0 },
            { "prompt": "Heavy boxes need...", "options": ["One person", "Two people"], "correctIndex": 1 },
            { "prompt": "Before you lift, you...", "options": ["Check the path", "Run"], "correctIndex": 0 }
          ] } }
      """
    Then a Course "Safe Lifting" exists with Delivery "Video", Passing Score 80, Valid For (Months) 12, and Active true
      """
      Course = PW_Course__c (PW_Delivery__c, PW_Content_Link__c, PW_Minimum_Score__c = 80, PW_Valid_For_Months__c = 12, PW_Active__c)
      """
    And the course has 3 Quiz Questions in the order given, each with its Choices and Right Choice
      """
      Quiz Question = PW_Quiz_Question__c (PW_Course__c, PW_Prompt__c, PW_Choices__c, PW_Right_Choice__c, PW_Order__c)
      """
    And the answer is a CourseView with questionCount 3, enrolled 0, and passed 0

  @card:TRN-001 @api @op:Training.saveCourse
  Scenario: Saving a course again replaces its questions
    Given a coordinator
    And a course "Safe Lifting" with 3 quiz questions
    When the coordinator saves "Safe Lifting" again by its courseId with 2 questions
    Then the course has exactly 2 Quiz Questions
    And the answer is a CourseView with questionCount 2

  @card:TRN-001 @api @op:Training.saveCourse @negative
  Scenario: Save course is refused: A quiz needs at least one question
    Given a coordinator
    When the coordinator saves a course "Food Safety Quiz" with Delivery "Quiz Only", Passing Score 80, and no questions
    Then the call is refused with "PW_Error_Trn_No_Questions"
    And no Course is saved

  @card:TRN-001 @api @op:Training.saveCourse @negative
  Scenario: Save course is refused when quiz questions have no passing score
    Given a coordinator
    When the coordinator saves a course "Safe Lifting" with Delivery "Video", 3 quiz questions, and no Passing Score
    Then the call is refused with "PW_Error_Trn_No_Min_Score"
    And no Course is saved

  @card:TRN-001 @api @op:Training.submitQuiz @guest @negative
  Scenario: The quiz closes after the last allowed try
    Given Portwood Settings has Quiz Tries 3
      """
      PW_Settings__mdt.PW_Quiz_Attempts__c = 3
      """
    And a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Failed" and Attempts 3
    And Ana is signed in to the portal
    When Ana submits answers to all questions for that enrollment
    Then the call is refused with "PW_Error_Trn_Quiz_Closed" with status 400
    And her enrollment still has Attempts 3

  @card:TRN-001 @api @op:Training.grantQuizTries
  Scenario: A coordinator gives more quiz tries
    Given a coordinator
    And a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Failed" and Attempts 3
    When the coordinator gives Ana more tries
      """
      { "enrollmentIds": ["{Ana's Safe Lifting enrollment}"] }
      """
    Then Ana's enrollment has Status "Enrolled" and Attempts 0
    And the answer has 1 RecordResult with success true
    And Ana can open the quiz again

  @card:TRN-001 @api @op:Training.saveCourse @negative
  Scenario: Save course is refused when the name is blank
    Given a coordinator
    When the coordinator saves a course with a blank name, Delivery "Reading", and one question
    Then the call is refused with "PW_Error_Validation"
    And no Course is saved

  @card:TRN-001 @api @op:Training.saveCourse @negative
  Scenario: Save course is refused when a question's right answer is not one of its options
    Given a coordinator
    When the coordinator saves a course "Safe Lifting" with one question that has 2 options and correctIndex 5
    Then the call is refused with "PW_Error_Validation"
    And no Course is saved

  @card:TRN-001 @api @op:Training.saveCourse @negative @security
  Scenario: Save course changes nothing for a user without a Portwood permission set
    Given a user with no Portwood permission set
      """
      None of PW_Admin, PW_Coordinator, PW_Safety_Officer, PW_Chapter_Coordinator
      """
    When that user saves a course "Safe Lifting" with one question
    Then the call is refused
    And no Course is saved

  @card:TRN-001 @api @op:Training.listCourses
  Scenario: Courses with enrollment counts
    Given a coordinator
    And a course "Safe Lifting" with 3 questions, 5 Course Enrollments, and 2 of them Passed
    And a course "Food Handling" with Delivery "In Person", no questions, and no enrollments
    When the coordinator lists the courses
    Then the answer has 2 CourseViews
    And "Safe Lifting" has questionCount 3, enrolled 5, and passed 2
    And "Food Handling" has delivery "In Person", questionCount 0, enrolled 0, and passed 0

  @card:TRN-001 @api @op:Training.enrollInCourse
  Scenario: Enroll volunteers in a course and email them the link
    Given a coordinator
    And a course "Safe Lifting"
    And volunteers "Ana Ruiz" and "Ben Cole"
    When the coordinator enrolls Ana and Ben in "Safe Lifting"
    Then Ana and Ben each have a Course Enrollment in "Safe Lifting" with Status "Enrolled" and Attempts 0
      """
      Course Enrollment = PW_Course_Enrollment__c (PW_Contact__c, PW_Course__c, PW_Status__c = Enrolled, PW_Attempts__c = 0)
      """
    And a "Course enrollment" email (PW_Course_Enrollment) with a link to the course is queued for Ana and for Ben
    And the answer has 2 RecordResults with success true

  @card:TRN-001 @api @op:Training.enrollInCourse
  Scenario: Enrolling someone already enrolled does not make a second enrollment
    Given a coordinator
    And a volunteer "Ana Ruiz" already Enrolled in "Safe Lifting"
    When the coordinator enrolls Ana in "Safe Lifting" again
    Then Ana still has exactly one Course Enrollment in "Safe Lifting"
    And no second "Course enrollment" email is queued for Ana

  @card:TRN-001 @api @op:Training.enrollInCourse @negative
  Scenario: Enroll is refused for a course that no longer exists
    Given a coordinator
    And a course "Old Course" that was deleted
    And a volunteer "Ana Ruiz"
    When the coordinator enrolls Ana in "Old Course"
    Then the call is refused with "PW_Error_Not_Found"
    And no Course Enrollment is created
    And no email is queued

  @card:TRN-001 @api @op:Training.enrollInCourse @negative
  Scenario: Enroll is refused for more than 200 people
    Given a coordinator
    And a course "Safe Lifting"
    And 201 volunteers
    When the coordinator enrolls all 201 in "Safe Lifting" in one call
    Then the call is refused with "PW_Error_Too_Many"
    And no Course Enrollment is created

  @card:TRN-001 @api @op:Training.enrollInCourse @bulk
  Scenario: Enroll 200 volunteers in one call
    Given a coordinator
    And a course "Safe Lifting"
    And 200 volunteers
    When the coordinator enrolls all 200 in "Safe Lifting"
    Then each of the 200 volunteers has a Course Enrollment with Status "Enrolled"
    And 200 "Course enrollment" emails (PW_Course_Enrollment) are queued
    And the call stays within 3 SOQL queries, 2 DML statements, and 1500 ms of CPU

  @card:TRN-001 @api @op:Training.recordCourseResults
  Scenario: Record in-person results; a pass creates the credential
    Given a coordinator
    And an in-person course "First Aid Basics" with Passing Score 70 and Valid For (Months) 24
    And volunteers "Ana Ruiz" and "Ben Cole", each Enrolled in "First Aid Basics"
    When the coordinator records the class results:
      """
      { "results": [
          { "enrollmentId": "{Ana's enrollment}", "status": "Passed", "score": 90, "completedOn": "<today>" },
          { "enrollmentId": "{Ben's enrollment}", "status": "Failed", "score": 50, "completedOn": "<today>" } ] }
      """
    Then Ana's enrollment has Status "Passed", Score 90, Completed On today, and Expires On today + 24 months
    And Ana has a Credential with Type "Training", Credential Name "First Aid Basics", Status "Valid", Issued On today, Expires On today + 24 months, and Course "First Aid Basics"
      """
      Credential = PW_Qualification__c (PW_Qualification_Type__c = Training, PW_Qualification_Name__c, PW_Status__c = Valid, PW_Issued_On__c, PW_Expires_On__c, PW_Course__c)
      PW_Course_Enrollment__c.PW_Qualification__c points to it
      """
    And Ana's enrollment points to her new Credential
    And Ben's enrollment has Status "Failed" and Score 50, and Ben has no Credential
    And the answer has 2 RecordResults with success true

  @card:TRN-001 @api @op:Training.recordCourseResults @negative
  Scenario: Record results is refused when a result has no completion date
    Given a coordinator
    And a volunteer "Ana Ruiz" Enrolled in "First Aid Basics"
    When the coordinator records Ana as Passed with score 90 and no completedOn date
    Then the call is refused with "PW_Error_Validation"
    And Ana's enrollment is still "Enrolled" and she has no Credential

  @card:TRN-001 @api @op:Training.recordCourseResults @negative
  Scenario: Record results is refused for more than 200 results
    Given a coordinator
    And 201 enrollments in "First Aid Basics"
    When the coordinator records 201 results in one call
    Then the call is refused with "PW_Error_Too_Many"
    And every enrollment is still "Enrolled"

  @card:TRN-001 @api @op:Training.recordCourseResults @bulk
  Scenario: Record 200 in-person passes in one call
    Given a coordinator
    And an in-person course "First Aid Basics" with Valid For (Months) 24
    And 200 volunteers Enrolled in "First Aid Basics"
    When the coordinator records all 200 as Passed with score 85 today
    Then all 200 enrollments are "Passed" and each volunteer has one Valid Credential for "First Aid Basics"
    And the answer has 200 RecordResults with success true
    And the call stays within 3 SOQL queries, 2 DML statements, and 1500 ms of CPU

  @card:TRN-001 @api @op:Training.listMyCourses @guest
  Scenario: The signed-in volunteer's courses
    Given a volunteer "Ana Ruiz" Enrolled in "Safe Lifting" and Passed in "Food Handling" last month, with Expires On next year
    And a volunteer "Ben Cole" Enrolled in "Forklift Basics"
    And Ana is signed in to the portal
    When Ana lists her courses
      """
      POST /services/apexrest/portwood/v1/training/listMyCourses  { "session": "<Ana's session key>" }
      """
    Then the answer has 2 MyCourses: "Safe Lifting" with status "Enrolled", and "Food Handling" with status "Passed", its score, completedOn, and expiresOn
    And "Forklift Basics" is not in the answer

  @card:TRN-001 @api @op:Training.getQuiz @guest
  Scenario: The quiz for one of the signed-in volunteer's enrollments, without answers
    Given a course "Safe Lifting" with 3 quiz questions
    And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting"
    And Ana is signed in to the portal
    When Ana asks for the quiz for her "Safe Lifting" enrollment
    Then the answer has 3 PortalQuizQuestions in order, each with a questionId, prompt, and options
    And no part of the answer carries the right choice, a correctIndex, or the passing score

  @card:TRN-001 @api @op:Training.getQuiz @guest @negative
  Scenario: Get quiz is refused: This quiz is not open for you right now
    Given a course "Safe Lifting" with 3 quiz questions
    And a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Expired"
    And Ana is signed in to the portal
    When Ana asks for the quiz for that enrollment
    Then the call is refused with "PW_Error_Trn_Quiz_Closed" with status 400
    And no question is in the answer

  @card:TRN-001 @api @op:Training.getQuiz @guest @negative
  Scenario: Get quiz is refused once the course is already passed
    Given a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Passed"
    And Ana is signed in to the portal
    When Ana asks for the quiz for that enrollment
    Then the call is refused with "PW_Error_Trn_Quiz_Closed" with status 400

  @card:TRN-001 @api @op:Training.getQuiz @guest @negative @security
  Scenario: A volunteer cannot open someone else's quiz
    Given volunteers "Ana Ruiz" and "Ben Cole", each Enrolled in "Safe Lifting"
    And Ana is signed in to the portal
    When Ana asks for the quiz with Ben's enrollment Id
    Then the call is refused with "PW_Error_Not_Found" and Ana stays signed in
    And no question is in the answer

  @card:TRN-001 @api @op:Training.submitQuiz @guest
  Scenario: Score the signed-in volunteer's quiz; a pass creates a credential with its expiry
    Given a course "Safe Lifting" with 3 quiz questions, Passing Score 60, and Valid For (Months) 12
    And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting" with Attempts 0
    And Ana is signed in to the portal
    When Ana submits answers to all 3 questions, 2 of them right
    Then the answer is a QuizResult with passed true, score 67, a credentialId, and expiresOn today + 12 months
    And Ana's enrollment has Status "Passed", Score 67, Attempts 1, Completed On today, and Expires On today + 12 months
    And Ana has a Credential with Type "Training", Credential Name "Safe Lifting", Status "Valid", Issued On today, and Expires On today + 12 months
    And her enrollment points to that Credential

  @card:TRN-001 @api @op:Training.submitQuiz @guest
  Scenario: A failed quiz makes no credential and can be tried again
    Given a course "Safe Lifting" with 3 quiz questions and Passing Score 60
    And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting" with Attempts 0
    And Ana is signed in to the portal
    When Ana submits answers to all 3 questions, 1 of them right
    Then the answer is a QuizResult with passed false, score 33, and no credentialId
    And Ana's enrollment has Status "Failed" and Attempts 1
    And Ana has no Credential for "Safe Lifting"
    And Ana can still open the quiz for that enrollment

  @card:TRN-001 @api @op:Training.submitQuiz @guest @negative
  Scenario: Submit quiz is refused when a question has no answer
    Given a course "Safe Lifting" with 3 quiz questions
    And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting"
    And Ana is signed in to the portal
    When Ana submits answers to only 2 of the 3 questions
    Then the call is refused with "PW_Error_Trn_Answers_Missing" with status 400
    And Ana's enrollment is unchanged, with Attempts 0

  @card:TRN-001 @api @op:Training.submitQuiz @guest @negative
  Scenario: Submit quiz is refused when the quiz is closed
    Given a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Expired"
    And Ana is signed in to the portal
    When Ana submits answers to all questions for that enrollment
    Then the call is refused with "PW_Error_Trn_Quiz_Closed" with status 400
    And Ana has no new Credential

  @card:TRN-001 @api @op:Training.submitQuiz @guest @negative @security
  Scenario: A volunteer cannot submit a quiz for someone else's enrollment
    Given volunteers "Ana Ruiz" and "Ben Cole", each Enrolled in "Safe Lifting"
    And Ana is signed in to the portal
    When Ana submits all right answers with Ben's enrollment Id
    Then the call is refused with "PW_Error_Not_Found" and Ana stays signed in
    And Ben's enrollment is still "Enrolled" with Attempts 0
    And neither Ana nor Ben has a new Credential

  @card:TRN-001 @api @op:Training.listMyCourses @op:Training.getQuiz @op:Training.submitQuiz @guest @negative @security
  Scenario: Training courses refuses a missing, expired, or forged session
    Given a volunteer "Ana Ruiz" Enrolled in "Safe Lifting", which has 3 quiz questions
    When each of these sessions calls listMyCourses, getQuiz for Ana's enrollment, and submitQuiz with all right answers for Ana's enrollment:
      | session                                                    |
      | no session                                                 |
      | a blank session                                            |
      | an expired session for Ana                                 |
      | a revoked session for Ana                                  |
      | a forged session                                           |
      | a session for Ana without the self scope (a kiosk session) |
    Then every call is refused with "PW_Error_Not_Authorized" with status 401
    And no query runs after the session check
    And Ana's enrollment is still "Enrolled" with Attempts 0

  # ---------------------------------------------------------------------------------------------
  # TRN-002 Training service: credentials
  # ---------------------------------------------------------------------------------------------

  @card:TRN-002 @api @op:Training.listCredentialsToVerify
  Scenario: Uploaded credentials waiting for staff
    Given a coordinator
    And these Credentials:
      | Person    | Type          | Credential Name | Status  | Proof file    |
      | Ana Ruiz  | Certification | First Aid Card  | Pending | first-aid.pdf |
      | Ben Cole  | License       | Food Handler    | Pending | food.jpg      |
      | Cara Diaz | Training      | Safe Lifting    | Valid   |               |
      | Dev Shah  | Certification | CPR             | Failed  | cpr.pdf       |
    And those columns are these Credential fields
      """
      Type = PW_Qualification__c.PW_Qualification_Type__c
      Credential Name = PW_Qualification__c.PW_Qualification_Name__c
      Proof file = ContentVersion whose Id is in PW_Qualification__c.PW_Proof_File_Id__c
      """
    When the coordinator lists the credentials to check
    Then the answer has 2 CredentialViews: Ana's "First Aid Card" and Ben's "Food Handler", both with status "Pending"
    And each has the person's name, the type, issuedOn, expiresOn, and a file link to download the proof

  @card:TRN-002 @api @op:Training.listCredentialsToVerify @negative @security
  Scenario: Credentials to check shows nothing to a user without a Portwood permission set
    Given a user with no Portwood permission set
      """
      None of PW_Admin, PW_Coordinator, PW_Safety_Officer, PW_Chapter_Coordinator
      """
    And a Pending Credential "First Aid Card" for "Ana Ruiz"
    When that user lists the credentials to check
    Then the answer has no CredentialViews, or the call is refused
    And Ana's Credential is unchanged

  @card:TRN-002 @api @op:Training.decideCredentials
  Scenario: Verify or fail uploaded credentials
    Given a coordinator
    And Pending Credentials "First Aid Card" for "Ana Ruiz" and "Food Handler" for "Ben Cole"
    When the coordinator verifies Ana's "First Aid Card":
      """
      { "decision": { "credentialIds": ["{Ana's First Aid Card}"], "status": "Valid" } }
      """
    Then Ana's Credential has Status "Valid", Verified By the coordinator, and Verified On now
      """
      PW_Qualification__c (PW_Status__c = Valid, PW_Verified_By__c = the running User, PW_Verified_On__c = now)
      """
    And a "Credential approved" email (PW_Proof_Approved) is queued for Ana
    And Ben's Credential is still "Pending"
    And the answer has 1 RecordResult with success true

  @card:TRN-002 @api @op:Training.decideCredentials
  Scenario: Failing a credential with a reason tells the person why
    Given a coordinator
    And a Pending Credential "Food Handler" for "Ben Cole"
    When the coordinator fails Ben's "Food Handler" with the note "The photo is too blurry to read"
    Then Ben's Credential has Status "Failed", Verified By the coordinator, and Verified On now
    And a "Credential not approved" email (PW_Proof_Declined) that includes the note is queued for Ben

  @card:TRN-002 @api @op:Training.decideCredentials @negative
  Scenario: Decide credentials is refused when a failed credential has no reason
    Given a coordinator
    And a Pending Credential "Food Handler" for "Ben Cole"
    When the coordinator fails Ben's "Food Handler" with no note
    Then the call is refused with "PW_Error_Validation"
    And Ben's Credential is still "Pending"
    And no email is queued

  @card:TRN-002 @api @op:Training.decideCredentials @negative
  Scenario: Decide credentials is refused for more than 200 credentials
    Given a coordinator
    And 201 Pending Credentials
    When the coordinator verifies all 201 in one call
    Then the call is refused with "PW_Error_Too_Many"
    And every Credential is still "Pending"

  @card:TRN-002 @api @op:Training.decideCredentials @bulk
  Scenario: Verify 200 uploaded credentials in one call
    Given a coordinator
    And 200 Pending Credentials, each for a different volunteer
    When the coordinator verifies all 200 in one call
    Then all 200 Credentials have Status "Valid"
    And 200 "Credential approved" emails (PW_Proof_Approved) are queued
    And the call stays within 3 SOQL queries, 2 DML statements, and 1000 ms of CPU

  @card:TRN-002 @api @op:Training.uploadCredential @guest
  Scenario: The signed-in volunteer uploads an outside certificate for staff to verify
    Given a volunteer "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana uploads a 200 KB file "first-aid.pdf" as a "Certification" named "First Aid Card", issued 1 month ago and expiring in 23 months
      """
      POST /services/apexrest/portwood/v1/training/uploadCredential
      { "session": "<Ana's session key>", "upload": { "credentialType": "Certification", "name": "First Aid Card",
        "issuedOn": "<today - 1 month>", "expiresOn": "<today + 23 months>",
        "file": { "fileName": "first-aid.pdf", "fileBase64": "<200 KB of PDF>" } } }
      """
    Then Ana has a Credential with Type "Certification", Credential Name "First Aid Card", Status "Pending", Issued On 1 month ago, and Expires On in 23 months
    And the file is saved as a ContentVersion and the Credential's Proof File ID points to it
      """
      PW_Qualification__c.PW_Proof_File_Id__c = the new ContentVersion Id
      """
    And the answer is a CredentialView for Ana with status "Pending" and a file link
    And the coordinator's list of credentials to check now includes Ana's "First Aid Card"

  @card:TRN-002 @api @op:Training.uploadCredential @guest @negative
  Scenario: Upload credential is refused: That file is too big. Pick one under 2 MB
    Given a volunteer "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana uploads a 2.5 MB file "first-aid-scan.pdf" as a "Certification" named "First Aid Card"
    Then the call is refused with "PW_Error_Trn_File_Too_Big" with status 400
    And no Credential and no ContentVersion is saved

  @card:TRN-002 @api @op:Training.uploadCredential @guest @negative
  Scenario: Upload credential is refused without a credential name
    Given a volunteer "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana uploads a 200 KB file "first-aid.pdf" as a "Certification" with a blank name
    Then the call is refused with "PW_Error_Validation" with status 400
    And no Credential is saved

  @card:TRN-002 @api @op:Training.uploadCredential @guest @negative @security
  Scenario: A volunteer cannot upload a credential for someone else
    Given volunteers "Ana Ruiz" and "Ben Cole"
    And Ana is signed in to the portal
    When Ana uploads a "First Aid Card" with Ben's Contact Id added to the request body
      """
      { "session": "<Ana's session key>", "contactId": "{Ben Cole}", "upload": { "credentialType": "Certification", "name": "First Aid Card", "issuedOn": "<today>", "file": { "fileName": "card.pdf", "fileBase64": "<10 KB of PDF>" } } }
      """
    Then the call is refused with status 400, because the body has a field the operation does not take
    And Ben has no Credential
    And Ana has no Credential

  @card:TRN-002 @api @op:Training.listMyCredentials @guest
  Scenario: The signed-in volunteer's credentials and their status
    Given a volunteer "Ana Ruiz" with a Valid "Safe Lifting" credential, a Pending "First Aid Card" with a proof file, and an Expired "CPR" credential
    And a volunteer "Ben Cole" with a Valid "Food Handler" credential
    And Ana is signed in to the portal
    When Ana lists her credentials
    Then the answer has 3 CredentialViews for Ana: "Safe Lifting" Valid, "First Aid Card" Pending with a file link, and "CPR" Expired
    And "Food Handler" is not in the answer

  @card:TRN-002 @api @op:Training.uploadCredential @op:Training.listMyCredentials @guest @security
  Scenario: A credential file sent through the real portal site shows in the volunteer's list
    Given a volunteer "Ava Reed" with a portal session
    When Ava uploads a CPR card "scan-0042.pdf" named "Adult CPR" through the real portal site (the site's address and its API path)
    Then the answer is HTTP 200, and the file's title is "Adult CPR", not the uploaded name
    When Ava asks for her credentials the same way
    Then "Adult CPR" is listed with its file
    And the file link the answer gives opens for Ava through the real site, or the answer gives no link

  @card:TRN-002 @api @op:Training.uploadCredential @op:Training.listMyCredentials @guest @negative @security
  Scenario: Training credentials refuses a missing, expired, or forged session
    Given a volunteer "Ana Ruiz" with a Valid "Safe Lifting" credential
    When each of these sessions calls listMyCredentials, and uploadCredential with a 10 KB "card.pdf":
      | session                                                    |
      | no session                                                 |
      | a blank session                                            |
      | an expired session for Ana                                 |
      | a revoked session for Ana                                  |
      | a forged session                                           |
      | a session for Ana without the self scope (a kiosk session) |
    Then every call is refused with "PW_Error_Not_Authorized" with status 401
    And no query runs after the session check
    And no Credential or ContentVersion is saved

  @card:TRN-002 @api @op:Training.expireCredentials @system
  Scenario: Nightly, expire lapsed credentials and enrollments and send reminders ahead of expiry
    Given these Credentials:
      | Person    | Credential Name | Status | Expires On     |
      | Ana Ruiz  | First Aid Card  | Valid  | yesterday      |
      | Ben Cole  | Safe Lifting    | Valid  | in 30 days     |
      | Cara Diaz | Food Handler    | Valid  | in 6 months    |
      | Dev Shah  | CPR             | Failed | 2 months ago   |
    And Ana's "Safe Lifting" Course Enrollment is "Passed" with Expires On yesterday
    When the system expires credentials as of today
    Then Ana's "First Aid Card" Credential has Status "Expired"
    And Ana's "Safe Lifting" enrollment has Status "Expired"
    And a "Credential expired" email (PW_Proof_Expired) is queued for Ana
    And Ben's "Safe Lifting" Credential is still "Valid" and a "Credential expiring soon" email (PW_Proof_Expiring) is queued for Ben
    And Cara's Credential is still "Valid" and no email is queued for Cara
    And Dev's Credential is still "Failed"
    And the answer is 2, the number of records expired

  @card:TRN-002 @api @op:Training.expireCredentials @system
  Scenario: An expired credential blocks sign-ups that need it
    Given a role "Warehouse Lift" with a blocking Requirement for the "Safe Lifting" course
    And a shift "Warehouse Lift" that starts in 3 days
    And a volunteer "Ana Ruiz" whose "Safe Lifting" Credential is "Valid" with Expires On yesterday
    When the system expires credentials as of today
    Then Ana's Credential has Status "Expired"
    And Eligibility.checkEligibility for Ana and "Warehouse Lift" answers eligible false with reason ExpiredCredential

  @card:TRN-002 @api @op:Training.expireCredentials @system @bulk
  Scenario: The nightly credential expiry job expires 200 credentials in one batch
    Given 200 Valid Credentials with Expires On yesterday, each for a different volunteer
      """
      Job = PW_CredentialExpiryJob (nightly 02:30, batch size 200)
      """
    When PW_CredentialExpiryJob runs one batch of 200 credentials
    Then all 200 Credentials have Status "Expired"
    And 200 "Credential expired" emails (PW_Proof_Expired) are queued
    And the batch stays within the budget of Training.expireCredentials: 3 SOQL queries, 3 DML statements, and 8000 ms of CPU

  @card:TRN-002 @api @op:Training.uploadCredential @guest @bulk
  Scenario: An upload near the size limit stays inside the heap budget
    Given a volunteer "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana uploads a 1.9 MB file "first-aid-scan.pdf" as a "Certification" named "First Aid Card"
    Then Ana has a Pending Credential with a proof file
    And the call stays within 2 SOQL queries, 3 DML statements, 1500 ms of CPU, and 6000 KB of heap

  # ---------------------------------------------------------------------------------------------
  # TRN-003 Build a training course (Console wizard)
  # ---------------------------------------------------------------------------------------------

  @card:TRN-003 @api @ui @op:Training.saveCourse @op:Training.listCourses
  Scenario: A coordinator publishes a course with a three-question quiz
    Given a coordinator has the Console open on New Course
      """
      {{org}}/lightning/n/PW_Console#/training/new
      """
    When the coordinator names the course "Safe Lifting", adds a video link, adds three quiz questions with their right answers, sets the passing score to 80, presses the blue button on each step, and presses Publish on the review step
    Then the review step read back "Safe Lifting, video, 3 questions, pass at 80%" before Publish
    And the Training list shows "Safe Lifting" with 3 questions and 0 enrolled
    And a Course "Safe Lifting" exists with Passing Score 80, Active true, and 3 Quiz Questions
    And the screen offers Enroll people as the next step

  @card:TRN-003 @api @ui @op:Training.saveCourse @negative
  Scenario: A course needs a passing score before it is published
    Given a coordinator has the Console open on New Course
    When the coordinator names the course "Safe Lifting", adds three quiz questions, leaves the passing score empty, and presses the blue button on the Quiz step
    Then the Quiz step shows the message for "PW_Error_Trn_No_Min_Score"
    And the wizard stays on the Quiz step
    And no Course is saved

  @card:TRN-003 @api @ui @op:Training.saveCourse @negative
  Scenario: A quiz course with no questions says what to fix
    Given a coordinator has the Console open on New Course
    When the coordinator names the course "Food Safety Quiz", picks Quiz Only as the delivery, adds no questions, sets the passing score to 80, and presses Publish
    Then the step shows the message for "PW_Error_Trn_No_Questions"
    And no Course is saved

  @card:TRN-008 @api @ui @op:People.listPeople @op:Training.enrollInCourse @op:Training.listCourseRoster
  Scenario: A coordinator enrolls volunteers found by name
    Given a coordinator has the Console open on the course "Safe Lifting"
    And volunteers "Ana Ruiz" and "Ben Cole", not enrolled
    When the coordinator clicks Enroll people, types "Ruiz", picks Ana, types "Cole", picks Ben, and presses the blue Enroll button
    Then Ana and Ben each have an Enrollment in "Safe Lifting" with Status "Enrolled"
    And the roster lists them by name, from Training.listCourseRoster

  @card:TRN-008 @api @ui @op:Training.listCourseRoster @op:Training.recordCourseResults
  Scenario: A coordinator records in-person results for a class
    Given a coordinator has the Console open on Training
    And an in-person course "First Aid Basics" with Valid For (Months) 24
    And volunteers "Ana Ruiz", "Ben Cole", and "Cara Diaz" Enrolled in it
    When the coordinator opens "First Aid Basics", clicks Record results, marks Ana and Ben Passed and Cara Failed with today's date, and saves
    Then the course shows 3 enrolled and 2 passed
    And Ana and Ben each have a Valid Credential for "First Aid Basics" expiring in 24 months
    And Cara's enrollment is "Failed" and she has no Credential

  @card:TRN-008 @api @ui @op:Training.enrollInCourse @negative
  Scenario: Enrolling into a removed course says what happened
    Given a coordinator has the Console open on Training
    And a course "Old Course" that another coordinator deletes while the Enroll people box is open
    When the coordinator picks Ana in the Enroll people box and confirms
    Then the step shows the message for "PW_Error_Not_Found"
    And no Course Enrollment is created

  @card:TRN-003 @api @ui @op:Setup.saveWizardDraft
  Scenario: Stop keeps the course as a draft and the wizard opens where it stopped
    Given a coordinator has the Console open on New Course
    When the coordinator names the course "Safe Lifting", goes on to the Quiz step, and presses Stop
    Then a Wizard Draft for the course wizard is saved at the Quiz step through Setup.saveWizardDraft
    And Home lists an unfinished wizard for "Safe Lifting"
    And opening it again shows the Quiz step with the name already filled in
    And no Course is saved yet, because Save on the review step is what publishes it

  @card:TRN-008 @api @ui @op:Training.listCourseRoster @op:Training.grantQuizTries
  Scenario: A coordinator gives a volunteer more quiz tries from the course
    Given a coordinator has the Console open on the course "Safe Lifting"
    And "Ana Ruiz" used all 3 quiz tries and did not pass
    When the coordinator ticks Ana in the enrolled list and clicks Give more tries
    Then Ana's row shows Status "Enrolled" and 0 tries used
    And the screen says Ana can take the quiz again

  @card:TRN-003 @ui @op:Training.listCourses @bulk
  Scenario: A list of 200 courses stays usable
    Given a coordinator has the Console open on Training
    And the org has 200 courses
    When the coordinator opens the course list
    Then the list shows the courses a page at a time, sorted by name
    And the coordinator can reach every page and every row with the keyboard alone

  @card:TRN-003 @ui @a11y
  Scenario: The New Course wizard works with the keyboard alone
    Given a coordinator has the Console open on New Course
    When the coordinator builds and publishes a course using only the keyboard, giving only the required answers and pressing only the blue button
    Then the wizard reaches Publish
    And every control is reachable with Tab and shows a visible focus ring, and Back is a plain link
    And axe finds no WCAG 2.1 AA violations on any step

  # ---------------------------------------------------------------------------------------------
  # TRN-004 Check uploaded credentials (Console screen)
  # ---------------------------------------------------------------------------------------------

  @card:TRN-004 @api @ui @op:Training.listCredentialsToVerify @op:Training.decideCredentials
  Scenario: A coordinator approves a first aid card with an expiry date
    Given a coordinator has the Console open on Credentials to check
      """
      {{org}}/lightning/n/PW_Console#/training/credentials
      """
    And "Ana Ruiz" uploaded a Pending "First Aid Card" with a proof file and no expiry date
    When the coordinator clicks Ana's row, looks at the file, sets the expiry date to one year from today, and clicks Approve
    Then Ana's "First Aid Card" leaves the list
    And Ana's Credential has Status "Valid", Expires On one year from today, and Verified By the coordinator
    And a "Credential approved" email (PW_Proof_Approved) is queued for Ana

  @card:TRN-004 @api @ui @op:Training.decideCredentials @negative
  Scenario: A rejected credential needs a reason
    Given a coordinator has the Console open on Credentials to check
    And "Ben Cole" uploaded a Pending "Food Handler" card
    When the coordinator clicks Ben's row and clicks Reject without typing a reason
    Then the step shows the message for "PW_Error_Validation" beside the reason box
    And Ben's Credential is still "Pending" and still in the list
    And no email is queued for Ben

  @card:TRN-004 @api @ui @op:Training.decideCredentials
  Scenario: An approved credential counts for eligibility
    Given a coordinator has the Console open on Credentials to check
    And a role "Kitchen Helper" with a blocking Requirement of Type "Certification" and Credential Name "Food Handler"
      """
      PW_Requirement__c (PW_Requirement_Type__c = Certification, PW_Qualification_Name__c = Food Handler, PW_Blocking__c = true), linked by PW_Role_Requirement__c
      """
    And a shift "Kitchen Helper" that starts in 3 days
    And "Ben Cole" uploaded a Pending "Food Handler" card, so Eligibility.checkEligibility blocks him from the shift
    When the coordinator approves Ben's "Food Handler" card with an expiry date next year
    Then Ben's Credential has Status "Valid"
    And Eligibility.checkEligibility for Ben and "Kitchen Helper" now answers eligible true
    And Ben can sign up for "Kitchen Helper" in the portal

  @card:TRN-004 @api @ui @op:Training.decideCredentials @negative
  Scenario: Approving more than 200 credentials at once says to pick fewer
    Given a coordinator has the Console open on Credentials to check
    And 201 Pending Credentials
    When the coordinator selects all 201 and clicks Approve
    Then the step shows the message for "PW_Error_Too_Many"
    And every Credential is still "Pending"

  @card:TRN-004 @ui @op:Training.listCredentialsToVerify @bulk
  Scenario: A list of 200 credentials to check stays usable
    Given a coordinator has the Console open on Credentials to check
    And 200 Pending Credentials
    When the coordinator opens the list
    Then the list shows the credentials a page at a time, oldest upload first
    And the coordinator can reach every page and every row with the keyboard alone

  @card:TRN-004 @ui @a11y
  Scenario: Credentials to check works with the keyboard alone
    Given a coordinator has the Console open on Credentials to check
    When the coordinator opens a row, previews the file, and approves it using only the keyboard
    Then every control is reachable with Tab and shows a visible focus ring
    And the file preview has a text alternative
    And axe finds no WCAG 2.1 AA violations on the list, the preview, or the Approve box

  # ---------------------------------------------------------------------------------------------
  # TRN-005 Take a training course (portal page)
  # ---------------------------------------------------------------------------------------------

  @card:TRN-005 @api @ui @op:Training.listMyCourses @op:Training.getQuiz @op:Training.submitQuiz @guest
  Scenario: A volunteer passes a quiz and the course is complete
    Given a course "Safe Lifting" with a video, 3 quiz questions, Passing Score 60, and Valid For (Months) 12
    And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting"
    And Ana is signed in to the portal
    When Ana clicks Training, opens "Safe Lifting", takes the quiz with all 3 answers right, and taps Send
      """
      {{site}}/#/training
      """
    Then Ana sees that she passed with 100%
    And "Safe Lifting" shows as complete, with an expiry date 12 months from today
    And Ana has a Valid Credential for "Safe Lifting"
    And none of the quiz pages ever received the right answers before she sent hers

  @card:TRN-005 @api @ui @op:Training.getQuiz @op:Training.submitQuiz @guest
  Scenario: A failed quiz can be tried again
    Given a course "Safe Lifting" with 3 quiz questions and Passing Score 60
    And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting"
    And Ana is signed in to the portal
    And Ana took the quiz once and got 1 of 3 right
    When Ana taps Try again, answers all 3 right, and taps Send
    Then Ana sees that she passed
    And her enrollment has Status "Passed" and Attempts 2
    And Ana has a Valid Credential for "Safe Lifting"

  @card:TRN-005 @api @ui @op:Training.submitQuiz @guest @negative
  Scenario: A quiz with a missing answer says what to fix
    Given a course "Safe Lifting" with 3 quiz questions
    And a volunteer "Ana Ruiz" Enrolled in "Safe Lifting"
    And Ana is signed in to the portal with the quiz open
    When Ana answers 2 of the 3 questions and taps Send
    Then the step shows the message for "PW_Error_Trn_Answers_Missing"
    And her enrollment still has Attempts 0

  @card:TRN-005 @api @ui @op:Training.getQuiz @guest @negative
  Scenario: A closed quiz says it is not open
    Given a volunteer "Ana Ruiz" whose "Safe Lifting" enrollment has Status "Expired"
    And Ana is signed in to the portal
    When Ana clicks Training and opens the quiz for "Safe Lifting"
    Then the step shows the message for "PW_Error_Trn_Quiz_Closed"

  @card:TRN-005 @api @ui @op:Training.uploadCredential @op:Training.listMyCredentials @guest
  Scenario: A volunteer uploads a first aid card
    Given a volunteer "Ana Ruiz"
    And Ana is signed in to the portal
    When Ana clicks Upload on Training, picks the type "Certification", names it "First Aid Card", sets the dates, picks a 200 KB photo "first-aid.jpg", and taps Send
    Then Ana sees "First Aid Card" in her credentials as waiting for a check
    And Ana has a Pending Credential "First Aid Card" with a proof file
    And the coordinator's Credentials to check list includes it

  @card:TRN-005 @api @ui @op:Training.uploadCredential @guest @negative
  Scenario: A file that is too big says to pick a smaller one
    Given Ana is signed in to the portal with the Upload box open
    When Ana picks a 2.5 MB file and taps Send
    Then the step shows the message for "PW_Error_Trn_File_Too_Big"
    And no Credential is saved

  @card:TRN-005 @api @ui @op:Training.uploadCredential @guest @negative
  Scenario: An upload with no name says what to fix
    Given Ana is signed in to the portal with the Upload box open
    When Ana picks a 200 KB file, leaves the name empty, and taps Send
    Then the step shows the message for "PW_Error_Validation"
    And no Credential is saved

  @card:TRN-005 @ui @guest @security
  Scenario: Training sends a signed-out visitor to Sign in
    Given nobody is signed in to the portal
    When a visitor opens Training
    Then the portal shows Sign in
    And no signed-in operation is called

  @card:TRN-005 @ui @op:Training.listMyCourses @guest @negative @security
  Scenario: An expired session on Training goes back to Sign in
    Given Ana is signed in to the portal
    And Ana's session expires while Training is open
    When Ana reloads Training
    Then listMyCourses answers status 401
    And the portal clears the stored session and shows Sign in, with the message for "PW_Error_Not_Authorized"
    And the session key never appears in the page address, in the browser history, or in a log line

  @card:TRN-005 @ui @op:Training.listMyCourses @guest @bulk
  Scenario: A list of 200 courses in My training stays usable
    Given a volunteer "Ana Ruiz" enrolled in 200 courses
    And Ana is signed in to the portal
    When Ana clicks Training
    Then the list shows her courses a page at a time, courses to take first
    And Ana can reach every page and every course with the keyboard alone

  @card:TRN-005 @ui @guest @a11y
  Scenario: Training works on a phone, zoomed in, and with the keyboard alone
    Given Ana is signed in to the portal
    When Ana opens Training, a quiz, and the Upload box at 320 pixels wide, and again with the browser zoomed to 200%
    Then nothing is cut off and nothing scrolls sideways
    And every control is reachable with Tab and shows a visible focus ring
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------------------------
  # TRN-007 Training service: course roster
  # ---------------------------------------------------------------------------------------------

  @card:TRN-007 @api @op:Training.listCourseRoster
  Scenario: The roster of a course, sorted by name
    Given a course "Safe Lifting" with a quiz
    And "Ben Cole" Passed it on the 3rd try last week with score 90, and "Ana Ruiz" is Enrolled with no tries
    And a coordinator with the PW_Coordinator permission set group
    When the coordinator calls Training.listCourseRoster for "Safe Lifting"
    Then the answer has 2 CourseEnrollmentViews: "Ana Ruiz" (Enrolled, 0 attempts) and then "Ben Cole" (Passed, score 90, 3 attempts, passedOn last week)
    And the call stays within 2 SOQL queries and 0 DML statements

  @card:TRN-007 @api @op:Training.listCourseRoster @negative
  Scenario: Course roster is refused for a course that does not exist
    Given a coordinator with the PW_Coordinator permission set group
    When the coordinator calls Training.listCourseRoster for a course Id that was deleted
    Then the call is refused with "PW_Error_Not_Found"
