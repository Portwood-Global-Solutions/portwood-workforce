# Acceptance scenarios for the Incidents module (INC).
# Contract: score/contracts/incidents.yaml. Cards: score/tasks/inc.yaml.
# Tags and step conventions: score/acceptance/README.md.

@module:inc
Feature: Safety incidents and volunteer surveys
  Staff and shift leads report injuries, behavior issues, and near misses. The safety contacts are
  told, and the safety officer's follow-up is tracked until the incident is closed. After a shift or event, the people
  who came get a short survey, and coordinators see an average rating per program or lead.

  # ---------------------------------------------------------------------------
  # INC-001: Safety part (PW_IncidentsSafetyService)
  # ---------------------------------------------------------------------------

  @card:INC-001 @api @op:Incidents.reportIncident
  Scenario: File an incident from the Console and tell the safety contact
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    When "Casey Coordinator" calls Incidents.reportIncident with:
      """json
      {
        "draft": {
          "shiftId": "{Shift Saturday Sort}",
          "occurredAt": "{30 minutes ago}",
          "kind": "Injury",
          "severity": "High",
          "anyoneHurt": "Yes",
          "description": "A volunteer cut a hand on a box cutter.",
          "whatWasDone": "Cleaned the cut and put on a bandage. Replaced the box cutters with safety cutters."
        }
      }
      """
    Then the call succeeds and returns an IncidentView with:
      | field          | value         |
      | kind           | Injury        |
      | severity       | High          |
      | status         | Open          |
      | shiftName      | Saturday Sort |
    And one Incident (PW_Incident__c) is saved with:
      | field                            | value                                   |
      | Type (PW_Incident_Type__c)       | Injury                                  |
      | Severity (PW_Severity__c)        | High                                    |
      | Status (PW_Status__c)            | Open                                    |
      | Shift (PW_Shift__c)              | Saturday Sort                           |
      | What Happened (PW_Description__c) | A volunteer cut a hand on a box cutter. |
    And a Message with template "PW_Incident_Alert" is logged for staff recipient "Sam Safety" with Related Record ID set to the new Incident
    And "Casey Coordinator" sees the new Incident in Incidents.listIncidents without What Happened or What Was Done

  @card:INC-001 @api @op:Incidents.reportIncident @negative
  Scenario: Report incident is refused when required answers are missing
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    When "Casey Coordinator" calls Incidents.reportIncident with a draft that has no occurredAt and no description
    Then the call is refused with "PW_Error_Validation"
    And no Incident is saved
    And no Message is logged

  @card:INC-001 @api @op:Incidents.reportIncident @negative @security
  Scenario: Report incident runs in user mode
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    When "Una Unlisted" calls Incidents.reportIncident with a complete draft for Shift "Saturday Sort"
    Then the call is refused
    And no Incident is saved

  @card:INC-001 @api @op:Incidents.reportLedIncident @lead
  Scenario: A shift lead files an incident for a shift they lead
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And Shift "Saturday Sort" has Lead Volunteer "Leo Lead"
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" posts to portwood/v1/incidents/reportLedIncident with:
      """json
      {
        "draft": {
          "shiftId": "{Shift Saturday Sort}",
          "occurredAt": "{20 minutes ago}",
          "kind": "Near Miss",
          "severity": "Medium",
          "anyoneHurt": "No",
          "description": "A pallet tipped but nobody was near it."
        }
      }
      """
    Then the answer is HTTP 200 with an IncidentView whose status is "Open"
    And one Incident is saved with Shift "Saturday Sort", Severity "Medium", and Reported By "Leo Lead"
    And a Message is logged for "Sam Safety" with Related Record ID set to the new Incident

  @card:INC-001 @api @op:Incidents.reportLedIncident @lead @negative
  Scenario: A shift lead cannot file an incident for a shift they do not lead
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And a Shift "Sunday Sort" for Role "Sorter" with Lead Volunteer "Rita Other"
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" posts to portwood/v1/incidents/reportLedIncident with a complete draft for Shift "Sunday Sort"
    Then the answer is HTTP 400 with label key "PW_Error_Hrs_Not_Your_Shift"
    And no Incident is saved

  @card:INC-001 @api @op:Incidents.reportLedIncident @lead @negative @security
  Scenario: A shift lead cannot name a person outside their shift as involved
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And Shift "Saturday Sort" has Lead Volunteer "Leo Lead"
    And a volunteer "Pat Stranger" with no Assignment on Shift "Saturday Sort"
    And "Leo Lead" has a portal session with Sign-In Type "Lead"
    When "Leo Lead" posts to portwood/v1/incidents/reportLedIncident with a complete draft for Shift "Saturday Sort" whose involvedContactId is "Pat Stranger"
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no Incident is saved

  @card:INC-001 @api @op:Incidents.reportLedIncident @lead @negative @security
  Scenario: Incidents safety refuses a missing, expired, or forged session
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Leo Lead" with Lead Volunteer checked
    And Shift "Saturday Sort" has Lead Volunteer "Leo Lead"
    And these cases, each tried on its own:
      | session                                                        |
      | no session                                                     |
      | a blank session                                                |
      | a portal session with Sign-In Type "Lead" that expired 1 minute ago |
      | a portal session with Sign-In Type "Lead" that was revoked     |
      | a forged session key that matches no Portal Session            |
      | a portal session with Sign-In Type "Magic Link" (no lead scope) |
    And "Leo Lead" has the case's session
    When the portal posts to portwood/v1/incidents/reportLedIncident with that session and a complete draft for Shift "Saturday Sort"
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no query ran in the Incidents service
    And no Incident is saved

  @card:INC-001 @api @op:Incidents.listIncidents
  Scenario: Incidents for staff and the safety officer
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And these Incidents:
      | Type      | Severity | Status        | Happened At  |
      | Injury    | High     | Open          | 2 days ago   |
      | Near Miss | Low      | Closed        | 10 days ago  |
      | Behavior  | Medium   | Investigating | 1 day ago    |
    When "Sam Safety" calls Incidents.listIncidents with:
      """json
      { "filter": { "statuses": ["Open", "Investigating"], "severities": [] } }
      """
    Then the call succeeds and returns 2 IncidentViews
    And none of them has status "Closed"

  @card:INC-001 @api @op:Incidents.listIncidents @negative
  Scenario: List incidents is refused when the date range ends before it starts
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    When "Sam Safety" calls Incidents.listIncidents with a range from 1 day ago to 5 days ago
    Then the call is refused with "PW_Error_Validation"

  @card:INC-001 @api @op:Incidents.updateIncident
  Scenario: Record follow-up and move an incident toward closed
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And an Incident "INC-A" with Status "Open" and Severity "High"
    When "Sam Safety" calls Incidents.updateIncident with:
      """json
      {
        "followUp": {
          "incidentId": "{Incident INC-A}",
          "status": "Investigating",
          "followUpNote": "Called the volunteer. The cut is healing.",
          "followUpDue": "{7 days from today}"
        }
      }
      """
    Then the call succeeds and returns an IncidentView with status "Investigating"
    And Incident "INC-A" has Status "Investigating" and Follow Up On 7 days from today
    And the Status field history on Incident "INC-A" shows "Open" changed to "Investigating"

  @card:INC-001 @api @op:Incidents.updateIncident @negative
  Scenario: Update incident is refused for an Id that is not an incident
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    When "Sam Safety" calls Incidents.updateIncident with an incidentId of a deleted Incident
    Then the call is refused with "PW_Error_Not_Found"

  @card:INC-001 @api @op:Incidents.updateIncident @negative @security
  Scenario: Only a safety officer follows up an incident
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And an Incident "INC-A" with Status "Open" reported by "Casey Coordinator"
    When "Casey Coordinator" calls Incidents.updateIncident for Incident "INC-A" with Status "Closed" and Outcome "Resolved"
    Then the call is refused with "PW_Error_Not_Authorized"
    And Incident "INC-A" still has Status "Open"

  @card:INC-001 @api @op:Incidents.updateIncident @negative
  Scenario: Update incident is refused when closing without an outcome
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And an Incident "INC-A" with Status "Investigating"
    When "Sam Safety" calls Incidents.updateIncident for Incident "INC-A" with Status "Closed", a follow-up note, and no outcome
    Then the call is refused with "PW_Error_Inc_Needs_Outcome"
    And Incident "INC-A" still has Status "Investigating"

  @card:INC-001 @api @op:Incidents.updateIncident
  Scenario: Follow-up notes are added above the earlier ones
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And an Incident "INC-A" with Status "Open" and Follow-Up Notes holding one note from last week
    When "Sam Safety" calls Incidents.updateIncident for Incident "INC-A" with the follow-up note "Volunteer is back at work."
    Then Incident "INC-A" has Follow-Up Notes starting with today's date, "Sam Safety", and "Volunteer is back at work."
    And the note from last week is still there, unchanged, below it

  @card:INC-001 @api @op:Incidents.notifySafetyContacts @system
  Scenario: Tell the safety contacts about new or escalated incidents, by email and in-app notification
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Sid Safety" with the "Portwood Safety Officer" permission set group
    And an Incident "INC-B" with Severity "Critical"
    When the system calls Incidents.notifySafetyContacts with the Id of Incident "INC-B"
    Then the call returns 2
    And a Message with Channel "Email" and template "PW_Incident_Alert" is logged for staff recipients "Sam Safety" and "Sid Safety" with Related Record ID set to Incident "INC-B"
    And a Salesforce in-app notification about Incident "INC-B" is sent to "Sam Safety" and "Sid Safety"

  @card:INC-001 @api @op:Incidents.notifySafetyContacts @system @negative
  Scenario: Notify safety contacts is refused when nobody gets incident alerts
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And no active user has the "Portwood Safety Officer" permission set group
    And the Portwood Settings Safety Inbox is blank
    And an Incident "INC-C" with Severity "High"
    When the system calls Incidents.notifySafetyContacts with the Id of Incident "INC-C"
    Then the call is refused with "PW_Error_Inc_No_Safety_Contact"
    And no Message is logged

  @card:INC-001 @api @op:Incidents.notifySafetyContacts @system @bulk
  Scenario: Notify safety contacts for 200 incidents in one call
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And 200 Incidents with Severity "High"
    When the system calls Incidents.notifySafetyContacts with the Ids of all 200 Incidents
    Then the call uses at most 3 SOQL queries, 1 DML statement, and 1500 ms of CPU
    And every Incident has a Message logged for staff recipient "Sam Safety"

  # ---------------------------------------------------------------------------
  # INC-002: Surveys part (PW_IncidentsSurveysService)
  # ---------------------------------------------------------------------------

  @card:INC-002 @api @op:Incidents.listMySurveys @guest
  Scenario: Surveys waiting for the signed-in volunteer
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Ava Reed"
    And "Ava Reed" has an Assignment on a Shift "Friday Pack" that ended yesterday with Status "Completed"
    And "Ava Reed" has an Assignment on a Shift "Thursday Pack" that ended 2 days ago with Status "Completed" and a Survey Response already saved
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/incidents/listMySurveys
    Then the answer is HTTP 200 with 1 SurveyPrompt
    And that SurveyPrompt has subjectKind "Shift" and subjectName "Friday Pack"

  @card:INC-002 @api @op:Incidents.submitSurvey @guest
  Scenario: Store the signed-in volunteer's rating for a shift or event they served
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Ava Reed"
    And "Ava Reed" has an Assignment on a Shift "Friday Pack" in Program "Food Bank" that ended yesterday with Status "Completed"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/incidents/submitSurvey with:
      """json
      { "input": { "subjectId": "{Shift Friday Pack}", "rating": 5, "comment": "Great team." } }
      """
    Then the answer is HTTP 200 with a SubmitResult whose accepted is true
    And one Survey Response (PW_Survey_Response__c) is saved with:
      | field                      | value                   |
      | Person (PW_Contact__c)     | Ava Reed                |
      | Assignment (PW_Booking__c) | Ava Reed on Friday Pack |
      | Program (PW_Program__c)    | Food Bank               |
      | Rating (PW_Rating__c)      | 5                       |
      | Comments (PW_Comments__c)  | Great team.             |
      | Submitted On (PW_Submitted_On__c) | now              |

  @card:INC-002 @api @op:Incidents.submitSurvey @guest @negative
  Scenario: Submit survey is refused: You already answered this survey. Thank you!
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Ava Reed"
    And "Ava Reed" has an Assignment on a Shift "Friday Pack" that ended yesterday with Status "Completed"
    And "Ava Reed" already saved a Survey Response with Rating 4 for Shift "Friday Pack"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/incidents/submitSurvey with rating 2 for Shift "Friday Pack"
    Then the answer is HTTP 400 with label key "PW_Error_Inc_Already_Answered"
    And "Ava Reed" still has exactly one Survey Response for Shift "Friday Pack", with Rating 4

  @card:INC-002 @api @op:Incidents.submitSurvey @guest @negative
  Scenario: Submit survey is refused: Pick a rating from 1 to 5
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Ava Reed"
    And "Ava Reed" has an Assignment on a Shift "Friday Pack" that ended yesterday with Status "Completed"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    And these cases, each tried on its own:
      | rating |
      | 0      |
      | 6      |
      | -1     |
    When "Ava Reed" posts to portwood/v1/incidents/submitSurvey with rating the case's rating for Shift "Friday Pack"
    Then the answer is HTTP 400 with label key "PW_Error_Inc_Bad_Rating"
    And no Survey Response is saved

  @card:INC-002 @api @op:Incidents.submitSurvey @guest @negative @security
  Scenario: A volunteer cannot rate a shift they did not serve
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Ava Reed"
    And a Shift "Other Team Pack" that ended yesterday with no Assignment for "Ava Reed"
    And "Ava Reed" has a portal session with Sign-In Type "Magic Link"
    When "Ava Reed" posts to portwood/v1/incidents/submitSurvey with rating 5 for Shift "Other Team Pack"
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no Survey Response is saved

  @card:INC-002 @api @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest @negative @security
  Scenario: Incidents surveys refuses a missing, expired, or forged session
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Ava Reed"
    And these cases, each tried on its own:
      | operation     | session                                                                |
      | listMySurveys | no session                                                             |
      | listMySurveys | a blank session                                                        |
      | listMySurveys | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
      | listMySurveys | a portal session with Sign-In Type "Magic Link" that was revoked       |
      | listMySurveys | a forged session key that matches no Portal Session                    |
      | submitSurvey  | no session                                                             |
      | submitSurvey  | a portal session with Sign-In Type "Magic Link" that expired 1 minute ago |
      | submitSurvey  | a forged session key that matches no Portal Session                    |
      | submitSurvey  | a portal session with Sign-In Type "Kiosk" (no self scope)             |
    And "Ava Reed" has the case's session
    When the portal posts to portwood/v1/incidents/the case's operation with that session
    Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
    And no query ran in the Incidents service

  @card:INC-002 @api @op:Incidents.getSatisfaction
  Scenario: Average ratings per program or lead, small groups hidden
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And the Portwood Settings Small Group Size is 10
    And a Program "Tutoring" with Status "Active"
    And 12 Survey Responses for Program "Food Bank" with Ratings averaging 4.5 submitted this month
    And 3 Survey Responses for Program "Tutoring" submitted this month
    When "Casey Coordinator" calls Incidents.getSatisfaction with:
      """json
      { "query": { "range": { "startDate": "{first day of this month}", "endDate": "{today}" }, "groupBy": "Program", "programIds": [] } }
      """
    Then the call succeeds and returns these SatisfactionRows:
      | groupName | responses | averageRating | suppressed |
      | Food Bank | 12        | 4.5           | false      |
      | Tutoring  | 3         |               | true       |

  @card:INC-002 @api @op:Incidents.getSatisfaction @negative
  Scenario: Get satisfaction is refused when the range is missing
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    When "Casey Coordinator" calls Incidents.getSatisfaction with no range and groupBy "Program"
    Then the call is refused with "PW_Error_Validation"

  @card:INC-002 @api @op:Incidents.getSatisfaction @negative @security
  Scenario: Get satisfaction runs in user mode
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a staff user "Una Unlisted" with no Portwood permission set
    And 12 Survey Responses for Program "Food Bank" submitted this month
    When "Una Unlisted" calls Incidents.getSatisfaction for this month grouped by "Program"
    Then the call returns no rows or is refused

  @card:INC-002 @api @op:Incidents.sendSurveyInvites @system
  Scenario: After shifts and events end, email the survey link to people who came
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Ava Reed" with an Assignment on Shift "Saturday Sort" with Status "Completed"
    And a volunteer "Ben Ortiz" with an Assignment on Shift "Saturday Sort" with Status "No Show"
    And a volunteer "Cy Lane" with an Assignment on Shift "Saturday Sort" with Status "Cancelled"
    And Shift "Saturday Sort" ended 1 hour ago
    When the system calls Incidents.sendSurveyInvites with asOf now
    Then the call returns 1
    And a Message is logged for "Ava Reed" with Related Record ID set to Shift "Saturday Sort"
    And no Message is logged for "Ben Ortiz" or "Cy Lane"

  @card:INC-002 @api @op:Incidents.sendSurveyInvites @system
  Scenario: Survey invites are sent only once
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Ava Reed" with an Assignment on Shift "Saturday Sort" with Status "Completed"
    And Shift "Saturday Sort" ended 1 hour ago
    And the system already called Incidents.sendSurveyInvites with asOf now
    When the system calls Incidents.sendSurveyInvites again an hour later
    Then the call returns 0
    And "Ava Reed" has exactly one Message with template "PW_Survey_Invite" for Shift "Saturday Sort"
    And her Assignment on Shift "Saturday Sort" has Survey Sent On set

  @card:INC-002 @api @op:Incidents.sendSurveyInvites @system @bulk
  Scenario: The survey invite job handles 200 people in one batch
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And 200 volunteers each with an Assignment with Status "Completed" on Shifts that ended in the last hour
    When PW_SurveyInviteJob runs one batch of 200
    Then the batch uses at most 4 SOQL queries, 1 DML statement, and 5000 ms of CPU
    And 200 survey invite Messages are logged

  # ---------------------------------------------------------------------------
  # INC-003: Report and follow up an incident (Console screen "incidents")
  # ---------------------------------------------------------------------------

  @card:INC-003 @api @ui @op:Incidents.listIncidents @op:Incidents.reportIncident @op:Incidents.updateIncident
  Scenario: A coordinator reports an injury and the safety contact is told
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/incidents", starts Report an incident, answers only the required steps for an Injury with Severity "High" on Shift "Saturday Sort", and clicks the blue button on the review step
    Then the incidents list shows the new Incident at the top with Severity "High" and Status "Open"
    And one Incident is saved with Type "Injury" and Shift "Saturday Sort"
    And a Message is logged for "Sam Safety" with Related Record ID set to the new Incident

  @card:INC-003 @ui @op:Incidents.reportIncident @negative
  Scenario: Report an incident shows a plain-words error on the step
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And "Casey Coordinator" is signed in to the Console
    And Incidents.reportIncident is set to fail with "PW_Error_Validation"
    When "Casey Coordinator" finishes the Report an incident wizard
    Then the step shows "Something needs a fix. Check the answers marked in red."
    And the wizard stays open with the answers kept

  @card:INC-003 @api @ui @op:Incidents.listIncidents @op:Incidents.reportIncident @op:Incidents.updateIncident
  Scenario: Follow-up notes keep their history
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And an Incident "INC-A" with Status "Open"
    And "Sam Safety" is signed in to the Console
    When "Sam Safety" opens Incident "INC-A" at "#/incidents", adds the follow-up note "Called the volunteer.", sets Status "Investigating", and saves; then adds the note "Volunteer is back at work." and sets Status "Closed"
    Then the incident shows both follow-up notes, newest first, each with its date and author
    And the Status field history on Incident "INC-A" shows "Open" to "Investigating" to "Closed"

  @card:INC-003 @ui @op:Incidents.listIncidents @op:Incidents.reportIncident @op:Incidents.updateIncident @security
  Scenario: Only the safety officer sees private details
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And an Incident "INC-A" with What Happened "Cut on left hand" and Needed Medical Care checked, reported by "Casey Coordinator"
    When "Casey Coordinator" and then "Sam Safety" open Incident "INC-A" in the Console at "#/incidents"
    Then each of them sees this on Incident "INC-A":
      | user              | Type, Severity, Status | What Happened    | Needed Medical Care |
      | Casey Coordinator | shown                  | hidden           | hidden              |
      | Sam Safety        | shown                  | Cut on left hand | checked             |

  @card:INC-003 @ui @op:Incidents.listIncidents @op:Incidents.reportIncident @op:Incidents.updateIncident @bulk @a11y
  Scenario: The incidents list stays usable with 200 incidents
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And 200 Incidents with mixed Severity
    When "Sam Safety" opens the Console at "#/incidents"
    Then the list is paged, sorted by Severity with Critical first, and every row is reachable by keyboard

  @card:INC-003 @ui @op:Incidents.listIncidents @op:Incidents.reportIncident @op:Incidents.updateIncident @a11y
  Scenario: The incidents screen works by keyboard only
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    When "Sam Safety" opens the Console at "#/incidents" and uses only the keyboard
    Then every control is reachable with visible focus
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # INC-004: See how volunteers feel (Console screen "satisfaction")
  # ---------------------------------------------------------------------------

  @card:INC-004 @api @ui @op:Incidents.getSatisfaction
  Scenario: A coordinator sees the score for one program
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And 12 Survey Responses for Program "Food Bank" with Ratings averaging 4.5 submitted this month
    And "Casey Coordinator" is signed in to the Console
    When "Casey Coordinator" opens the Console at "#/surveys" and picks Program "Food Bank" and this month
    Then the screen shows "Food Bank" with an average of 4.5 from 12 answers

  @card:INC-004 @ui @op:Incidents.getSatisfaction
  Scenario: Comments show without names when people asked
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And 12 Survey Responses for Program "Food Bank" submitted this month
    And one of them, from "Ava Reed", has Comments "Loved it" and asked to stay anonymous
    When "Casey Coordinator" opens the Console at "#/surveys" for Program "Food Bank"
    Then the comment "Loved it" is shown
    And the name "Ava Reed" is not shown next to it

  @card:INC-004 @api @ui @op:Incidents.getSatisfaction
  Scenario: A program with few answers says so
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And the Portwood Settings Small Group Size is 10
    And a Program "Tutoring" with 3 Survey Responses this month
    When "Casey Coordinator" opens the Console at "#/surveys" for Program "Tutoring"
    Then the screen says there are too few answers to show a score
    And no average is shown for "Tutoring"

  @card:INC-004 @ui @op:Incidents.getSatisfaction @negative
  Scenario: The satisfaction screen shows a plain-words error
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And Incidents.getSatisfaction is set to fail with "PW_Error_Validation"
    When "Casey Coordinator" opens the Console at "#/surveys"
    Then the screen shows "Something needs a fix. Check the answers marked in red."

  @card:INC-004 @ui @op:Incidents.getSatisfaction @bulk @a11y
  Scenario: The satisfaction list stays usable with 200 rows
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And getSatisfaction returns 200 rows
    When "Casey Coordinator" opens the Console at "#/surveys"
    Then the list is paged, sortable, and every row is reachable by keyboard
    And axe finds no WCAG 2.1 AA violations

  # ---------------------------------------------------------------------------
  # INC-005: Tell us how it went (portal page "surveys")
  # ---------------------------------------------------------------------------

  @card:INC-005 @api @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest
  Scenario: A volunteer answers a survey once
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Ava Reed" with an Assignment on a Shift "Friday Pack" that ended yesterday with Status "Completed"
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the portal at "#/surveys", picks 5 stars for "Friday Pack", clicks the blue button, and then reloads the page
    Then the page thanked "Ava Reed" and "Friday Pack" is no longer in the list
    And exactly one Survey Response is saved for "Ava Reed" with Rating 5

  @card:INC-005 @api @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest
  Scenario: A survey for a shift they missed is not shown
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Ava Reed" with an Assignment on a Shift "Friday Pack" that ended yesterday with Status "No Show"
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens the portal at "#/surveys"
    Then "Friday Pack" is not in the list

  @card:INC-005 @api @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest
  Scenario: Comments can be anonymous
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And a volunteer "Ava Reed" with an Assignment on a Shift "Friday Pack" that ended yesterday with Status "Completed"
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" rates "Friday Pack" 4, writes the comment "More gloves please", checks "Keep my comment anonymous", and clicks the blue button
    Then one Survey Response is saved with Rating 4, Comments "More gloves please", and Keep Name Hidden checked
    And the comment shows without "Ava Reed"'s name on the satisfaction screen

  @card:INC-005 @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest
  Scenario: The surveys page sends a signed-out person to Sign in
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And nobody is signed in to the portal
    When the visitor opens the portal at "#/surveys"
    Then the page shows Sign in
    And no signed-in operation was called

  @card:INC-005 @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest @security
  Scenario: A 401 answer on the surveys page clears the session
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And "Ava Reed" is signed in to the portal by magic link
    And her Portal Session is revoked
    When "Ava Reed" opens the portal at "#/surveys"
    Then the stored session is cleared and the page shows Sign in
    And the session key appeared only in POST bodies, never in a URL or a log line

  @card:INC-005 @ui @op:Incidents.submitSurvey @guest @negative @security
  Scenario: The surveys page shows refusals in plain words
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And "Ava Reed" is signed in to the portal by magic link
    And these cases, each tried on its own:
      | labelKey                      | message                                                    |
      | PW_Error_Not_Authorized       | You can't do that. Sign in again, or ask a coordinator for access. |
      | PW_Error_Inc_Already_Answered | You already answered this survey. Thank you!               |
      | PW_Error_Inc_Bad_Rating       | Pick a rating from 1 to 5.                                 |
    And Incidents.submitSurvey is set to fail with the case's labelKey
    When "Ava Reed" submits a survey on "#/surveys"
    Then the step shows the case's message

  @card:INC-005 @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest @a11y
  Scenario: The surveys page works on a small screen and by keyboard
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And "Ava Reed" is signed in to the portal by magic link
    When "Ava Reed" opens "#/surveys" at 320 px wide with the browser zoomed to 200% and uses only the keyboard
    Then every control is reachable with visible focus and nothing is cut off
    And axe finds no WCAG 2.1 AA violations

  @card:INC-005 @ui @op:Incidents.listMySurveys @op:Incidents.submitSurvey @guest @bulk @a11y
  Scenario: The surveys list stays usable with 200 surveys waiting
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And listMySurveys returns 200 SurveyPrompts
    When "Ava Reed" opens the portal at "#/surveys"
    Then the list is paged and every row is reachable by keyboard

  # ---------------------------------------------------------------------------
  # INC-006: Follow up an incident from its record (LWC pwIncidentFollowUp)
  # ---------------------------------------------------------------------------

  @card:INC-006 @api @ui @op:Incidents.updateIncident
  Scenario: A follow-up note is added
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And an Incident "INC-A" with Status "Open"
    And "Sam Safety" is signed in to Salesforce
    When "Sam Safety" opens Incident "INC-A" from the Incidents list view, types "Spoke with the site lead." in the follow-up card, and clicks Save
    Then the card shows the note "Spoke with the site lead." with today's date
    And Incident "INC-A" has Status "Open"

  @card:INC-006 @api @ui @op:Incidents.updateIncident @negative
  Scenario: Closing needs an outcome
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And an Incident "INC-A" with Status "Investigating"
    And "Sam Safety" is signed in to Salesforce
    When "Sam Safety" opens Incident "INC-A", picks Status "Closed", leaves Outcome blank, and clicks Save
    Then the card shows "Pick what came of it before you close this incident." next to Outcome
    And Incident "INC-A" still has Status "Investigating"

  @card:INC-006 @ui @op:Incidents.updateIncident @security
  Scenario: Private details show only to the safety officer
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And an Incident "INC-A" with What Happened "Cut on left hand" reported by "Casey Coordinator"
    When "Casey Coordinator" and then "Sam Safety" open Incident "INC-A" from the Incidents list view
    Then the follow-up card shows "Cut on left hand" to "Sam Safety" only
    And the follow-up card for "Casey Coordinator" shows the Type, Severity, and Status without "Cut on left hand"

  @card:INC-006 @ui @op:Incidents.updateIncident @negative
  Scenario: The follow-up card shows "not found" in plain words
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    And Incidents.updateIncident is set to fail with "PW_Error_Not_Found"
    When "Sam Safety" saves a follow-up note on Incident "INC-A"
    Then the card shows "We couldn't find that. It may have been removed."

  @card:INC-006 @ui @op:Incidents.updateIncident @a11y
  Scenario: The follow-up card links to the Console and passes accessibility checks
    Given the default Portwood Settings
    And a Program "Food Bank" with Status "Active"
    And a Role "Sorter" in Program "Food Bank"
    And a Location "North Warehouse" with Time Zone "America/Chicago"
    And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
    And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
    And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set group
    When "Sam Safety" opens Incident "INC-A"
    Then the "Open in Console" link points at "#/incidents" for Incident "INC-A"
    And the card is usable by keyboard only and the sa11y check finds no violations
