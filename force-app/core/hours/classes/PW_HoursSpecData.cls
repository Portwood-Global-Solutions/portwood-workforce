/**
 * Spec data for the HRS-013 separately written tests of HRS-001 and HRS-003: people, shifts
 * on today in the org's Default Time Zone, bookings, and portal sessions. Records come from
 * PW_TestDataFactory. Written from the score only, apart from the code.
 */
@IsTest(testFor='ApexClass:PW_HoursRosterService')
public class PW_HoursSpecData {
    /** The check-in code the scenarios print on the shift's QR code. */
    public static final String CODE = 'SORT-7Q2X';
    /** A point at Main Warehouse. */
    public static final Decimal LATITUDE = 41.8781;
    /** A point at Main Warehouse. */
    public static final Decimal LONGITUDE = -87.6298;

    private static TimeZone zone;
    private static Integer shiftsMade = 0;

    /**
     * The org's Default Time Zone, which the day-of checks use.
     * @return the zone
     */
    public static TimeZone orgZone() {
        if (zone == null) {
            zone = TimeZone.getTimeZone([SELECT TimeZoneSidKey FROM Organization LIMIT 1].TimeZoneSidKey);
        }
        return zone;
    }

    /**
     * Today in the org's Default Time Zone.
     * @return the date
     */
    public static Date today() {
        return Date.valueOf(Datetime.now().format('yyyy-MM-dd', orgZone().getID()));
    }

    /**
     * A local time on a day in the org's Default Time Zone.
     * @param day the day
     * @param minutes minutes after local midnight
     * @return the moment
     */
    public static Datetime at(Date day, Integer minutes) {
        Datetime asGmt = Datetime.newInstanceGmt(day, Time.newInstance(0, 0, 0, 0)).addMinutes(minutes);
        return asGmt.addSeconds(-orgZone().getOffset(asGmt) / 1000);
    }

    /**
     * The start of a three-hour shift today that ended half an hour ago, or that starts just after
     * midnight when it is too early in the day for that.
     * @return the start
     */
    public static Datetime endedStart() {
        Datetime start = Datetime.now().addMinutes(-210);
        Datetime earliest = at(today(), 1);
        return start < earliest ? earliest : start;
    }

    /**
     * The start of a shift today that begins in five minutes.
     * @return the start
     */
    public static Datetime soonStart() {
        return Datetime.now().addMinutes(5);
    }

