/**
 * One wave of "Cover needed" emails: scores the pool with Matching.scoreForShift and emails the
 * best eligible people, up to People per Coverage Round (PW_Coverage_Wave_Size__c).
 */
public inherited sharing class PW_SwapsCoverageWaves {
    /** The template every coverage wave sends. */
    public static final String TEMPLATE = 'PW_Cover_Needed';
    private static final Integer DEFAULT_SIZE = 10;

    /**
     * Emails the best eligible people in the pool about a coverage request.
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
        Map<String, String> values = mergeValues(shift);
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

    private static List<PW_MatchCandidateDto> best(List<PW_MatchCandidateDto> scored) {
        List<Ranked> eligible = new List<Ranked>();
        for (PW_MatchCandidateDto candidate : scored) {
            if (candidate.eligible == true) {
                eligible.add(new Ranked(candidate));
            }
        }
        eligible.sort();
        Decimal configured = PW_Settings__mdt.getInstance('Default')?.PW_Coverage_Wave_Size__c;
        Integer size = configured == null || configured < 1 ? DEFAULT_SIZE : configured.intValue();
        List<PW_MatchCandidateDto> chosen = new List<PW_MatchCandidateDto>();
        for (Integer index = 0; index < Math.min(size, eligible.size()); index++) {
            chosen.add(eligible[index].candidate);
        }
        return chosen;
    }

    private static Map<String, String> mergeValues(PW_Shift__c shift) {
        PW_Location__c site = shift.PW_Location__r == null ? shift.PW_Role__r?.PW_Location__r : shift.PW_Location__r;
        String zone = PW_Settings__mdt.getInstance('Default')?.PW_Default_Time_Zone__c;
        String base = PW_PortalAddress.baseUrl();
        return new Map<String, String>{
            'shiftName' => shift.Name,
            'shiftStart' => shift.PW_Start__c
                ?.format('EEE, MMM d, h:mm a', String.isBlank(zone) ? UserInfo.getTimeZone().getID() : zone),
            'locationName' => site?.Name == null ? '' : site.Name,
            'claimLink' => base == null ? '' : base.removeEnd('/') + '/shifts/' + shift.Id
        };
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
