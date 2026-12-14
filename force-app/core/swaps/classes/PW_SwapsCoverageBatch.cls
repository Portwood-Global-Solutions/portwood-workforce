/**
 * One batch of coverage waves or open-shift offers, scored and sent in bulk (A31, SWP-006): one
 * read of up to 400 Active volunteers, one of who was already emailed about each record, one
 * Matching.scoreForShifts call for every shift in the batch, and one Messaging.sendTemplated call
 * for every email. The caller has already read the shifts' bookings.
 */
public inherited sharing class PW_SwapsCoverageBatch {
    /** The most people one batch scores: Matching.scoreForShifts takes 400 at a time. */
    public static final Integer MAX_PEOPLE = 400;
    /** The most shifts one batch scores: Matching.scoreForShifts takes 50 at a time. */
    public static final Integer MAX_TARGETS = 50;
    /** The most emails one batch sends: Messaging.sendTemplated takes 200 at a time. */
    public static final Integer MAX_EMAILS = 200;

    private final PW_SwapsCoverageSelector store;
    private final String templateKey;
    private final String linkKey;
    private final List<Target> targets = new List<Target>();

    /**
     * Starts a batch.
     * @param store where to read, in system mode
     * @param templateKey PW_Cover_Needed or PW_Open_Shift_Offer
     * @param linkKey the merge value that carries the portal link: claimLink or bookLink
     */
    public PW_SwapsCoverageBatch(PW_SwapsCoverageSelector store, String templateKey, String linkKey) {
        this.store = store;
        this.templateKey = templateKey;
        this.linkKey = linkKey;
    }

    /**
     * Adds a shift to email people about.
     * @param shift the shift, with its name, start, lead, and location names
     * @param relatedId what the emails belong to: the coverage request, or the shift for an offer
     * @param size the most people to email for it
     */
    public void add(PW_Shift__c shift, Id relatedId, Integer size) {
        if (targets.size() < MAX_TARGETS) {
            targets.add(new Target(shift, relatedId, size));
        }
    }

    /**
     * Scores everyone for every shift at once and sends the emails in one call. A shift whose wave
     * would take the batch past 200 emails waits for the next run.
     * @param bookings everyone on the shifts who has not cancelled
     * @return how many emails went out for each related record that got any
     */
    public Map<Id, Integer> send(List<PW_Assignment__c> bookings) {
        Map<Id, Integer> sentFor = new Map<Id, Integer>();
        if (targets.isEmpty()) {
            return sentFor;
        }
        Map<Id, Set<Id>> onShift = peopleBy(bookings, PW_Assignment__c.PW_Shift__c);
        Map<Id, Set<Id>> asked = askedBefore();
        Map<Id, List<PW_MatchCandidateDto>> scored = score(store.selectActivePool(MAX_PEOPLE));
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (Target target : targets) {
            Set<Id> skip = new Set<Id>{ target.shift.PW_Lead_Contact__c };
            skip.addAll(onShift.get(target.shift.Id) ?? new Set<Id>());
            skip.addAll(asked.get(target.relatedId) ?? new Set<Id>());
            List<Id> chosen = choose(scored.get(target.shift.Id), skip, target.size);
            if (chosen.isEmpty() || sends.size() + chosen.size() > MAX_EMAILS) {
                continue;
            }
            Map<String, String> values = PW_SwapsCoverageWaves.mergeValues(target.shift, linkKey);
            for (Id contactId : chosen) {
                sends.add(email(contactId, target.relatedId, values));
            }
            sentFor.put(target.relatedId, chosen.size());
        }
        if (!sends.isEmpty()) {
            PW_MessagingServices.sends().sendTemplated(sends);
        }
        return sentFor;
    }

    private Map<Id, Set<Id>> askedBefore() {
        Set<String> relatedIds = new Set<String>();
        for (Target target : targets) {
            relatedIds.add(String.valueOf(target.relatedId));
        }
        Map<Id, Set<Id>> asked = new Map<Id, Set<Id>>();
        for (PW_Message__c message : store.selectAsked(relatedIds, templateKey)) {
            Id relatedId = Id.valueOf(message.PW_Related_Record_Id__c);
            if (!asked.containsKey(relatedId)) {
                asked.put(relatedId, new Set<Id>());
            }
            asked.get(relatedId).add(message.PW_Contact__c);
        }
        return asked;
    }

    private Map<Id, List<PW_MatchCandidateDto>> score(List<Id> pool) {
        Set<Id> shiftIds = new Set<Id>();
        for (Target target : targets) {
            shiftIds.add(target.shift.Id);
        }
        Map<Id, List<PW_MatchCandidateDto>> scored = new Map<Id, List<PW_MatchCandidateDto>>();
        if (pool.isEmpty()) {
            return scored;
        }
        for (PW_ShiftScoresDto each : PW_MatchingServices.ranking().scoreForShifts(new List<Id>(shiftIds), pool)) {
            scored.put(each.shiftId, each.candidates);
        }
        return scored;
    }

    private PW_TemplatedSendDto email(Id contactId, Id relatedId, Map<String, String> values) {
        PW_TemplatedSendDto email = new PW_TemplatedSendDto();
        email.contactId = contactId;
        email.templateKey = templateKey;
        email.relatedRecordId = relatedId;
        email.mergeValues = values.clone();
        return email;
    }

    /**
     * The people on each record of a field, such as everyone booked on each shift.
     * @param rows the rows
     * @param field the field to group by
     * @return each value's Contacts
     */
    public static Map<Id, Set<Id>> peopleBy(List<PW_Assignment__c> rows, SObjectField field) {
        Map<Id, Set<Id>> grouped = new Map<Id, Set<Id>>();
        for (PW_Assignment__c row : rows) {
            Id key = (Id) row.get(field);
            if (!grouped.containsKey(key)) {
                grouped.put(key, new Set<Id>());
            }
            grouped.get(key).add(row.PW_Contact__c);
        }
        return grouped;
    }

    // The best eligible people, best first (Matching answers them in that order), minus those to skip.
    private static List<Id> choose(List<PW_MatchCandidateDto> candidates, Set<Id> skip, Integer size) {
        List<Id> chosen = new List<Id>();
        if (candidates == null) {
            return chosen;
        }
        for (PW_MatchCandidateDto candidate : candidates) {
            if (chosen.size() < size && candidate.eligible == true && !skip.contains(candidate.contactId)) {
                chosen.add(candidate.contactId);
            }
        }
        return chosen;
    }

    /** One shift to email people about, and the record the emails belong to. */
    private inherited sharing class Target {
        private final PW_Shift__c shift;
        private final Id relatedId;
        private final Integer size;

        private Target(PW_Shift__c shift, Id relatedId, Integer size) {
            this.shift = shift;
            this.relatedId = relatedId;
            this.size = size;
        }
    }
}