    /**
     * A coordinator.
     * @return the user
     */
    public static User coordinator() {
        // Staff cannot read Organization, so learn the zone first, as the test runner.
        orgZone();
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    /**
     * A Contact.
     * @param firstName first name
     * @param lastName last name
     * @return the Contact
     */
    public static Contact person(String firstName, String lastName) {
        return PW_TestDataFactory.contact()
            .put('FirstName', firstName)
            .put('LastName', lastName)
            .put('Email', (firstName + '.' + lastName + '@example.org').toLowerCase())
            .insertOne();
    }

    /**
     * Main Warehouse, in the org's Default Time Zone, with a Map Point and a 150 meter Check-In Distance.
     * @return the location
     */
    public static PW_Location__c warehouse() {
        return PW_TestDataFactoryPrograms.location()
            .put('Name', 'Main Warehouse')
            .put('PW_Time_Zone__c', orgZone().getID())
            .put('PW_Geolocation__Latitude__s', LATITUDE)
            .put('PW_Geolocation__Longitude__s', LONGITUDE)
            .put('PW_Geofence_Meters__c', 150)
            .insertOne();
    }

    /**
     * A three-hour shift. The first one made in a test has the check-in code; check-in codes are unique,
     * so later ones get their own.
     * @param starts the start
     * @param leadContactId the Lead Volunteer, or null
     * @param locationId the location, or null
     * @return the shift
     */
    public static PW_Shift__c shift(Datetime starts, Id leadContactId, Id locationId) {
        return PW_TestDataFactoryScheduling.shift()
            .withStart(starts)
            .withEnd(starts.addHours(3))
            .withCapacity(250)
            .withStatus('Open')
            .put('PW_Lead_Contact__c', leadContactId)
            .put('PW_Location__c', locationId)
            .put('PW_Check_In_Ref__c', shiftsMade++ == 0 ? CODE : CODE + '-' + shiftsMade)
            .insertOne();
    }

    /**
     * A booking.
     * @param shiftId the shift
     * @param contactId the person
     * @param status the Assignment Status
     * @return the Assignment
     */
    public static PW_Assignment__c booking(Id shiftId, Id contactId, String status) {
        return PW_TestDataFactoryScheduling.assignment()
            .withShift(shiftId)
            .withContact(contactId)
            .withStatus(status)
            .insertOne();
    }

    /**
     * A booking already Checked In.
     * @param shiftId the shift
     * @param contactId the person
     * @param at the Check-In Time
     * @return the Assignment
     */
    public static PW_Assignment__c checkedIn(Id shiftId, Id contactId, Datetime at) {
        return PW_TestDataFactoryScheduling.assignment()
            .withShift(shiftId)
            .withContact(contactId)
            .withStatus('Checked In')
            .put('PW_Check_In_Time__c', at)
            .insertOne();
    }

    /**
     * Confirmed bookings for new people.
     * @param shiftId the shift
     * @param count how many
     * @return the Assignments
     */
    public static List<PW_Assignment__c> confirmed(Id shiftId, Integer count) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : PW_TestDataFactory.createContacts(count)) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shiftId,
                    PW_Assignment__c.PW_Contact__c => person.Id,
                    PW_Assignment__c.PW_Status__c => 'Confirmed'
                }
            );
        }
        return PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    /**
     * A roster action.
     * @param assignmentId the booking
     * @param action CheckIn, CheckOut, NoShow, or Undo
     * @param at when, or null
     * @return the action
     */
    public static PW_RosterActionDto action(Id assignmentId, String action, Datetime at) {
        PW_RosterActionDto tap = new PW_RosterActionDto();
        tap.assignmentId = assignmentId;
        tap.action = action;
        tap.at = at;
        return tap;
    }

    /**
     * A well-formed 43-character session value, different for each seed.
     * @param seed a short word
     * @return the value
     */
    public static String sessionValue(String seed) {
        return (seed + 'x'.repeat(43)).left(43);
    }

    /**
     * A portal session for a person.
     * @param contactId the person
     * @param value the session value
     * @param mode Magic Link, Kiosk, or Lead
     * @return the session
     */
    public static PW_Portal_Session__c session(Id contactId, String value, String mode) {
        return PW_TestDataFactory.createPortalSessions(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{
                    PW_Portal_Session__c.PW_Contact__c => contactId,
                    PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(value),
                    PW_Portal_Session__c.PW_Mode__c => mode
                }
            }
        )[0];
    }

    /**
     * Reads one booking again.
     * @param assignmentId the booking
     * @return the Assignment as saved
     */
    public static PW_Assignment__c reread(Id assignmentId) {
        return [
            SELECT PW_Status__c, PW_Check_In_Time__c, PW_Check_Out_Time__c, PW_Hours__c, PW_Left_Early__c, PW_Source__c
            FROM PW_Assignment__c
            WHERE Id = :assignmentId
        ];
    }

    /**
     * What Messages and error log lines exist, to explain a thank-you that did not appear.
     * @return the Messages' template and status, and the error log messages
     */
    public static String messagesAndErrors() {
        return 'Messages: ' +
            [SELECT PW_Template_Name__c, PW_Status__c FROM PW_Message__c WHERE Id != NULL LIMIT 5] +
            ' Errors: ' +
            [SELECT PW_Source__c, PW_Message__c FROM PW_Error_Log__c WHERE Id != NULL LIMIT 5];
    }
}
