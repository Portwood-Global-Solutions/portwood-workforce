/**
 * Waves of "Cover needed" emails and nightly open-shift offers. A staff or lead request sends its
 * first wave with Matching.scoreForShift; the wave and auto-fill jobs score a whole batch at once
 * through PW_SwapsCoverageBatch (A31). Each email links to the portal's Sign Up for Shifts page,
 * opened on the shift: the portal address, then /#/shifts?shift=<shiftId>&on=<YYYY-MM-DD>.
 */
public inherited sharing class PW_SwapsCoverageWaves {
    /** The template every coverage wave sends. */
    public static final String TEMPLATE = 'PW_Cover_Needed';
    /** The template the nightly auto-fill sends. */
    public static final String OFFER_TEMPLATE = 'PW_Open_Shift_Offer';
    /** The merge value of a cover email's link. */
    public static final String CLAIM_LINK = 'claimLink';
    /** The merge value of an offer email's link. */
    public static final String BOOK_LINK = 'bookLink';
    // The portal address, read once a transaction.
    private static String portalBase;
    private static Boolean portalBaseRead = false;

    /**
     * Emails the best eligible people in the pool about a new coverage request.
     * @param shift the shift, from PW_SwapsCoverageSelector.selectShift
     * @param coverageId the coverage request the emails belong to
     * @param pool the people to score, at most 200
     * @return how many emails were handed to Messaging
     */
    public static Integer send(PW_Shift__c shift, Id coverageId, List<Id> pool) {
        if (pool.isEmpty()) {
            return 0;
        }
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        Map<String, String> values = mergeValues(shift, CLAIM_LINK);
        for (PW_MatchCandidateDto candidate : best(PW_MatchingServices.ranking().scoreForShift(shift.Id, pool))) {
            PW_TemplatedSendDto email = new PW_TemplatedSendDto();
            email.contactId = candidate.contactId;
            email.templateKey = TEMPLATE;
            email.relatedRecordId = coverageId;
            email.mergeValues = values.clone();
            sends.add(email);
        }
        if (!sends.isEmpty()) {
            PW_MessagingServices.sends().sendTemplated(sends);
        }
        return sends.size();
    }

    /**
     * Sends the next wave for each due coverage request, and closes the ones whose shift filled,
     * started, or was cancelled. A request whose wave does not fit this batch stays due.
     * @param store where to read, in system mode
     * @param requests the due requests, from PW_SwapsCoverageSelector.selectDueRequests
     * @param asOf the time to judge against
     * @return how many waves went out
     */
    public static Integer sendWaves(
        PW_SwapsCoverageSystem store,
        List<PW_Coverage_Request__c> requests,
        Datetime asOf
    ) {
        if (requests.isEmpty()) {
            return 0;
        }
        Set<Id> shiftIds = new Set<Id>();
        for (PW_Coverage_Request__c request : requests) {
            shiftIds.add(request.PW_Shift__c);
        }
        List<PW_Assignment__c> bookings = store.selectShiftBookings(shiftIds);
        PW_SwapsCoverageBatch batch = new PW_SwapsCoverageBatch(store, TEMPLATE, CLAIM_LINK);
        List<PW_Coverage_Request__c> changes = new List<PW_Coverage_Request__c>();
        for (PW_Coverage_Request__c request : requests) {
            PW_Coverage_Request__c closed = PW_SwapsCoverageClosing.close(request, bookings, asOf);
            if (closed == null) {
                batch.add(request.PW_Shift__r, request.Id, PW_SwapsCoverageSettings.waveSize());
            } else {
                changes.add(closed);
            }
        }
        Map<Id, Integer> sent = batch.send(bookings);
        for (PW_Coverage_Request__c request : requests) {
            if (sent.containsKey(request.Id)) {
                changes.add(
                    new PW_Coverage_Request__c(
                        Id = request.Id,
                        PW_Waves_Sent__c = (request.PW_Waves_Sent__c ?? 0) + 1,
                        PW_Last_Wave_At__c = asOf
                    )
                );
            }
        }
        if (!changes.isEmpty()) {
            store.updateRequests(changes);
        }
        return sent.size();
    }

    /**
     * Offers open shifts to the best-fit eligible people who are not on them and were not offered
     * them before (PW_Open_Shift_Offer).
     * @param store where to read, in system mode
     * @param shifts the open shifts, from PW_SwapsCoverageSelector.selectOpenShifts
     * @return how many shifts were offered to anyone
     */
    public static Integer offer(PW_SwapsCoverageSystem store, List<PW_Shift__c> shifts) {
        if (shifts.isEmpty()) {
            return 0;
        }
        PW_SwapsCoverageBatch batch = new PW_SwapsCoverageBatch(store, OFFER_TEMPLATE, BOOK_LINK);
        for (PW_Shift__c shift : shifts) {
            batch.add(shift, shift.Id, PW_SwapsCoverageSettings.waveSize());
        }
        return batch.send(store.selectShiftBookings(new Map<Id, PW_Shift__c>(shifts).keySet())).size();
    }

    /**
     * The merge values of a cover or offer email.
     * @param shift the shift, with its name, start, and location names
     * @param linkKey claimLink or bookLink
     * @return the values
     */
    public static Map<String, String> mergeValues(PW_Shift__c shift, String linkKey) {
        PW_Location__c site = shift.PW_Location__r == null ? shift.PW_Role__r?.PW_Location__r : shift.PW_Location__r;
        String zone = PW_SwapsCoverageSettings.timeZone();
        return new Map<String, String>{
            'shiftName' => shift.Name,
            'shiftStart' => shift.PW_Start__c?.format('EEE, MMM d, h:mm a', zone),
            'locationName' => site?.Name == null ? '' : site.Name,
            linkKey => shiftLink(portalAddress(), shift, zone)
        };
    }

    /**
     * The portal link that opens one shift on the Sign Up for Shifts page (ASG-015).
     * @param base the portal address, or null when there is none
     * @param shift the shift
     * @param zone the time zone of the date, such as America/Chicago
     * @return base/#/shifts?shift=<shiftId>&on=<YYYY-MM-DD>, or blank without an address
     */
    @TestVisible
    private static String shiftLink(String base, PW_Shift__c shift, String zone) {
        if (String.isBlank(base) || shift.PW_Start__c == null) {
            return '';
        }
        return base.removeEnd('/') +
            '/#/shifts?shift=' +
            shift.Id +
            '&on=' +
            shift.PW_Start__c.format('yyyy-MM-dd', zone);
    }

    private static String portalAddress() {
        if (!portalBaseRead) {
            portalBase = PW_PortalAddress.baseUrl();
            portalBaseRead = true;
        }
        return portalBase;
    }

    private static List<PW_MatchCandidateDto> best(List<PW_MatchCandidateDto> scored) {
        List<Ranked> eligible = new List<Ranked>();
        for (PW_MatchCandidateDto candidate : scored) {
            if (candidate.eligible == true) {
                eligible.add(new Ranked(candidate));
            }
        }
        eligible.sort();
        List<PW_MatchCandidateDto> chosen = new List<PW_MatchCandidateDto>();
        for (Integer index = 0; index < Math.min(PW_SwapsCoverageSettings.waveSize(), eligible.size()); index++) {
            chosen.add(eligible[index].candidate);
        }
        return chosen;
    }

    /** Highest score first, then by name and Id, so a wave always picks the same people. */
    private inherited sharing class Ranked implements Comparable {
        private final PW_MatchCandidateDto candidate;
        private final Integer score;
        private final String sortName;

        private Ranked(PW_MatchCandidateDto candidate) {
            this.candidate = candidate;
            this.score = candidate.score == null ? 0 : candidate.score;
            this.sortName = (candidate.name == null ? '' : candidate.name) + ' ' + candidate.contactId;
        }

        /**
         * Orders two candidates.
         * @param other the other candidate
         * @return negative when this one comes first
         */
        public Integer compareTo(Object other) {
            Ranked that = (Ranked) other;
            Integer order = that.score - score;
            return order == 0 ? sortName.compareTo(that.sortName) : order;
        }
    }
}
