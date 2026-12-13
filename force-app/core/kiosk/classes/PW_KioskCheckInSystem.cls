/**
 * Record access for checking people in at a kiosk: the kiosk device, today's assignments at its
 * place, the waivers a role needs, equipment and loans, and event tickets.
 *
 * Why system mode and without sharing: every caller is the portal guest user holding a kiosk's
 * portal session, who has no object permissions and no sharing by design (see the guest-safe
 * endpoint standards). PW_KioskCheckInService resolves the session first and limits every read and
 * write to the kiosk's own place and today (KioskDay), its own event, and the equipment kept at its
 * location;
 * this class never takes a decision from the client and returns records only to that service,
 * which answers with allow-listed DTOs.
 */
public without sharing class PW_KioskCheckInSystem {
    /** Assignment statuses that put someone on today's list. */
    public static final Set<String> ON_LIST = new Set<String>{ 'Confirmed', 'Checked In', 'Completed' };
    private static final Integer MAX_ROWS = 200;
    private static final String VALID = 'Valid';
    private static final String OUT = 'Out';
    private static final Integer MAX_NAME = 80;
    private static final Long MILLIS_PER_HOUR = 3600000L;
    private static final Decimal DEFAULT_DAILY_LIMIT = 12;

    /**
     * An Active kiosk device, with its place, modes, and time zone.
     * @param deviceId the kiosk the session was issued for
     * @return the device, or null when it is gone or retired
     */
    public static PW_Kiosk_Device__c activeDevice(Id deviceId) {
        List<PW_Kiosk_Device__c> devices = [
            SELECT Id, PW_Location__c, PW_Event__c, PW_Kiosk_Mode__c, PW_Location__r.PW_Time_Zone__c
            FROM PW_Kiosk_Device__c
            WHERE Id = :deviceId AND PW_Active__c = TRUE
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return devices.isEmpty() ? null : devices[0];
    }

    /**
     * Today's assignments at a place whose person's first or last name starts with the text, or
     * whose shift's QR poster code is the text.
     * @param day the kiosk's place and today
     * @param text the search text
     * @return the assignments, by start and name
     */
    public static List<PW_Assignment__c> rosterMatches(KioskDay day, String text) {
        String prefix = text.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_') + '%';
        Set<Id> places = day.places;
        Datetime fromTime = day.starts;
        Datetime toTime = day.ends;
        return [
            SELECT
                Id,
                PW_Status__c,
                PW_Contact__c,
                PW_Contact__r.FirstName,
                PW_Contact__r.LastName,
                PW_Shift__r.Name,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_Role__c
            FROM PW_Assignment__c
            WHERE
                PW_Status__c IN :ON_LIST
                AND (PW_Shift__r.PW_Location__c IN :places
                OR PW_Shift__r.PW_Event__c IN :places)
                AND PW_Shift__r.PW_Start__c >= :fromTime
                AND PW_Shift__r.PW_Start__c < :toTime
                AND (PW_Contact__r.FirstName LIKE :prefix
                OR PW_Contact__r.LastName LIKE :prefix
                OR PW_Shift__r.PW_Check_In_Ref__c = :text)
            WITH SYSTEM_MODE
            ORDER BY PW_Shift__r.PW_Start__c ASC, PW_Contact__r.FirstName ASC, PW_Contact__r.LastName ASC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * One assignment with its shift's place, start, role, and program, locked for the change.
     * @param assignmentId the assignment
     * @return the assignment, or null
     */
    public static PW_Assignment__c assignmentForUpdate(Id assignmentId) {
        List<PW_Assignment__c> found = [
            SELECT
                Id,
                PW_Status__c,
                PW_Contact__c,
                PW_Contact__r.FirstName,
                PW_Contact__r.LastName,
                PW_Shift__c,
                PW_Shift__r.PW_Location__c,
                PW_Shift__r.PW_Event__c,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_Role__c,
                PW_Shift__r.PW_Role__r.PW_Program__r.PW_Hours_Approval_Mode__c,
                PW_Check_In_Time__c,
                PW_Check_Out_Time__c,
                PW_Hours__c,
                PW_Hours_Status__c
            FROM PW_Assignment__c
            WHERE Id = :assignmentId
            WITH SYSTEM_MODE
            LIMIT 1
            FOR UPDATE
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * A shift with its place, start, and role.
     * @param shiftId the shift
     * @return the shift, or null
     */
    public static PW_Shift__c shift(Id shiftId) {
        List<PW_Shift__c> found = [
            SELECT Id, Name, PW_Location__c, PW_Event__c, PW_Start__c, PW_Role__c
            FROM PW_Shift__c
            WHERE Id = :shiftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * The Active waiver templates that Active Waiver requirements put on these roles.
     * @param roleIds the roles
     * @return the role requirements, with their templates
     */
    public static List<PW_Role_Requirement__c> waiverRequirements(Set<Id> roleIds) {
        return [
            SELECT
                PW_Role__c,
                PW_Requirement__r.PW_Waiver_Template__c,
                PW_Requirement__r.PW_Waiver_Template__r.Name,
                PW_Requirement__r.PW_Waiver_Template__r.PW_Version__c,
                PW_Requirement__r.PW_Waiver_Template__r.PW_Body__c,
                PW_Requirement__r.PW_Waiver_Template__r.PW_Body_Digest__c,
                PW_Requirement__r.PW_Waiver_Template__r.PW_Requires_Guardian__c
            FROM PW_Role_Requirement__c
            WHERE
                PW_Role__c IN :roleIds
                AND PW_Requirement__r.PW_Requirement_Type__c = 'Waiver'
                AND PW_Requirement__r.PW_Active__c = TRUE
                AND PW_Requirement__r.PW_Waiver_Template__r.PW_Status__c = 'Active'
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The current, valid waiver signatures these people hold for these templates.
     * @param contactIds the people
     * @param templateIds the templates
     * @return the signatures
     */
    public static List<PW_Waiver_Acceptance__c> validSignatures(Set<Id> contactIds, Set<Id> templateIds) {
        Date today = Date.today();
        return [
            SELECT PW_Contact__c, PW_Waiver_Template__c
            FROM PW_Waiver_Acceptance__c
            WHERE
                PW_Contact__c IN :contactIds
                AND PW_Waiver_Template__c IN :templateIds
                AND PW_Status__c = :VALID
                AND (PW_Expires_On__c = NULL
                OR PW_Expires_On__c >= :today)
            WITH SYSTEM_MODE
            LIMIT 2000
        ];
    }

    /**
     * Equipment with its open loans and their borrowers.
     * @param equipmentIds the items
     * @return the items by Id
     */
    public static Map<Id, PW_Equipment__c> equipmentWithLoans(Set<Id> equipmentIds) {
        return new Map<Id, PW_Equipment__c>(
            [
                SELECT
                    Id,
                    Name,
                    PW_Location__c,
                    PW_Quantity__c,
                    (
                        SELECT Id, PW_Contact__c, PW_Contact__r.FirstName, PW_Contact__r.LastName, PW_Quantity__c
                        FROM PW_Loans__r
                        WHERE PW_Status__c = :OUT
                        ORDER BY PW_Lent_At__c DESC
                    )
                FROM PW_Equipment__c
                WHERE Id IN :equipmentIds
                WITH SYSTEM_MODE
                LIMIT :MAX_ROWS
                FOR UPDATE
            ]
        );
    }

    /**
     * The names of the items a person still has out.
     * @param contactId the person
     * @return the loans that are out, with their item's name
     */
    public static List<PW_Equipment_Loan__c> loansOut(Id contactId) {
        return [
            SELECT PW_Equipment__r.Name
            FROM PW_Equipment_Loan__c
            WHERE PW_Contact__c = :contactId AND PW_Status__c = :OUT
            WITH SYSTEM_MODE
            ORDER BY PW_Lent_At__c ASC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The registration whose QR ticket was scanned, with the people not yet in.
     * @param ticketCode the code, as stored
     * @return the registration, or null
     */
    public static PW_Registration__c registrationByCode(String ticketCode) {
        List<PW_Registration__c> found = [
            SELECT
                Id,
                PW_Event__c,
                PW_Status__c,
                PW_Party_Size__c,
                PW_Registrant__r.FirstName,
                PW_Registrant__r.LastName,
                (SELECT Id FROM PW_Attendees__r WHERE PW_Checked_In_At__c = NULL LIMIT 20)
            FROM PW_Registration__c
            WHERE PW_Check_In_Ref__c = :ticketCode
            WITH SYSTEM_MODE
            LIMIT 1
            FOR UPDATE
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Inserts records the service built.
     * @param records the records
     */
    public static void insertAll(List<SObject> records) {
        Database.insert(records, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Updates records the service built.
     * @param records the records
     */
    public static void updateAll(List<SObject> records) {
        Database.update(records, AccessLevel.SYSTEM_MODE);
    }

    /**
     * A kiosk's place, modes, and today, in its location's time zone.
     */
    public class KioskDay {
        /** The kiosk device. */
        public final Id deviceId;
        /** The kiosk's location, or null. */
        public final Id locationId;
        /** The kiosk's event, or null. */
        public final Id eventId;
        /** The kiosk's location and event. */
        public final Set<Id> places = new Set<Id>();
        /** The start of today. */
        public final Datetime starts;
        /** The start of tomorrow. */
        public final Datetime ends;
        private final Set<String> modes;

        /**
         * Reads the kiosk's place and today.
         * @param device the kiosk
         */
        public KioskDay(PW_Kiosk_Device__c device) {
            deviceId = device.Id;
            locationId = device.PW_Location__c;
            eventId = device.PW_Event__c;
            places.add(locationId);
            places.add(eventId);
            places.remove(null);
            modes = new Set<String>((device.PW_Kiosk_Mode__c ?? '').split(';'));
            String zoneId = device.PW_Location__r?.PW_Time_Zone__c;
            TimeZone zone = String.isBlank(zoneId) ? UserInfo.getTimeZone() : TimeZone.getTimeZone(zoneId);
            Datetime now = Datetime.now();
            Date localDay = now.addSeconds(zone.getOffset(now) / 1000).dateGmt();
            starts = midnight(zone, localDay);
            ends = midnight(zone, localDay.addDays(1));
        }

        /**
         * Says whether a shift is today at the kiosk's place.
         * @param shift a shift with its place and start
         * @return true when the kiosk may act on it
         */
        public Boolean holds(PW_Shift__c shift) {
            Datetime start = shift?.PW_Start__c;
            Boolean placed =
                shift != null && (places.contains(shift.PW_Location__c) || places.contains(shift.PW_Event__c));
            return placed && start != null && start >= starts && start < ends;
        }

        /**
         * Refuses when the kiosk was not set up with a mode.
         * @param mode the mode the operation needs
         */
        public void requireMode(String mode) {
            if (!modes.contains(mode) || (mode == 'Tickets' && eventId == null)) {
                throw PW_Exception.validation('PW_Error_Validation', 'The kiosk is not set up for ' + mode);
            }
        }

        private Datetime midnight(TimeZone zone, Date localDay) {
            Datetime asGmt = Datetime.newInstanceGmt(localDay, Time.newInstance(0, 0, 0, 0));
            return asGmt.addSeconds(-zone.getOffset(asGmt) / 1000);
        }
    }

    /**
     * The waivers the people on some assignments must sign for their roles: Active templates that
     * Active Waiver requirements put on the role, less those with a current, valid signature.
     */
    public class Waivers {
        final Map<Id, List<PW_Role_Requirement__c>> byRole = new Map<Id, List<PW_Role_Requirement__c>>();
        final Set<String> signed = new Set<String>();

        /**
         * Reads the waivers for the roles on these assignments, and their people's signatures.
         * @param rows assignments with their contact and shift role
         */
        public Waivers(List<PW_Assignment__c> rows) {
            Set<Id> roleIds = new Set<Id>();
            Set<Id> contactIds = new Set<Id>();
            for (PW_Assignment__c row : rows) {
                roleIds.add(row.PW_Shift__r.PW_Role__c);
                contactIds.add(row.PW_Contact__c);
            }
            Set<Id> templateIds = readRequirements(roleIds);
            if (templateIds.isEmpty()) {
                return;
            }
            for (PW_Waiver_Acceptance__c signature : validSignatures(contactIds, templateIds)) {
                signed.add('' + signature.PW_Contact__c + signature.PW_Waiver_Template__c);
            }
        }

        /**
         * Reads the waivers for one role, for a new person with no signatures.
         * @param roleId the role
         */
        public Waivers(Id roleId) {
            readRequirements(new Set<Id>{ roleId });
        }

        private Set<Id> readRequirements(Set<Id> roleIds) {
            Set<Id> templateIds = new Set<Id>();
            roleIds.remove(null);
            if (roleIds.isEmpty()) {
                return templateIds;
            }
            for (PW_Role_Requirement__c link : waiverRequirements(roleIds)) {
                if (!byRole.containsKey(link.PW_Role__c)) {
                    byRole.put(link.PW_Role__c, new List<PW_Role_Requirement__c>());
                }
                byRole.get(link.PW_Role__c).add(link);
                templateIds.add(link.PW_Requirement__r.PW_Waiver_Template__c);
            }
            return templateIds;
        }

        /**
         * The waivers one person must sign for one role.
         * @param contactId the person
         * @param roleId the shift's role
         * @return the waivers, each once
         */
        public List<PW_WaiverToSignDto> toSign(Id contactId, Id roleId) {
            Map<Id, PW_WaiverToSignDto> waivers = new Map<Id, PW_WaiverToSignDto>();
            List<PW_Role_Requirement__c> links = byRole.get(roleId) ?? new List<PW_Role_Requirement__c>();
            for (PW_Role_Requirement__c link : links) {
                PW_Waiver_Template__c template = link.PW_Requirement__r.PW_Waiver_Template__r;
                if (!signed.contains('' + contactId + template.Id) && !waivers.containsKey(template.Id)) {
                    waivers.put(template.Id, waiverToSign(template, contactId));
                }
            }
            return waivers.values();
        }

        private PW_WaiverToSignDto waiverToSign(PW_Waiver_Template__c template, Id contactId) {
            PW_WaiverToSignDto waiver = new PW_WaiverToSignDto();
            waiver.templateId = template.Id;
            waiver.name = template.Name;
            waiver.version = template.PW_Version__c?.intValue();
            waiver.bodyHtml = template.PW_Body__c;
            waiver.textDigest = template.PW_Body_Digest__c;
            waiver.forContactId = contactId;
            waiver.guardianSigning = template.PW_Requires_Guardian__c == true;
            return waiver;
        }
    }

    /**
     * The checks and record shapes behind PW_KioskCheckInService's operations: walk-up answers,
     * ticket outcomes and admitting a party, and hours from the check-in and check-out times.
     */
    public class Desk {
        /**
         * Hours between two times, to two places, up to the daily limit in Portwood Settings.
         * @param startAt the check-in time
         * @param endAt the check-out time
         * @return the hours
         */
        public Decimal hoursBetween(Datetime startAt, Datetime endAt) {
            Decimal hours = Decimal.valueOf(Math.max(0L, endAt.getTime() - startAt.getTime()))
                .divide(MILLIS_PER_HOUR, 2, RoundingMode.HALF_UP);
            return Math.min(hours, settings()?.PW_Daily_Hours_Limit__c ?? DEFAULT_DAILY_LIMIT);
        }

        /**
         * The Hours Status a check-out gets from the program's or the org's approval mode.
         * @param programMode the program's Hours Approval Mode, or blank
         * @return Approved or Pending
         */
        public String hoursStatus(String programMode) {
            String mode = String.isBlank(programMode) || programMode == 'Org Default'
                ? settings()?.PW_Hours_Approval_Mode__c
                : programMode;
            return mode == 'Automatic' ? 'Approved' : 'Pending';
        }

        PW_Settings__mdt settings() {
            return PW_Settings__mdt.getInstance('Default');
        }

        /**
         * Refuses walk-up answers without a shift and a name, or with too-long values.
         * @param request the walk-up's answers
         */
        public void validate(PW_WalkInRequestDto request) {
            Boolean valid =
                request?.shiftId?.getSObjectType() == PW_Shift__c.SObjectType &&
                fits(request.firstName, true) &&
                fits(request.lastName, true) &&
                fits(request.email, false) &&
                (String.isBlank(request.email) || request.email.trim().contains('@')) &&
                fits(request.phone, false) &&
                fits(request.emergencyContactName, false) &&
                fits(request.emergencyContactPhone, false);
            if (!valid) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A walk-up needs a shift and a name');
            }
        }

        Boolean fits(String value, Boolean required) {
            return String.isBlank(value) ? !required : value.trim().length() <= MAX_NAME;
        }

        /**
         * A new Contact from walk-up answers.
         * @param request the walk-up's answers
         * @return the unsaved Contact
         */
        public Contact newPerson(PW_WalkInRequestDto request) {
            return new Contact(
                FirstName = request.firstName.trim(),
                LastName = request.lastName.trim(),
                Email = request.email?.trim(),
                Phone = request.phone?.trim(),
                PW_Emergency_Contact_Name__c = request.emergencyContactName?.trim(),
                PW_Emergency_Contact_Phone__c = request.emergencyContactPhone?.trim()
            );
        }

        /**
         * What a scanned ticket means at this kiosk's event.
         * @param registration the registration with the code, or null
         * @param eventId the kiosk's event
         * @return Admitted, AlreadyAdmitted, WrongEvent, Cancelled, or NotFound
         */
        public String outcomeOf(PW_Registration__c registration, Id eventId) {
            if (registration == null) {
                return 'NotFound';
            }
            if (registration.PW_Event__c != eventId) {
                return 'WrongEvent';
            }
            if (registration.PW_Status__c == 'Attended') {
                return 'AlreadyAdmitted';
            }
            // Only a booked ticket gets in; a cancelled, waitlisted, or no-show ticket shows as cancelled.
            return registration.PW_Status__c == 'Registered' ? 'Admitted' : 'Cancelled';
        }

        /**
         * Marks the Registration Attended and stamps each Attendee's check-in time.
         * @param registration the registration with its Attendees not yet in
         */
        public void admit(PW_Registration__c registration) {
            Datetime now = Datetime.now();
            List<SObject> changes = new List<SObject>{
                new PW_Registration__c(Id = registration.Id, PW_Status__c = 'Attended')
            };
            for (PW_Attendee__c attendee : registration.PW_Attendees__r) {
                changes.add(new PW_Attendee__c(Id = attendee.Id, PW_Checked_In_At__c = now));
            }
            updateAll(changes);
        }
    }
}
