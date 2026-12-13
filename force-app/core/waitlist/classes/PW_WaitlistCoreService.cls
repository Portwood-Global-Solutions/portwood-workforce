/**
 * The waitlist: the line for full shifts (score/contracts/waitlist.yaml, part Core).
 *
 * - Staff operations (`listWaitlist`, `promoteManually`, `reorderWaitlist`) read and write in user
 *   mode through `PW_WaitlistCoreSelector`, so a user without a Portwood permission set sees and
 *   changes nothing.
 * - `promoteNext` is called by other services after a booking is cancelled or a shift grows, often
 *   inside a portal request, so it reads and writes through `PW_WaitlistCoreSystem`. It fills only
 *   open spots, in line order, skipping anyone the Eligibility service says no to or who is now
 *   booked at the same time; a skipped person keeps their place and is told why once per shift.
 * - `getMyWaitlistPlace` answers only about the resolved identity's own Assignment.
 *
 * Emails go through Messaging.sendTemplated after the changes are saved. A failed send is logged to
 * PW_ErrorLog and never undoes a promotion: the person has the spot either way.
 */
public with sharing class PW_WaitlistCoreService implements PW_IWaitlistCoreService {
    /** Assignment status of a person in line. */
    public static final String WAITLISTED = 'Waitlisted';
    /** Assignment status of a booked person. */
    public static final String CONFIRMED = 'Confirmed';
    /** Template for a person moved onto the shift. */
    public static final String PROMOTED_TEMPLATE = 'PW_Waitlist_Promoted';
    /** Template for a person skipped because they cannot take the shift now. */
    public static final String SKIPPED_TEMPLATE = 'PW_Waitlist_Skipped';

    private static final Integer MAX_ITEMS = 200;
    private static final String SETTINGS_RECORD = 'Default';

    @TestVisible
    private static Boolean autoPromoteOverride;

    private final PW_WaitlistCoreSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_WaitlistCoreService() {
        this.selector = new PW_WaitlistCoreSelector();
    }

    /**
     * Lists the line for a shift in order, with whether each person may still take the shift.
     * @param shiftId the shift
     * @return one entry per person in line
     */
    public List<PW_WaitlistEntryDto> listWaitlist(Id shiftId) {
        if (shiftId == null || selector.selectShifts(new Set<Id>{ shiftId }).isEmpty()) {
            throw notFound();
        }
        List<PW_Assignment__c> line = selector.selectLines(new Set<Id>{ shiftId });
        return new PW_WaitlistCoreChecks().forRows(line).mark(line, toEntries(line));
    }

    /**
     * Fills open spots on these shifts from their lines. Does nothing while Fill From Waitlist
     * Automatically is off.
     * @param shiftIds the shifts, at most 200
     * @return one result per shift that is still open
     */
    public List<PW_PromotionResultDto> promoteNext(List<Id> shiftIds) {
        if (shiftIds == null || shiftIds.isEmpty() || !new Guard().autoPromote()) {
            return new List<PW_PromotionResultDto>();
        }
        if (shiftIds.size() > MAX_ITEMS) {
            throw PW_Exception.validation('PW_Error_Too_Many', 'promoteNext takes at most 200 shifts');
        }
        PW_WaitlistCorePass pass = new PW_WaitlistCorePass()
            .open(PW_WaitlistCoreSystem.shiftsById(new Set<Id>(shiftIds)));
        pass.addLines(PW_WaitlistCoreSystem.linesFor(pass.shifts.keySet()));
        PW_WaitlistCoreChecks checks = new PW_WaitlistCoreChecks().forRows(pass.waiting());
        checks.addBookings(pass);
        pass.fillInOrder(checks);
        PW_WaitlistCoreSystem.saveAssignments(pass.changedRows());
        new PW_WaitlistCoreNotices(pass).sendAll();
        return pass.results();
    }

    /**
     * Moves chosen people off the line onto their shifts, past the line order.
     * @param assignmentIds the waitlisted Assignments, at most 200
     * @return one result per shift
     */
    public List<PW_PromotionResultDto> promoteManually(List<Id> assignmentIds) {
        Set<Id> chosen = assignmentIds == null ? new Set<Id>() : new Set<Id>(assignmentIds);
        chosen.remove(null);
        if (chosen.isEmpty() || chosen.size() > MAX_ITEMS) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'promoteManually takes 1 to 200 Assignments');
        }
        Set<Id> shiftIds = new Guard().shiftsOfWaitlisted(selector.selectAssignments(chosen), chosen);
        PW_WaitlistCorePass pass = new PW_WaitlistCorePass().open(selector.selectShifts(shiftIds));
        pass.addLines(selector.selectLines(shiftIds));
        pass.fillChosen(chosen);
        Database.update(pass.changedRows(), AccessLevel.USER_MODE);
        new PW_WaitlistCoreNotices(pass).sendPromoted();
        return pass.results();
    }

    /**
     * Puts the line for one shift in a new order. The list must hold exactly the people in line now.
     * @param shiftId the shift
     * @param orderedAssignmentIds every waitlisted Assignment on the shift, in the new order
     * @return the line in its new order
     */
    public List<PW_WaitlistEntryDto> reorderWaitlist(Id shiftId, List<Id> orderedAssignmentIds) {
        if (shiftId == null || !new Guard().isDistinctList(orderedAssignmentIds)) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'reorderWaitlist needs 1 to 200 distinct Assignments'
            );
        }
        Map<Id, PW_Assignment__c> current = new Map<Id, PW_Assignment__c>(selector.selectLines(new Set<Id>{ shiftId }));
        if (!current.keySet().equals(new Set<Id>(orderedAssignmentIds))) {
            throw PW_Exception.validation('PW_Error_Wtl_Order_Mismatch', 'The line changed since it was loaded');
        }
        List<PW_Assignment__c> line = new List<PW_Assignment__c>();
        List<PW_Assignment__c> changed = new List<PW_Assignment__c>();
        for (Id assignmentId : orderedAssignmentIds) {
            PW_Assignment__c row = current.get(assignmentId);
            line.add(row);
            if (row.PW_Waitlist_Position__c != line.size()) {
                changed.add(new PW_Assignment__c(Id = row.Id, PW_Waitlist_Position__c = line.size()));
            }
        }
        Database.update(changed, AccessLevel.USER_MODE);
        return toEntries(line);
    }

    /**
     * Where the signed-in person stands in line for a shift. Says nothing about anyone else.
     * @param identity the resolved portal identity
     * @param shiftId the shift asked about
     * @return the person's place
     */
    public PW_MyWaitlistPlaceDto getMyWaitlistPlace(PW_Identity identity, Id shiftId) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('getMyWaitlistPlace needs a self session');
        }
        List<PW_Assignment__c> mine = shiftId == null
            ? new List<PW_Assignment__c>()
            : PW_WaitlistCoreSystem.myPlace(identity.contactId, shiftId);
        if (mine.isEmpty()) {
            throw notWaitlisted();
        }
        Integer ahead = 0;
        List<PW_Assignment__c> line = PW_WaitlistCoreSystem.linesFor(new Set<Id>{ shiftId });
        while (ahead < line.size() && line[ahead].Id != mine[0].Id) {
            ahead++;
        }
        PW_MyWaitlistPlaceDto place = new PW_MyWaitlistPlaceDto();
        place.assignmentId = mine[0].Id;
        place.shiftId = shiftId;
        place.position = ahead + 1;
        place.aheadOfYou = ahead;
        return place;
    }

    private static List<PW_WaitlistEntryDto> toEntries(List<PW_Assignment__c> line) {
        List<PW_WaitlistEntryDto> entries = new List<PW_WaitlistEntryDto>();
        for (PW_Assignment__c row : line) {
            PW_WaitlistEntryDto entry = new PW_WaitlistEntryDto();
            entry.assignmentId = row.Id;
            entry.contactId = row.PW_Contact__c;
            entry.contactName = row.PW_Contact__r?.Name;
            entry.position = entries.size() + 1;
            entry.requestedAt = row.CreatedDate;
            entries.add(entry);
        }
        return entries;
    }

    private static PW_Exception notFound() {
        return new PW_Exception('Shift not found or not visible').withLabelKey('PW_Error_Not_Found');
    }

    private static PW_Exception notWaitlisted() {
        return PW_Exception.validation('PW_Error_Wtl_Not_Waitlisted', 'Not on the waitlist');
    }

    /**
     * Checks on the inputs and settings before anything changes.
     */
    private class Guard {
        private Boolean autoPromote() {
            if (autoPromoteOverride != null) {
                return autoPromoteOverride;
            }
            PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
            return settings != null && settings.PW_Waitlist_Enabled__c && settings.PW_Waitlist_Auto_Promote__c;
        }

        // The shifts of the chosen Assignments, when every one of them is still in line.
        private Set<Id> shiftsOfWaitlisted(List<PW_Assignment__c> found, Set<Id> chosen) {
            Set<Id> shiftIds = new Set<Id>();
            for (PW_Assignment__c row : found) {
                if (row.PW_Status__c != WAITLISTED) {
                    throw notWaitlisted();
                }
                shiftIds.add(row.PW_Shift__c);
            }
            if (found.size() != chosen.size()) {
                throw notWaitlisted();
            }
            return shiftIds;
        }

        private Boolean isDistinctList(List<Id> ids) {
            if (ids == null || ids.isEmpty() || ids.size() > MAX_ITEMS) {
                return false;
            }
            Set<Id> distinct = new Set<Id>(ids);
            return !distinct.contains(null) && distinct.size() == ids.size();
        }
    }
}
