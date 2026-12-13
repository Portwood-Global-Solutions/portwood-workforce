/**
 * Reads and writes for the portal part of the Assignment service.
 *
 * Why without sharing and system mode: in small org mode the portal runs as the site guest user,
 * which by design has no object or field access and no sharing (CLAUDE.md, guest-safe endpoints),
 * yet a signed-in volunteer must be able to book a shift. The generated PW_GuestAssignmentResource
 * resolves the session through PW_IdentityResolver and checks its scope before
 * PW_AssignmentPortalService runs, and every method here is limited to the Contact that session
 * resolved to, or to the members of a group or household that Contact may book for. Nothing here
 * takes a client Id without checking it against that scope: shifts are read only to be booked, and
 * bookings are written only for checked people. Values always go in bind variables. Eligibility
 * runs through PW_EligibilityChecksSystem.checkForContacts, the Eligibility module's system-mode
 * route, with Contacts the service already resolved or checked, never Ids taken as sent.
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
