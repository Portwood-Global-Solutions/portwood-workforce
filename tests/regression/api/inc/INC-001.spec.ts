// Regression script for INC-001 (API, through the Apex REST resources): Incidents service: safety.
// Skeleton written by tools/generators/regression from the @card:INC-001 scenarios in
// score/acceptance/inc.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INC-001 Incidents service: safety', () => {
    test.fixme(
        'File an incident from the Console and tell the safety contact @card:INC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-001 @api @op:Incidents.reportIncident
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // When "Casey Coordinator" calls Incidents.reportIncident with:
            //   """json
            //   {
            //     "draft": {
            //       "shiftId": "{Shift Saturday Sort}",
            //       "occurredAt": "{30 minutes ago}",
            //       "kind": "Injury",
            //       "severity": "High",
            //       "anyoneHurt": "Yes",
            //       "description": "A volunteer cut a hand on a box cutter.",
            //       "involvedContactIds": [],
            //       "nextSteps": "Replace the box cutters with safety cutters."
            //     }
            //   }
            //   """
            // Then the call succeeds and returns an IncidentView with:
            //   | field          | value         |
            //   | kind           | Injury        |
            //   | severity       | High          |
            //   | status         | Open          |
            //   | shiftName      | Saturday Sort |
            // And one Incident (PW_Incident__c) is saved with:
            //   | field                            | value                                   |
            //   | Type (PW_Incident_Type__c)       | Injury                                  |
            //   | Severity (PW_Severity__c)        | High                                    |
            //   | Status (PW_Status__c)            | Open                                    |
            //   | Shift (PW_Shift__c)              | Saturday Sort                           |
            //   | What Happened (PW_Description__c) | A volunteer cut a hand on a box cutter. |
            // And a Message is logged for "Sam Safety" with Related Record ID set to the new Incident
        }
    );

    test.fixme(
        'Report incident is refused when required answers are missing @card:INC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-001 @api @op:Incidents.reportIncident @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // When "Casey Coordinator" calls Incidents.reportIncident with a draft that has no occurredAt and no description
            // Then the call is refused with "PW_Error_Validation"
            // And no Incident is saved
            // And no Message is logged
        }
    );

    test.fixme('Report incident runs in user mode @card:INC-001', { tag: '@api' }, async () => {
        // Tags: @card:INC-001 @api @op:Incidents.reportIncident @negative @security
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
        // And a staff user "Una Unlisted" with no Portwood permission set
        // When "Una Unlisted" calls Incidents.reportIncident with a complete draft for Shift "Saturday Sort"
        // Then the call is refused
        // And no Incident is saved
    });

    test.fixme('A shift lead files an incident for a shift they lead @card:INC-001', { tag: '@api' }, async () => {
        // Tags: @card:INC-001 @api @op:Incidents.reportLedIncident @lead
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
        // And a volunteer "Leo Lead" with Lead Volunteer checked
        // And Shift "Saturday Sort" has Lead Volunteer "Leo Lead"
        // And "Leo Lead" has a portal session with Sign-In Type "Lead"
        // When "Leo Lead" posts to portwood/v1/incidents/reportLedIncident with:
        //   """json
        //   {
        //     "draft": {
        //       "shiftId": "{Shift Saturday Sort}",
        //       "occurredAt": "{20 minutes ago}",
        //       "kind": "Near Miss",
        //       "severity": "Medium",
        //       "anyoneHurt": "No",
        //       "description": "A pallet tipped but nobody was near it.",
        //       "involvedContactIds": []
        //     }
        //   }
        //   """
        // Then the answer is HTTP 200 with an IncidentView whose status is "Open"
        // And one Incident is saved with Shift "Saturday Sort", Severity "Medium", and Reported By "Leo Lead"
        // And a Message is logged for "Sam Safety" with Related Record ID set to the new Incident
    });

    test.fixme(
        'A shift lead cannot file an incident for a shift they do not lead @card:INC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-001 @api @op:Incidents.reportLedIncident @lead @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a volunteer "Leo Lead" with Lead Volunteer checked
            // And a Shift "Sunday Sort" for Role "Sorter" with Lead Volunteer "Rita Other"
            // And "Leo Lead" has a portal session with Sign-In Type "Lead"
            // When "Leo Lead" posts to portwood/v1/incidents/reportLedIncident with a complete draft for Shift "Sunday Sort"
            // Then the answer is HTTP 400 with label key "PW_Error_Hrs_Not_Your_Shift"
            // And no Incident is saved
        }
    );

    test.fixme(
        'A shift lead cannot name a person outside their shift as involved @card:INC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-001 @api @op:Incidents.reportLedIncident @lead @negative @security
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a volunteer "Leo Lead" with Lead Volunteer checked
            // And Shift "Saturday Sort" has Lead Volunteer "Leo Lead"
            // And a volunteer "Pat Stranger" with no Assignment on Shift "Saturday Sort"
            // And "Leo Lead" has a portal session with Sign-In Type "Lead"
            // When "Leo Lead" posts to portwood/v1/incidents/reportLedIncident with a complete draft for Shift "Saturday Sort" whose involvedContactIds holds "Pat Stranger"
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no Incident is saved
        }
    );

    test.fixme(
        'Incidents safety refuses a missing, expired, or forged session @card:INC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-001 @api @op:Incidents.reportLedIncident @lead @negative @security
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a volunteer "Leo Lead" with Lead Volunteer checked
            // And Shift "Saturday Sort" has Lead Volunteer "Leo Lead"
            // And these cases, each tried on its own:
            //   | session                                                        |
            //   | no session                                                     |
            //   | a blank session                                                |
            //   | a portal session with Sign-In Type "Lead" that expired 1 minute ago |
            //   | a portal session with Sign-In Type "Lead" that was revoked     |
            //   | a forged session key that matches no Portal Session            |
            //   | a portal session with Sign-In Type "Magic Link" (no lead scope) |
            // And "Leo Lead" has the case's session
            // When the portal posts to portwood/v1/incidents/reportLedIncident with that session and a complete draft for Shift "Saturday Sort"
            // Then the answer is HTTP 401 with label key "PW_Error_Not_Authorized"
            // And no query ran in the Incidents service
            // And no Incident is saved
        }
    );

    test.fixme('Incidents for staff and the safety officer @card:INC-001', { tag: '@api' }, async () => {
        // Tags: @card:INC-001 @api @op:Incidents.listIncidents
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
        // And these Incidents:
        //   | Type      | Severity | Status        | Happened At  |
        //   | Injury    | High     | Open          | 2 days ago   |
        //   | Near Miss | Low      | Closed        | 10 days ago  |
        //   | Behavior  | Medium   | Investigating | 1 day ago    |
        // When "Sam Safety" calls Incidents.listIncidents with:
        //   """json
        //   { "filter": { "statuses": ["Open", "Investigating"], "severities": [] } }
        //   """
        // Then the call succeeds and returns 2 IncidentViews
        // And none of them has status "Closed"
    });

    test.fixme(
        'List incidents is refused when the date range ends before it starts @card:INC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-001 @api @op:Incidents.listIncidents @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // When "Sam Safety" calls Incidents.listIncidents with a range from 1 day ago to 5 days ago
            // Then the call is refused with "PW_Error_Validation"
        }
    );

    test.fixme('Record follow-up and move an incident toward closed @card:INC-001', { tag: '@api' }, async () => {
        // Tags: @card:INC-001 @api @op:Incidents.updateIncident
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
        // And an Incident "INC-A" with Status "Open" and Severity "High"
        // When "Sam Safety" calls Incidents.updateIncident with:
        //   """json
        //   {
        //     "followUp": {
        //       "incidentId": "{Incident INC-A}",
        //       "status": "Investigating",
        //       "followUpNote": "Called the volunteer. The cut is healing.",
        //       "followUpDue": "{7 days from today}"
        //     }
        //   }
        //   """
        // Then the call succeeds and returns an IncidentView with status "Investigating"
        // And Incident "INC-A" has Status "Investigating" and Follow Up On 7 days from today
        // And the Status field history on Incident "INC-A" shows "Open" changed to "Investigating"
    });

    test.fixme(
        'Update incident is refused for an Id that is not an incident @card:INC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-001 @api @op:Incidents.updateIncident @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // When "Sam Safety" calls Incidents.updateIncident with an incidentId of a deleted Incident
            // Then the call is refused with "PW_Error_Not_Found"
        }
    );

    test.fixme(
        'Tell the safety contacts about new or escalated incidents, by email and in-app notification @card:INC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-001 @api @op:Incidents.notifySafetyContacts @system
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And a staff user "Sid Safety" with the "Portwood Safety Officer" permission set
            // And an Incident "INC-B" with Severity "Critical"
            // When the system calls Incidents.notifySafetyContacts with the Id of Incident "INC-B"
            // Then the call returns 2
            // And a Message with Channel "Email" is logged for "Sam Safety" and for "Sid Safety" with Related Record ID set to Incident "INC-B"
            // And a Salesforce in-app notification about Incident "INC-B" is sent to "Sam Safety" and "Sid Safety"
        }
    );

    test.fixme(
        'Notify safety contacts is refused: No safety contact is set. An admin can add one in Portwood Settings @card:INC-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:INC-001 @api @op:Incidents.notifySafetyContacts @system @negative
            // Given the default Portwood Settings
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a Location "North Warehouse" with Time Zone "America/Chicago"
            // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
            // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
            // And no active user has the "Portwood Safety Officer" permission set
            // And an Incident "INC-C" with Severity "High"
            // When the system calls Incidents.notifySafetyContacts with the Id of Incident "INC-C"
            // Then the call is refused with "PW_Error_Inc_No_Safety_Contact"
            // And no Message is logged
        }
    );

    test.fixme('Notify safety contacts for 200 incidents in one call @card:INC-001', { tag: '@api' }, async () => {
        // Tags: @card:INC-001 @api @op:Incidents.notifySafetyContacts @system @bulk
        // Given the default Portwood Settings
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a Location "North Warehouse" with Time Zone "America/Chicago"
        // And a Shift "Saturday Sort" for Role "Sorter" at Location "North Warehouse" that starts 2 hours ago and ends in 1 hour
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set
        // And a staff user "Sam Safety" with the "Portwood Safety Officer" permission set
        // And 200 Incidents with Severity "High"
        // When the system calls Incidents.notifySafetyContacts with the Ids of all 200 Incidents
        // Then the call uses at most 3 SOQL queries, 1 DML statement, and 1500 ms of CPU
        // And every Incident has a Message logged for "Sam Safety"
    });
});
