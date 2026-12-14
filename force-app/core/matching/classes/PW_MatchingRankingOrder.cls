/**
 * The one order every Ranking answer uses (MAT-008 split): eligible people first, then the highest
 * score, then by name, then by Id, so ties always come out the same way.
 */
public inherited sharing class PW_MatchingRankingOrder {
    /**
     * Sorts candidates best first: eligible people first, then highest score, then by name.
     * @param candidates the candidates, or null
     * @return a new sorted list
     */
    public static List<PW_MatchCandidateDto> bestFirst(List<PW_MatchCandidateDto> candidates) {
        List<Ranked> ranked = new List<Ranked>();
        for (PW_MatchCandidateDto candidate : candidates == null ? new List<PW_MatchCandidateDto>() : candidates) {
            ranked.add(new Ranked(candidate));
        }
        ranked.sort();
        List<PW_MatchCandidateDto> answer = new List<PW_MatchCandidateDto>();
        for (Ranked each : ranked) {
            answer.add(each.candidate);
        }
        return answer;
    }

    /** Eligible first, then highest score, then by name, then by Id, so ties always come out the same way. */
    private inherited sharing class Ranked implements Comparable {
        private final PW_MatchCandidateDto candidate;

        private Ranked(PW_MatchCandidateDto candidate) {
            this.candidate = candidate;
        }

        /**
         * Orders two ranked candidates.
         * @param other the other candidate
         * @return negative when this one comes first
         */
        public Integer compareTo(Object other) {
            PW_MatchCandidateDto that = ((Ranked) other).candidate;
            Integer order = (that.eligible == true ? 1 : 0) - (candidate.eligible == true ? 1 : 0);
            if (order == 0) {
                order = that.score - candidate.score;
            }
            if (order == 0) {
                order = candidate.name.compareTo(that.name);
            }
            return order == 0 ? String.valueOf(candidate.contactId).compareTo(String.valueOf(that.contactId)) : order;
        }
    }
}
