/**
 * Reads and writes for the portal part of the Assignment service.
 *
 * Why without sharing and system mode: in small org mode the portal runs as the site guest user,
 * which by design has no object or field access and no sharing (CLAUDE.md, guest-safe endpoints),
 * yet a signed-in volunteer must be able to book a shift. The generated PW_GuestAssignmentResource
 * resolves the session through PW_IdentityResolver and checks its scope before
 * PW_AssignmentPortalService runs, and every method here is limited to the Contact that session
 * resolved to, or to the members of a group or household that Contact may book for, or to a shift
 * that Contact leads. Nothing here takes a client Id without checking it against that scope:
 * shifts are read only to be booked or to check who leads them, a booking read by Id is checked
 * against its owner by PW_AssignmentPortalSelector before anything is done with it, and bookings
 * are written only for checked people. Values always go in bind variables. Eligibility runs
 * through PW_EligibilityChecksSystem.checkForContacts, the Eligibility module's system-mode route,
 * with Contacts the service already resolved or checked, never Ids taken as sent.
 */
public without sharing class PW_AssignmentPortalSystem {
    private static final Integer MAX_ROWS = 2000;
    private static final Set<String> HOLDING = new Set<String>{ 'Requested', 'Confirmed', 'Checked In' };

    /** Answers whether resolved people may take shifts. Tests swap in a double. */
    public interface Checks {
        /**
         * Checks people against shifts in one call.
         * @param contactIds the people, resolved or checked by the caller
         * @param shiftIds the shifts
         * @return each person's answers, one per shift, by Contact Id
         */
        Map<Id, List<PW_EligibilityResultDto>> forContacts(Set<Id> contactIds, Set<Id> shiftIds);
    }

    @TestVisible
    private static Checks checks = new SystemChecks();

    /**
     * Asks Eligibility, in system mode and in one call, whether each person may take the shift.
     * @param contactIds the people, resolved or checked by the service
     * @param shiftId the shift
     * @return each person's answer by Contact Id
     */
    public Map<Id, PW_EligibilityResultDto> eligibility(Set<Id> contactIds, Id shiftId) {
        Map<Id, PW_EligibilityResultDto> byContact = new Map<Id, PW_EligibilityResultDto>();
        if (contactIds.isEmpty()) {
            return byContact;
        }
        Map<Id, List<PW_EligibilityResultDto>> answers = checks.forContacts(contactIds, new Set<Id>{ shiftId });
        for (Id contactId : answers.keySet()) {
            for (PW_EligibilityResultDto answer : answers.get(contactId)) {
                if (answer.shiftId == shiftId) {
                    byContact.put(contactId, answer);
                }
            }
        }
        return byContact;
    }

    // The real checks: the Eligibility module's system-mode route for portal services.
    private class SystemChecks implements Checks {
        /**
         * Checks the people through PW_EligibilityChecksSystem.checkForContacts.
         * @param contactIds the people
         * @param shiftIds the shifts
         * @return each person's answers by Contact Id
         */
        public Map<Id, List<PW_EligibilityResultDto>> forContacts(Set<Id> contactIds, Set<Id> shiftIds) {
            return PW_EligibilityChecksSystem.checkForContacts(contactIds, shiftIds);
        }
    }

    /**
     * Reads one shift to book, locked until the booking commits so two people cannot take the last
     * spot at once.
     * @param shiftId the shift
     * @return the shift with its capacity, status, times, role, place, and who may see it, or null
     */
    public PW_Shift__c shiftToBook(Id shiftId) {
        List<PW_Shift__c> shifts = [
            SELECT
                Id,
                Name,
                PW_Start__c,
                PW_End__c,
                PW_Capacity__c,
                PW_Filled__c,
                PW_Open_Ended__c,
                PW_Status__c,
                PW_Visibility__c,
                PW_Role__r.Name,
                PW_Role__r.PW_Worker_Type__c,
                PW_Role__r.PW_Visibility__c,
                PW_Role__r.PW_Program__r.PW_Visibility__c,
                PW_Location__r.Name,
                PW_Location__r.PW_Time_Zone__c,
                PW_Role__r.PW_Location__r.Name,
                PW_Role__r.PW_Location__r.PW_Time_Zone__c
            FROM PW_Shift__c
            WHERE Id = :shiftId
            WITH SYSTEM_MODE
            LIMIT 1
            FOR UPDATE
        ];
        return shifts.isEmpty() ? null : shifts[0];
    }

    /**
     * Reads the bookings that matter to booking these people on one shift: their live bookings and
     * the line on this shift, and their held bookings on other shifts at an overlapping time.
     * @param shift the shift being booked
     * @param contactIds the people being booked, already checked against the signed-in scope
     * @return the bookings
     */
    public List<PW_Assignment__c> bookingsAround(PW_Shift__c shift, Set<Id> contactIds) {
        Id shiftId = shift.Id;
        Datetime startsAt = shift.PW_Start__c;
        Datetime endsAt = shift.PW_End__c;
        return [
            SELECT Id, PW_Shift__c, PW_Contact__c, PW_Status__c, PW_Waitlist_Position__c
            FROM PW_Assignment__c
            WHERE
                PW_Status__c != 'Cancelled'
                AND ((PW_Shift__c = :shiftId
                AND (PW_Contact__c IN :contactIds
                OR PW_Status__c = 'Waitlisted'))
                OR (PW_Contact__c IN :contactIds
                AND PW_Status__c IN :HOLDING
                AND PW_Shift__r.PW_Start__c < :endsAt
                AND PW_Shift__r.PW_End__c > :startsAt))
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Finds which of these people the signed-in person may book: members of a group they lead
     * (with that group), people in the household they manage (with no group), and themselves.
     * @param leaderId the signed-in person's Contact
     * @param contactIds the people asked for
     * @return the group each allowed person is booked through, by Contact Id (null for no group)
     */
    public Map<Id, Id> bookableBy(Id leaderId, Set<Id> contactIds) {
        Set<Id> everyone = contactIds.clone();
        everyone.add(leaderId);
        Map<Id, Id> allowed = new Map<Id, Id>();
        for (Contact person : householdOf(leaderId, everyone)) {
            allowed.put(person.Id, null);
        }
        allowed.put(leaderId, null);
        List<PW_Group_Member__c> memberships = [
            SELECT PW_Contact__c, PW_Volunteer_Group__c, PW_Member_Type__c, PW_Volunteer_Group__r.PW_Leader__c
            FROM PW_Group_Member__c
            WHERE PW_Contact__c IN :everyone
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
        Set<Id> ledGroups = new Set<Id>();
        for (PW_Group_Member__c membership : memberships) {
            Boolean leads = membership.PW_Contact__c == leaderId && membership.PW_Member_Type__c == 'Leader';
            if (leads || membership.PW_Volunteer_Group__r.PW_Leader__c == leaderId) {
                ledGroups.add(membership.PW_Volunteer_Group__c);
            }
        }
        for (PW_Group_Member__c membership : memberships) {
            if (ledGroups.contains(membership.PW_Volunteer_Group__c) && membership.PW_Contact__c != leaderId) {
                allowed.put(membership.PW_Contact__c, membership.PW_Volunteer_Group__c);
            }
        }
        return allowed;
    }

    /**
     * Saves new bookings made for checked people.
     * @param bookings the bookings
     */
    public void insertBookings(List<PW_Assignment__c> bookings) {
        Database.insert(bookings, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Reads one booking by Id, locked until the cancel commits, with what its email needs. The
     * caller checks the owner before using it.
     * @param assignmentId the booking
     * @return the booking, or null
     */
    public PW_Assignment__c bookingToCancel(Id assignmentId) {
        List<PW_Assignment__c> rows = [
            SELECT
                Id,
                PW_Shift__c,
                PW_Contact__c,
                PW_Status__c,
                PW_Waitlist_Position__c,
                PW_Shift__r.Name,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_Location__r.Name,
                PW_Shift__r.PW_Location__r.PW_Time_Zone__c,
                PW_Shift__r.PW_Role__r.PW_Location__r.Name,
                PW_Shift__r.PW_Role__r.PW_Location__r.PW_Time_Zone__c
            FROM PW_Assignment__c
            WHERE Id = :assignmentId
            WITH SYSTEM_MODE
            LIMIT 1
            FOR UPDATE
        ];
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * Saves a cancelled booking of the signed-in person.
     * @param booking the booking, already checked to be theirs
     */
    public void saveCancel(PW_Assignment__c booking) {
        Database.update(booking, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Reads the signed-in person's own bookings on shifts that start in a time span.
     * @param contactId the signed-in person's Contact
     * @param fromTime the start of the span, included
     * @param toTime the end of the span, excluded
     * @return the bookings, cancelled ones left out, by start time
     */
    public List<PW_Assignment__c> scheduleOf(Id contactId, Datetime fromTime, Datetime toTime) {
        return [
            SELECT
                Id,
                PW_Shift__c,
                PW_Contact__c,
                PW_Status__c,
                PW_Worker_Type__c,
                PW_Hours__c,
                PW_Check_In_Time__c,
                PW_Check_Out_Time__c,
                PW_First_Shift__c,
                PW_Held_For_Name__c,
                PW_Waitlist_Position__c,
                PW_Contact__r.Name,
                PW_Contact__r.PW_Shifts_Completed__c,
                PW_Shift__r.Name,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_End__c,
                PW_Shift__r.PW_Role__r.Name,
                PW_Shift__r.PW_Location__r.Name,
                PW_Shift__r.PW_Location__r.PW_Time_Zone__c,
                PW_Shift__r.PW_Role__r.PW_Location__r.Name,
                PW_Shift__r.PW_Role__r.PW_Location__r.PW_Time_Zone__c
            FROM PW_Assignment__c
            WHERE
                PW_Contact__c = :contactId
                AND PW_Status__c != 'Cancelled'
                AND PW_Shift__r.PW_Start__c >= :fromTime
                AND PW_Shift__r.PW_Start__c < :toTime
            WITH SYSTEM_MODE
            ORDER BY PW_Shift__r.PW_Start__c, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads a shift with who leads it and when, so the caller can check the lead.
     * @param shiftId the shift
     * @return the shift, or null
     */
    public PW_Shift__c shiftToLead(Id shiftId) {
        List<PW_Shift__c> shifts = [
            SELECT
                Id,
                PW_Lead_Contact__c,
                PW_Start__c,
                PW_End__c,
                PW_Location__r.Name,
                PW_Location__r.PW_Time_Zone__c,
                PW_Role__r.PW_Location__r.Name,
                PW_Role__r.PW_Location__r.PW_Time_Zone__c
            FROM PW_Shift__c
            WHERE Id = :shiftId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return shifts.isEmpty() ? null : shifts[0];
    }

    /**
     * Reads the shifts a lead leads that start on the days asked, in the running user's time zone,
     * soonest first, at most 50.
     * @param leadId the signed-in lead's Contact
     * @param fromDate the first day
     * @param toDate the last day
     * @return the shifts as ShiftViews
     */
    public List<PW_ShiftViewDto> shiftsLedBy(Id leadId, Date fromDate, Date toDate) {
        List<PW_ShiftViewDto> views = new List<PW_ShiftViewDto>();
        for (PW_Shift__c shift : [
            SELECT
                Id,
                PW_Role__c,
                PW_Role__r.Name,
                PW_Role__r.PW_Program__r.Name,
                PW_Start__c,
                PW_End__c,
                PW_Capacity__c,
                PW_Filled__c,
                PW_Open_Spots__c,
                PW_Status__c,
                PW_Visibility__c,
                PW_Location__c,
                PW_Location__r.Name,
                PW_Role__r.PW_Location__c,
                PW_Role__r.PW_Location__r.Name,
                PW_Lead_Contact__r.Name
            FROM PW_Shift__c
            WHERE
                PW_Lead_Contact__c = :leadId
                AND DAY_ONLY(convertTimezone(PW_Start__c)) >= :fromDate
                AND DAY_ONLY(convertTimezone(PW_Start__c)) <= :toDate
            WITH SYSTEM_MODE
            ORDER BY PW_Start__c ASC
            LIMIT 50
        ]) {
            views.add(shiftView(shift));
        }
        return views;
    }

    // One shift as a ShiftView; the shift's own place, else its role's.
    private static PW_ShiftViewDto shiftView(PW_Shift__c shift) {
        PW_ShiftViewDto view = new PW_ShiftViewDto();
        view.shiftId = shift.Id;
        view.roleId = shift.PW_Role__c;
        view.roleName = shift.PW_Role__r?.Name;
        view.programName = shift.PW_Role__r?.PW_Program__r?.Name;
        view.startsAt = shift.PW_Start__c;
        view.endsAt = shift.PW_End__c;
        view.capacity = shift.PW_Capacity__c?.intValue();
        view.filled = shift.PW_Filled__c?.intValue();
        view.openSpots = shift.PW_Open_Spots__c?.intValue();
        view.status = shift.PW_Status__c;
        view.visibility = shift.PW_Visibility__c;
        view.locationId = shift.PW_Location__c ?? shift.PW_Role__r?.PW_Location__c;
        view.locationName = shift.PW_Location__r?.Name ?? shift.PW_Role__r?.PW_Location__r?.Name;
        view.leadName = shift.PW_Lead_Contact__r?.Name;
        return view;
    }

    /**
     * Reads everyone on a shift the signed-in lead leads, cancelled bookings left out.
     * @param shiftId the shift, already checked to be led by the signed-in person
     * @return the bookings, by name
     */
    public List<PW_Assignment__c> rosterOfLed(Id shiftId) {
        return [
            SELECT
                Id,
                PW_Shift__c,
                PW_Contact__c,
                PW_Status__c,
                PW_Worker_Type__c,
                PW_Hours__c,
                PW_Check_In_Time__c,
                PW_Check_Out_Time__c,
                PW_First_Shift__c,
                PW_Held_For_Name__c,
                PW_Waitlist_Position__c,
                PW_Contact__r.Name,
                PW_Contact__r.PW_Shifts_Completed__c,
                PW_Shift__r.Name,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_End__c,
                PW_Shift__r.PW_Role__r.Name,
                PW_Shift__r.PW_Location__r.Name,
                PW_Shift__r.PW_Location__r.PW_Time_Zone__c,
                PW_Shift__r.PW_Role__r.PW_Location__r.Name,
                PW_Shift__r.PW_Role__r.PW_Location__r.PW_Time_Zone__c
            FROM PW_Assignment__c
            WHERE PW_Shift__c = :shiftId AND PW_Status__c != 'Cancelled'
            WITH SYSTEM_MODE
            ORDER BY PW_Contact__r.Name, Id
            LIMIT :MAX_ROWS
        ];
    }

    // The asked-for people who share a household Account with a leader who manages that household.
    private List<Contact> householdOf(Id leaderId, Set<Id> everyone) {
        List<Contact> people = [
            SELECT Id, AccountId, PW_Manages_Household__c, Account.PW_Is_Household__c
            FROM Contact
            WHERE Id IN :everyone
            WITH SYSTEM_MODE
        ];
        Contact leader;
        for (Contact person : people) {
            if (person.Id == leaderId) {
                leader = person;
            }
        }
        List<Contact> household = new List<Contact>();
        Boolean manages = leader != null && leader.AccountId != null && leader.PW_Manages_Household__c;
        if (!manages || leader.Account.PW_Is_Household__c != true) {
            return household;
        }
        for (Contact person : people) {
            if (person.AccountId == leader.AccountId) {
                household.add(person);
            }
        }
        return household;
    }
}
