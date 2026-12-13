/**
 * Who may take which waitlisted shift, for `PW_WaitlistCoreService`: the Eligibility service's
 * answers (asked at most 50 shifts and 200 people a call), and the times each person in line is
 * already booked, so nobody is promoted onto two shifts at once.
 */
public inherited sharing class PW_WaitlistCoreChecks {
    private static final Integer SHIFTS_PER_CHECK = 50;
    private static final Integer CONTACTS_PER_CHECK = 200;
    private static final String OVERLAP_KEY = 'PW_Error_Asg_Overlap';
    private static final String NOT_ELIGIBLE_KEY = 'PW_Error_Asg_Not_Eligible';

    private final Map<String, PW_EligibilityResultDto> byPair = new Map<String, PW_EligibilityResultDto>();
    private final Map<Id, List<PW_Shift__c>> booked = new Map<Id, List<PW_Shift__c>>();

    /**
     * Asks Eligibility about every person in line against their own shift.
     * @param rows the waitlisted Assignments
     * @return these checks
     */
    public PW_WaitlistCoreChecks forRows(List<PW_Assignment__c> rows) {
        Set<Id> contactIds = new Set<Id>();
        Set<Id> shiftIds = new Set<Id>();
        for (PW_Assignment__c row : rows) {
            Boolean newShift = !shiftIds.contains(row.PW_Shift__c);
            if (newShift && shiftIds.size() == SHIFTS_PER_CHECK || contactIds.size() == CONTACTS_PER_CHECK) {
                ask(contactIds, shiftIds);
                contactIds = new Set<Id>();
                shiftIds = new Set<Id>();
            }
            shiftIds.add(row.PW_Shift__c);
            contactIds.add(row.PW_Contact__c);
        }
        ask(contactIds, shiftIds);
        return this;
    }

    private void ask(Set<Id> contactIds, Set<Id> shiftIds) {
        contactIds.remove(null);
        if (contactIds.isEmpty()) {
            return;
        }
        List<PW_EligibilityResultDto> results = PW_EligibilityServices.checks()
            .checkEligibility(new List<Id>(contactIds), new List<Id>(shiftIds));
        for (PW_EligibilityResultDto result : results) {
            byPair.put(key(result.contactId, result.shiftId), result);
        }
    }

    /**
     * Says whether Eligibility let the person take their shift. No answer counts as yes.
     * @param row a waitlisted Assignment
     * @return true when they may take it
     */
    public Boolean isEligible(PW_Assignment__c row) {
        PW_EligibilityResultDto check = byPair.get(key(row.PW_Contact__c, row.PW_Shift__c));
        return check == null || check.eligible == true;
    }

    /**
     * Sets stillEligible on each entry of a line.
     * @param line the waitlisted Assignments, in order
     * @param entries their entries, in the same order
     * @return the entries
     */
    public List<PW_WaitlistEntryDto> mark(List<PW_Assignment__c> line, List<PW_WaitlistEntryDto> entries) {
        for (Integer i = 0; i < line.size(); i++) {
            entries[i].stillEligible = isEligible(line[i]);
        }
        return entries;
    }

    /**
     * Reads the bookings each person in line already holds at times that touch the pass's shifts.
     * @param pass the promotion pass
     */
    public void addBookings(PW_WaitlistCorePass pass) {
        Set<Id> contactIds = pass.waitingContacts();
        if (contactIds.isEmpty()) {
            return;
        }
        Datetime earliest;
        Datetime latest;
        for (PW_Shift__c shift : pass.shifts.values()) {
            earliest = earliest == null || shift.PW_Start__c < earliest ? shift.PW_Start__c : earliest;
            latest = latest == null || shift.PW_End__c > latest ? shift.PW_End__c : latest;
        }
        for (PW_Assignment__c row : PW_WaitlistCoreSystem.bookingsBetween(contactIds, earliest, latest)) {
            addBooking(row.PW_Contact__c, row.PW_Shift__r);
        }
    }

    /**
     * Remembers a booking, so the same person is not promoted onto an overlapping shift.
     * @param contactId the person
     * @param shift the shift they are booked on
     */
    public void addBooking(Id contactId, PW_Shift__c shift) {
        if (!booked.containsKey(contactId)) {
            booked.put(contactId, new List<PW_Shift__c>());
        }
        booked.get(contactId).add(shift);
    }

    /**
     * Why a person cannot take the shift now.
     * @param row the waitlisted Assignment
     * @param shift its shift
     * @return the label key of the reason, or null when they can take it
     */
    public String reasonToSkip(PW_Assignment__c row, PW_Shift__c shift) {
        if (!isEligible(row)) {
            return blockingKey(byPair.get(key(row.PW_Contact__c, row.PW_Shift__c)));
        }
        List<PW_Shift__c> others = booked.get(row.PW_Contact__c);
        for (PW_Shift__c other : others == null ? new List<PW_Shift__c>() : others) {
            if (other.Id != shift.Id && other.PW_Start__c < shift.PW_End__c && other.PW_End__c > shift.PW_Start__c) {
                return OVERLAP_KEY;
            }
        }
        return null;
    }

    private String blockingKey(PW_EligibilityResultDto check) {
        for (
            PW_EligibilityReasonDto reason : check.reasons == null ? new List<PW_EligibilityReasonDto>() : check.reasons
        ) {
            if (reason.blocking == true && String.isNotBlank(reason.messageKey)) {
                return reason.messageKey;
            }
        }
        return NOT_ELIGIBLE_KEY;
    }

    private static String key(Id contactId, Id shiftId) {
        return String.valueOf(contactId) + String.valueOf(shiftId);
    }
}
