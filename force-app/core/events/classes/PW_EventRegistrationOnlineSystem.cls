/**
 * Record access for the portal's event pages and bookings: published Events with their Ticket
 * Types and Sessions, the Registrations and Attendees that use their spots, and the Contacts that
 * book them.
 *
 * Why system mode and without sharing: the portal guest user holds no object permissions and no
 * sharing (by design, see the guest-safe endpoint standards), yet the public Events page must read
 * published events, and a booking must find or add the Contact and save its Registration and
 * Attendees. Only PW_EventRegistrationOnlineService calls this class. It reads published events
 * for anyone, and reads or changes Registrations only after it has tied them to the resolved
 * identity's Contact (or to the Contact an email address names, for a public booking). Every query
 * filters by Ids or values the service passes as binds, and nothing here returns records to a
 * client: the service turns them into allow-listed DTOs.
 */
public without sharing class PW_EventRegistrationOnlineSystem {
    /** The Registration Statuses that hold a spot. */
    public static final List<String> HOLDING = new List<String>{ 'Registered', 'Attended' };
    /** The Registration Statuses that hold a spot or a place in line. */
    public static final List<String> LIVE = new List<String>{ 'Registered', 'Attended', 'Waitlisted' };

    private static final Integer MAX_ROWS = 2000;
    private static final String EVENT_FIELDS =
        'SELECT Id, Name, PW_Status__c, PW_Start__c, PW_End__c, PW_Capacity__c, PW_Reserved_Spots__c, ' +
        'PW_Registration_Opens__c, PW_Registration_Closes__c, PW_Waitlist_Enabled__c, PW_Show_On_Portal__c, ' +
        'PW_Visibility__c, PW_Description__c, PW_Virtual_Link__c, PW_Location__r.Name, ' +
        '(SELECT Id, Name, PW_Price__c, PW_Capacity__c, PW_Sales_Start__c, PW_Sales_End__c, ' +
        'PW_Requires_Waiver__c, PW_Minimum_Age__c, PW_Active__c FROM PW_Ticket_Types__r ORDER BY PW_Price__c, Name), ' +
        '(SELECT Id, Name, PW_Start__c, PW_End__c, PW_Room__c, PW_Capacity__c FROM PW_Sessions__r ORDER BY PW_Start__c, Name) ' +
        'FROM PW_Event__c WHERE ';

    /**
     * Published events shown on the portal to everyone, in date order, that have not ended.
     * @param filter which events to read; its values go in as binds
     * @return the events with their Ticket Types, Sessions, and Location name
     */
    public static List<PW_Event__c> publicEvents(PublicFilter filter) {
        String condition =
            'PW_Status__c = :published AND PW_Show_On_Portal__c = TRUE AND PW_Visibility__c = :visibility ' +
            'AND PW_End__c >= :fromTime AND PW_Start__c < :toTime';
        Map<String, Object> binds = new Map<String, Object>{
            'published' => PW_EventRegistrationOnlineRules.PUBLISHED,
            'visibility' => PW_EventRegistrationOnlineRules.PUBLIC_VISIBILITY,
            'fromTime' => filter.fromTime,
            'toTime' => filter.toTime,
            'maxEvents' => filter.maxEvents
        };
        if (!filter.programIds.isEmpty()) {
            condition += ' AND PW_Program__c IN :programIds';
            binds.put('programIds', filter.programIds);
        }
        if (!filter.chapterIds.isEmpty()) {
            condition += ' AND PW_Program__r.PW_Chapter__c IN :chapterIds';
            binds.put('chapterIds', filter.chapterIds);
        }
        if (String.isNotBlank(filter.searchText)) {
            condition += ' AND Name LIKE :searchText';
            binds.put('searchText', '%' + filter.searchText + '%');
        }
        return Database.queryWithBinds(
            EVENT_FIELDS + condition + ' ORDER BY PW_Start__c, Name LIMIT :maxEvents',
            binds,
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * Events by Id, whatever their status; the service decides what each caller may see.
     * @param eventIds the events
     * @return the events with their Ticket Types, Sessions, and Location name
     */
    public static List<PW_Event__c> eventsById(Set<Id> eventIds) {
        return Database.queryWithBinds(
            EVENT_FIELDS + 'Id IN :eventIds LIMIT :maxRows',
            new Map<String, Object>{ 'eventIds' => eventIds, 'maxRows' => MAX_ROWS },
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * Registrations on the events that hold a spot or a place in line, with their Attendees, in
     * waitlist order.
     * @param eventIds the events
     * @return the registrations
     */
    public static List<PW_Registration__c> liveRegistrations(Set<Id> eventIds) {
        return [
            SELECT
                Id,
                PW_Event__c,
                PW_Registrant__c,
                PW_Ticket_Type__c,
                PW_Status__c,
                PW_Party_Size__c,
                PW_Waitlist_Position__c,
                PW_Check_In_Ref__c,
                PW_Amount_Due__c,
                PW_Payment_Status__c,
                PW_Hold_Expires__c,
                (SELECT PW_Ticket_Type__c, PW_Session_Choices__c FROM PW_Attendees__r)
            FROM PW_Registration__c
            WHERE PW_Event__c IN :eventIds AND PW_Status__c IN :LIVE
            WITH SYSTEM_MODE
            ORDER BY PW_Waitlist_Position__c NULLS LAST, PW_Registered_On__c, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Registrations by Id with what a ticket shows: the event, its place, and the attendees.
     * @param registrationIds the registrations
     * @return the registrations that still exist
     */
    public static List<PW_Registration__c> registrationsById(Set<Id> registrationIds) {
        return [
            SELECT
                Id,
                PW_Event__c,
                PW_Event__r.Name,
                PW_Event__r.PW_Start__c,
                PW_Event__r.PW_Location__r.Name,
                PW_Registrant__c,
                PW_Status__c,
                PW_Party_Size__c,
                PW_Check_In_Ref__c,
                PW_Waitlist_Position__c,
                (SELECT PW_Contact__r.Name, PW_Guest_Name__c FROM PW_Attendees__r ORDER BY Name)
            FROM PW_Registration__c
            WHERE Id IN :registrationIds
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * A person's own registrations, newest event first.
     * @param contactId the resolved identity's Contact
     * @param maxRows the most registrations to read
     * @return the registrations with their event, place, and attendees
     */
    public static List<PW_Registration__c> registrationsFor(Id contactId, Integer maxRows) {
        return [
            SELECT
                Id,
                PW_Event__r.Name,
                PW_Event__r.PW_Start__c,
                PW_Event__r.PW_Location__r.Name,
                PW_Status__c,
                PW_Party_Size__c,
                PW_Check_In_Ref__c,
                (SELECT PW_Contact__r.Name, PW_Guest_Name__c FROM PW_Attendees__r ORDER BY Name)
            FROM PW_Registration__c
            WHERE PW_Registrant__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY PW_Event__r.PW_Start__c DESC, Id
            LIMIT :maxRows
        ];
    }

    /**
     * Whether an Invite names the person for the event.
     * @param eventId the Invite Only event
     * @param contactId the resolved identity's Contact
     * @return true when an Invite opens the event to the person
     */
    public static Boolean isInvited(Id eventId, Id contactId) {
        return ![
                SELECT Id
                FROM PW_Invite__c
                WHERE PW_Event__c = :eventId AND PW_Contact__c = :contactId
                WITH SYSTEM_MODE
                LIMIT 1
            ]
            .isEmpty();
    }

    /**
     * The Contact for an email address, or a new Contact with the names given when none has it.
     * @param normalizedEmail a lowercase, trimmed address
     * @param firstName the first name for a new Contact
     * @param lastName the last name for a new Contact
     * @return the Contact Id
     */
    public static Id contactForEmail(String normalizedEmail, String firstName, String lastName) {
        Id known = PW_IdentitySystem.contactIdsByEmail(new Set<String>{ normalizedEmail }).get(normalizedEmail);
        if (known != null) {
            return known;
        }
        Contact person = new Contact(FirstName = firstName, LastName = lastName, Email = normalizedEmail);
        Database.insert(person, AccessLevel.SYSTEM_MODE);
        return person.Id;
    }

    /**
     * Saves new Registrations, then their Attendees, each linked to the Registration it belongs to.
     * @param booking the Registration and its Attendees, not yet saved
     */
    public static void saveBooking(PW_EventRegistrationOnlineBooking booking) {
        Database.insert(booking.registration, AccessLevel.SYSTEM_MODE);
        for (PW_Attendee__c attendee : booking.attendees) {
            attendee.PW_Registration__c = booking.registration.Id;
        }
        Database.insert(booking.attendees, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Saves changed Registrations, such as a cancelled one and those it moved up the waitlist.
     * @param registrations saved registrations with changed fields
     */
    public static void updateRegistrations(List<PW_Registration__c> registrations) {
        if (!registrations.isEmpty()) {
            Database.update(registrations, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * The public Events page's filters, checked by the service.
     */
    public inherited sharing class PublicFilter {
        /** Events that end at or after this time. */
        public Datetime fromTime;
        /** Events that start before this time. */
        public Datetime toTime;
        /** Only these Programs, or every Program when empty. */
        public Set<Id> programIds = new Set<Id>();
        /** Only Programs in these Chapters, or every Chapter when empty. */
        public Set<Id> chapterIds = new Set<Id>();
        /** Only events whose name contains this text, or every event when blank. */
        public String searchText;
        /** The most events to read. */
        public Integer maxEvents;
    }
}
