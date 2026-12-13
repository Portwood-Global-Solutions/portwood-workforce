// Regression script for HRS-001 (API, through the Apex REST resources): Hours service: roster.
// Skeleton written by tools/generators/regression from the @card:HRS-001 scenarios in
// score/acceptance/hrs.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('HRS-001 Hours service: roster', () => {
    test.fixme('Staff check people in, out, or mark no-shows on a roster @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.applyRosterActions
        // Given a Shift "Saturday Food Sort" today from 9:00 to 12:00 at the Location "Main Warehouse"
        //   """
        //   Shift = PW_Shift__c (PW_Start__c, PW_End__c, PW_Capacity__c = 3, PW_Location__c)
        //   Assignment = PW_Assignment__c (PW_Shift__c, PW_Contact__c, PW_Status__c)
        //   Location = PW_Location__c (PW_Time_Zone__c = America/Chicago)
        //   """
        // And Confirmed Assignments on the shift for "Ana Ruiz", "Ben Cole", and "Dee Shah"
        // And Ana is already Checked In at 9:00 today
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator sends these roster actions at 12:00 today:
        //   | person   | action   | at    |
        //   | Ben Cole | CheckIn  | 9:05  |
        //   | Ana Ruiz | CheckOut | 12:00 |
        //   | Dee Shah | NoShow   |       |
        // Then Ben's Assignment has Status "Checked In" and Check-In Time 9:05 today
        // And Ana's Assignment has Status "Completed", Check-Out Time 12:00 today, and Hours 3.00
        // And Dee's Assignment has Status "No Show"
        // And the answer has one result per action, each with no errorKey
        // And one PW_Assignment_Changed__e event is published per Assignment with New Status "Checked In", "Completed", and "No Show"
        // And Waitlist.promoteNext is queued to fill the spot Dee left open on the shift
        // And the call stays within 4 SOQL queries and 2 DML statements
    });

    test.fixme(
        'Apply roster actions is refused: Check this person in before you check them out @card:HRS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.applyRosterActions @negative
            // Given a Shift "Saturday Food Sort" today from 9:00 to 12:00
            // And a Confirmed Assignment on the shift for "Ben Cole" who has not been checked in
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator sends a CheckOut action for Ben at 12:00 today
            // Then the result for Ben has errorKey "PW_Error_Hrs_Not_Checked_In"
            // And Ben's Assignment still has Status "Confirmed" and no Check-Out Time
            // And no PW_Assignment_Changed__e event is published for Ben
        }
    );

    test.fixme(
        'Apply roster actions is refused: You can only check people in on the day of the shift @card:HRS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.applyRosterActions @negative
            // Given a Shift "Sunday Pantry" tomorrow from 9:00 to 12:00
            // And a Confirmed Assignment on the shift for "Ana Ruiz"
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator sends a CheckIn action for Ana today
            // Then the result for Ana has errorKey "PW_Error_Hrs_Shift_Not_Today"
            // And Ana's Assignment still has Status "Confirmed" and no Check-In Time
        }
    );

    test.fixme('Apply roster actions is refused for more than 200 actions @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.applyRosterActions @negative
        // Given a Shift today with 201 Confirmed Assignments
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator sends 201 CheckIn actions in one call
        // Then the call is refused with "PW_Error_Too_Many"
        // And no Assignment changes
    });

    test.fixme(
        'Roster actions change nothing for a user without a Portwood permission set @card:HRS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.applyRosterActions @negative @security
            // Given a Shift today with a Confirmed Assignment for "Ana Ruiz"
            // And a user with no Portwood permission set
            // When that user sends a CheckIn action for Ana
            // Then the call is refused with "PW_Error_Not_Authorized" before the service runs
            // And Ana's Assignment still has Status "Confirmed"
            // And no PW_Assignment_Changed__e event is published
        }
    );

    test.fixme('Staff apply 200 roster actions in one call @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.applyRosterActions @bulk
        // Given a Shift "Warehouse Blitz" today from 8:00 to 16:00 with 200 People Needed
        // And 200 Confirmed Assignments on the shift, made by the factory
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator sends 200 CheckIn actions in one call
        // Then all 200 Assignments have Status "Checked In"
        // And 200 PW_Assignment_Changed__e events are published
        // And the call stays within 4 SOQL queries, 2 DML statements, and 2000 ms of CPU
    });

    test.fixme(
        'A shift lead checks people in, out, or marks no-shows on a shift they lead @card:HRS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.applyLedRosterActions @lead
            // Given a Shift "Saturday Food Sort" today from 9:00 to 12:00 whose Lead Volunteer is "Lee Grant"
            //   """
            //   Shift.PW_Lead_Contact__c = Lee Grant's Contact
            //   Lee's session = PW_Portal_Session__c (PW_Mode__c = Lead)
            //   """
            // And Confirmed Assignments on the shift for "Ana Ruiz" and "Ben Cole"
            // And Lee is signed in with lead tools
            // When Lee sends a CheckIn action for Ana and a NoShow action for Ben at 9:40 today
            // Then Ana's Assignment has Status "Checked In" and Check-In Time 9:40 today
            // And Ben's Assignment has Status "No Show"
            // And two PW_Assignment_Changed__e events are published
            // And the call stays within 5 SOQL queries and 2 DML statements
        }
    );

    test.fixme(
        'A shift lead cannot check people in on a shift they do not lead @card:HRS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.applyLedRosterActions @lead @negative @security
            // Given a Shift "Sunday Pantry" today whose Lead Volunteer is "Kim Oduya"
            // And a Confirmed Assignment on that shift for "Ana Ruiz"
            // And "Lee Grant" is signed in with lead tools and leads a different shift
            // When Lee sends a CheckIn action for Ana's Assignment
            // Then the call is refused with "PW_Error_Hrs_Not_Your_Shift"
            // And Ana's Assignment still has Status "Confirmed"
        }
    );

    test.fixme('A shift lead applies 200 roster actions in one call @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.applyLedRosterActions @lead @bulk
        // Given a Shift "Warehouse Blitz" today with 200 Confirmed Assignments whose Lead Volunteer is "Lee Grant"
        // And Lee is signed in with lead tools
        // When Lee sends 200 CheckIn actions in one call
        // Then all 200 Assignments have Status "Checked In"
        // And the call stays within 5 SOQL queries, 2 DML statements, and 2000 ms of CPU
    });

    test.fixme(
        'Staff add a walk-in to a shift; an existing Contact is matched by email or name and phone @card:HRS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.addWalkIn
            // Given a Shift "Saturday Food Sort" today from 9:00 to 12:00
            // And a Contact "Rosa Diaz" with email "rosa.diaz@example.org" and a current Waiver Signature
            // And a Contact "Sam Lee" with phone "555-0142" and no Waiver Signature
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator adds these walk-ins to the shift, one call each:
            //   | firstName | lastName | email                 | phone    |
            //   | Rosa      | Diaz     | rosa.diaz@example.org |          |
            //   | Sam       | Lee      |                       | 555-0142 |
            //   | Tia       | Moss     | tia.moss@example.org  |          |
            // Then Rosa's answer has matchedExisting true, her own contactId, and waiverNeeded false
            // And Sam's answer has matchedExisting true, his own contactId, and waiverNeeded true
            // And Tia's answer has matchedExisting false and a new Contact "Tia Moss" exists with email "tia.moss@example.org"
            // And each of the three has an Assignment on the shift with Status "Checked In" and Source "Walk-In"
            // And no duplicate Contact is created for Rosa or Sam
        }
    );

    test.fixme('A walk-in with no last name is refused @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.addWalkIn @negative
        // Given a Shift "Saturday Food Sort" today
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator adds a walk-in with first name "Tia" and a blank last name
        // Then the call is refused with "PW_Error_Validation"
        // And no Contact or Assignment is created
    });

    test.fixme('A shift lead adds a walk-in to a shift they lead @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.addLedWalkIn @lead
        // Given a Shift "Saturday Food Sort" today whose Lead Volunteer is "Lee Grant"
        // And Lee is signed in with lead tools
        // When Lee adds a walk-in "Tia Moss" with email "tia.moss@example.org" to the shift
        // Then a Contact "Tia Moss" exists with email "tia.moss@example.org"
        // And Tia has an Assignment on the shift with Status "Checked In" and Source "Walk-In"
        // And the answer has matchedExisting false and waiverNeeded true
        // And the call stays within 6 SOQL queries and 2 DML statements
    });

    test.fixme(
        'A shift lead cannot add a walk-in to a shift they do not lead @card:HRS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.addLedWalkIn @lead @negative @security
            // Given a Shift "Sunday Pantry" today whose Lead Volunteer is "Kim Oduya"
            // And "Lee Grant" is signed in with lead tools
            // When Lee adds a walk-in "Tia Moss" to the Sunday Pantry shift
            // Then the call is refused with "PW_Error_Hrs_Not_Your_Shift"
            // And no Contact or Assignment is created
        }
    );

    test.fixme(
        'A shift lead cannot add a walk-in to a shift that is not today @card:HRS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.addLedWalkIn @lead @negative
            // Given a Shift "Saturday Food Sort" tomorrow whose Lead Volunteer is "Lee Grant"
            // And Lee is signed in with lead tools
            // When Lee adds a walk-in "Tia Moss" to the shift
            // Then the call is refused with "PW_Error_Hrs_Shift_Not_Today"
            // And no Contact or Assignment is created
        }
    );

    test.fixme(
        'Staff close out a shift - who came, who left early, no-shows - and queue thank-you emails @card:HRS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.closeOutShift
            // Given a Shift "Saturday Food Sort" today from 9:00 to 12:00
            // And Checked In Assignments for "Ana Ruiz" and "Ben Cole" from 9:00, and a Confirmed Assignment for "Dee Shah"
            // And a coordinator with the PW_Coordinator permission set group
            // When the coordinator closes out the shift with:
            //   | attended    | Ana Ruiz, Ben Cole                       |
            //   | left early  | Ben Cole at 11:00                        |
            //   | no-shows    | Dee Shah                                 |
            //   | thank-you   | Thanks for sorting 2 tons of food today! |
            // Then Ana's Assignment has Status "Completed" and Hours 3.00
            // And Ben's Assignment has Status "Completed", Left Early checked, and Hours 2.00
            // And Dee's Assignment has Status "No Show"
            // And the Shift has Status "Completed"
            // And the answer has completed 2, noShows 1, hoursRecorded 5.00, and thankYousQueued 2
            // And a Message with Template "PW_Thank_You" and Status "Queued" exists for Ana and for Ben, and none for Dee
            // And a PW_Assignment_Changed__e event is published for each of the three Assignments
            // And the call stays within 5 SOQL queries and 3 DML statements
        }
    );

    test.fixme('Closing out a shift that was removed is refused @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.closeOutShift @negative
        // Given a Shift that has been deleted
        // And a coordinator with the PW_Coordinator permission set group
        // When the coordinator closes out that shift
        // Then the call is refused with "PW_Error_Not_Found"
        // And no Message is queued
    });

    test.fixme('A shift lead closes out a shift they lead @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.closeOutLedShift @lead
        // Given a Shift "Saturday Food Sort" today from 9:00 to 12:00 whose Lead Volunteer is "Lee Grant"
        // And Checked In Assignments for "Ana Ruiz" and "Ben Cole", and a Confirmed Assignment for "Dee Shah"
        // And Lee is signed in with lead tools
        // When Lee closes out the shift with Ana and Ben attended and Dee a no-show
        // Then Ana's and Ben's Assignments have Status "Completed" and Hours 3.00
        // And Dee's Assignment has Status "No Show"
        // And the Shift has Status "Completed"
        // And a Message with Template "PW_Thank_You" and Status "Queued" exists for Ana and for Ben
        // And the call stays within 6 SOQL queries and 3 DML statements
    });

    test.fixme('A shift lead cannot close out a shift they do not lead @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.closeOutLedShift @lead @negative @security
        // Given a Shift "Sunday Pantry" today whose Lead Volunteer is "Kim Oduya"
        // And "Lee Grant" is signed in with lead tools
        // When Lee closes out the Sunday Pantry shift
        // Then the call is refused with "PW_Error_Hrs_Not_Your_Shift"
        // And the Shift's Status does not change
    });

    test.fixme(
        "The signed-in person checks in by scanning the shift's QR code, inside the geofence when one is set @card:HRS-001",
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.selfCheckIn @guest
            // Given the Location "Main Warehouse" with a Map Point and a Check-In Distance of 150 meters
            //   """
            //   Location.PW_Geolocation__c, Location.PW_Geofence_Meters__c = 150
            //   Shift.PW_Check_In_Ref__c = "SORT-7Q2X"
            //   """
            // And a Shift "Saturday Food Sort" today from 9:00 to 12:00 at Main Warehouse with Check-In Code "SORT-7Q2X"
            // And a Confirmed Assignment on the shift for "Ana Ruiz"
            // And Ana is signed in to the portal
            // When Ana checks in at 8:55 with code "SORT-7Q2X" from a point 40 meters from Main Warehouse
            // Then Ana's Assignment has Status "Checked In" and Check-In Time 8:55 today
            // And the answer has status "Checked In" and checkedInAt 8:55 today
            // And a PW_Assignment_Changed__e event is published with New Status "Checked In"
            // And the call stays within 5 SOQL queries and 2 DML statements
        }
    );

    test.fixme(
        'Self check-in twice answers that the person is already checked in @card:HRS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative
            // Given a Shift today with Check-In Code "SORT-7Q2X" and an Assignment for "Ana Ruiz" already Checked In at 8:55
            // And Ana is signed in to the portal
            // When Ana checks in again with code "SORT-7Q2X" at 9:10
            // Then the call is refused with "PW_Error_Hrs_Already_Checked_In" and status 400
            // And Ana's Check-In Time is still 8:55 today
        }
    );

    test.fixme('Self check-in with a latitude but no longitude is refused @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative
        // Given a Shift today with Check-In Code "SORT-7Q2X" and a Confirmed Assignment for "Ana Ruiz"
        // And Ana is signed in to the portal
        // When Ana checks in with code "SORT-7Q2X", latitude 41.88, and no longitude
        // Then the call is refused with "PW_Error_Validation" and status 400
        // And Ana's Assignment still has Status "Confirmed"
    });

    test.fixme('Self check-in with a wrong code is refused @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative
        // Given a Shift today with Check-In Code "SORT-7Q2X" and a Confirmed Assignment for "Ana Ruiz"
        // And Ana is signed in to the portal
        // When Ana checks in with code "WRONG-000"
        // Then the call is refused with "PW_Error_Hrs_Bad_Code" and status 400
        // And Ana's Assignment still has Status "Confirmed"
    });

    test.fixme('Self check-in outside the check-in distance is refused @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative
        // Given a Shift today at a Location with a Check-In Distance of 150 meters, Check-In Code "SORT-7Q2X", and a Confirmed Assignment for "Ana Ruiz"
        // And Ana is signed in to the portal
        // When Ana checks in with code "SORT-7Q2X" from a point 2 kilometers away
        // Then the call is refused with "PW_Error_Hrs_Too_Far" and status 400
        // And Ana's Assignment still has Status "Confirmed"
    });

    test.fixme('Self check-in is rate limited after too many tries @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative @security
        // Given a Shift today with Check-In Code "SORT-7Q2X" and a Confirmed Assignment for "Ana Ruiz"
        // And Ana is signed in to the portal
        // And Portwood Settings has Self Check-In Tries per Hour 10, the default
        // And Ana has already used up those 10 tries for her email and IP address in the current hour
        // When Ana checks in with code "SORT-7Q2X"
        // Then the call is refused with "PW_Error_Rate_Limited" and status 429
        // And Ana's Assignment still has Status "Confirmed"
    });

    test.fixme('Self check-in on a shift the person is not on is refused @card:HRS-001', { tag: '@api' }, async () => {
        // Tags: @card:HRS-001 @api @op:Hours.selfCheckIn @guest @negative @security
        // Given a Shift today with Check-In Code "SORT-7Q2X" and a Confirmed Assignment for "Ben Cole" only
        // And "Ana Ruiz" is signed in to the portal and has no Assignment on that shift
        // When Ana checks in with code "SORT-7Q2X"
        // Then the call is refused with "PW_Error_Not_Authorized"
        // And no Assignment is created for Ana
        // And Ben's Assignment still has Status "Confirmed"
    });

    test.fixme(
        'Hours roster refuses a missing, expired, or forged session @card:HRS-001',
        { tag: '@api' },
        async () => {
            // Tags: @card:HRS-001 @api @op:Hours.applyLedRosterActions @op:Hours.addLedWalkIn @op:Hours.closeOutLedShift @op:Hours.selfCheckIn @guest @lead @negative @security
            // Given a Shift "Saturday Food Sort" today whose Lead Volunteer is "Lee Grant", with a Confirmed Assignment for "Ana Ruiz"
            // And these sessions:
            //   | session                            |
            //   | no session                         |
            //   | a blank session                    |
            //   | an expired session                 |
            //   | a revoked session                  |
            //   | a forged session                   |
            //   | Ana's session without the lead scope |
            // When each lead roster operation and self check-in is called with each session in the table
            // Then every call answers status 401 with "PW_Error_Not_Authorized"
            // And no query runs before the session check
            // And no Assignment, Contact, Shift, or Message changes
            // But self check-in with Lee's lead session (no self scope) also answers status 401
        }
    );
});
