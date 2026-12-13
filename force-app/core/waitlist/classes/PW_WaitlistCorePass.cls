/**
 * One promotion pass of `PW_WaitlistCoreService` over some shifts: their lines in order, their open
 * spots, and who was promoted or skipped. It changes no records itself; the service saves
 * `changedRows()` in the mode its caller needs.
 */
public inherited sharing class PW_WaitlistCorePass {
    private static final Integer NO_LIMIT = 40000;
    private static final Set<String> CLOSED_SHIFTS = new Set<String>{ 'Cancelled', 'Completed' };

    /** Part of the pass's outcome, read by the service. */
    public final Map<Id, PW_Shift__c> shifts = new Map<Id, PW_Shift__c>();
    private final Map<Id, List<PW_Assignment__c>> lines = new Map<Id, List<PW_Assignment__c>>();
    private final Map<Id, Integer> spots = new Map<Id, Integer>();
    private final Map<Id, List<Id>> promotedByShift = new Map<Id, List<Id>>();
    private final Map<Id, List<Id>> skippedByShift = new Map<Id, List<Id>>();
    /** Part of the pass's outcome, read by the service. */
    public final List<PW_Assignment__c> promoted = new List<PW_Assignment__c>();
    /** Part of the pass's outcome, read by the service. */
    public final List<PW_Assignment__c> skipped = new List<PW_Assignment__c>();
    /** Part of the pass's outcome, read by the service. */
    public final Map<Id, String> reasons = new Map<Id, String>();

    /**
     * Starts the pass on the shifts that are not cancelled or completed.
     * @param candidates the shifts, with their open spots
     * @return this pass
     */
    public PW_WaitlistCorePass open(List<PW_Shift__c> candidates) {
        for (PW_Shift__c shift : candidates) {
            if (!CLOSED_SHIFTS.contains(shift.PW_Status__c)) {
                shifts.put(shift.Id, shift);
                lines.put(shift.Id, new List<PW_Assignment__c>());
                spots.put(shift.Id, shift.PW_Open_Ended__c ? NO_LIMIT : shift.PW_Open_Spots__c?.intValue());
                promotedByShift.put(shift.Id, new List<Id>());
                skippedByShift.put(shift.Id, new List<Id>());
            }
        }
        return this;
    }

    /**
     * Adds the people in line, already in line order.
     * @param rows the waitlisted Assignments of the pass's shifts
     */
    public void addLines(List<PW_Assignment__c> rows) {
        for (PW_Assignment__c row : rows) {
            lines.get(row.PW_Shift__c)?.add(row);
        }
    }

    private Integer spotsOn(Id shiftId) {
        Integer open = spots.get(shiftId);
        return open == null ? 0 : open;
    }

    /**
     * Everyone in line on a shift that has a spot to fill.
     * @return the Assignments, in line order
     */
    public List<PW_Assignment__c> waiting() {
        List<PW_Assignment__c> rows = new List<PW_Assignment__c>();
        for (Id shiftId : lines.keySet()) {
            if (spotsOn(shiftId) > 0) {
                rows.addAll(lines.get(shiftId));
            }
        }
        return rows;
    }

    /**
     * The people in line on a shift that has a spot to fill.
     * @return their Contacts
     */
    public Set<Id> waitingContacts() {
        Set<Id> contactIds = new Set<Id>();
        for (PW_Assignment__c row : waiting()) {
            contactIds.add(row.PW_Contact__c);
        }
        contactIds.remove(null);
        return contactIds;
    }

    /**
     * Walks each line in order, giving spots to the first people who may take them.
     * @param checks who may take which shift
     */
    public void fillInOrder(PW_WaitlistCoreChecks checks) {
        for (PW_Assignment__c row : waiting()) {
            if (spotsOn(row.PW_Shift__c) > 0 && row.PW_Contact__c != null) {
                tryToPromote(row, checks);
            }
        }
    }

    private void tryToPromote(PW_Assignment__c row, PW_WaitlistCoreChecks checks) {
        PW_Shift__c shift = shifts.get(row.PW_Shift__c);
        String reason = checks.reasonToSkip(row, shift);
        if (reason == null) {
            promote(row);
            checks.addBooking(row.PW_Contact__c, shift);
            return;
        }
        skipped.add(row);
        skippedByShift.get(row.PW_Shift__c).add(row.Id);
        reasons.put(row.Id, reason);
    }

    /**
     * Gives spots to chosen people, past the line order.
     * @param chosen the Assignments staff picked
     */
    public void fillChosen(Set<Id> chosen) {
        for (List<PW_Assignment__c> line : lines.values()) {
            for (PW_Assignment__c row : line) {
                promoteChosen(row, chosen);
            }
        }
    }

    private void promoteChosen(PW_Assignment__c row, Set<Id> chosen) {
        if (!chosen.contains(row.Id)) {
            return;
        }
        if (spotsOn(row.PW_Shift__c) <= 0) {
            throw PW_Exception.validation('PW_Error_Asg_Shift_Full', 'No open spot on the shift');
        }
        promote(row);
    }

    private void promote(PW_Assignment__c row) {
        promoted.add(row);
        promotedByShift.get(row.PW_Shift__c).add(row.Id);
        spots.put(row.PW_Shift__c, spotsOn(row.PW_Shift__c) - 1);
    }

    /**
     * The rows to save: promoted rows become Confirmed with no position, and everyone left in line
     * is numbered 1, 2, 3.
     * @return the changed Assignments
     */
    public List<PW_Assignment__c> changedRows() {
        Set<Id> promotedIds = new Map<Id, PW_Assignment__c>(promoted).keySet();
        List<PW_Assignment__c> changed = new List<PW_Assignment__c>();
        for (List<PW_Assignment__c> line : lines.values()) {
            Integer position = 0;
            for (PW_Assignment__c row : line) {
                if (promotedIds.contains(row.Id)) {
                    changed.add(
                        new PW_Assignment__c(
                            Id = row.Id,
                            PW_Status__c = PW_WaitlistCoreService.CONFIRMED,
                            PW_Waitlist_Position__c = null
                        )
                    );
                } else if (row.PW_Waitlist_Position__c != ++position) {
                    changed.add(new PW_Assignment__c(Id = row.Id, PW_Waitlist_Position__c = position));
                }
            }
        }
        return changed;
    }

    /**
     * What the pass did on each shift.
     * @return one result per shift
     */
    public List<PW_PromotionResultDto> results() {
        List<PW_PromotionResultDto> answers = new List<PW_PromotionResultDto>();
        for (PW_Shift__c shift : shifts.values()) {
            PW_PromotionResultDto result = new PW_PromotionResultDto();
            result.shiftId = shift.Id;
            result.promotedAssignmentIds = promotedByShift.get(shift.Id);
            result.skippedAssignmentIds = skippedByShift.get(shift.Id);
            result.openSpotsLeft = shift.PW_Open_Ended__c ? null : spotsOn(shift.Id);
            answers.add(result);
        }
        return answers;
    }
}
