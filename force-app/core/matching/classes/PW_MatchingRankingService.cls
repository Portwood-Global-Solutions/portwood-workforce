/**
 * The Ranking part of Matching: deterministic scores for people on a shift (no AI). Every query
 * runs in user mode, so the running user's object, field, and sharing access apply. The scoring
 * rules are in PW_MatchingRankingScorer.
 *
 * scoreForShift has system callers only (coverage waves, the nightly auto-fill, and a lead's cover
 * request that runs as the portal guest user), so it reads through PW_MatchingRankingSystem.
 *
 * Eligible here means the person is an Active volunteer whose time is free. The full requirement
 * check (Eligibility.checkEligibility) runs when a spot is taken, because it does not fit this
 * operation's query budget.
 */
public with sharing class PW_MatchingRankingService implements PW_IMatchingRankingService {
    private static final Integer MAX_ITEMS = 200;

    /**
     * Ranks eligible, free volunteers for a shift, best first (the Fill a shift panel).
     * @param shiftId the shift
     * @param limitCount how many to answer, 1 to 200
     * @return the best candidates, highest score first, then by name
     */
    public List<PW_MatchCandidateDto> rankCandidates(Id shiftId, Integer limitCount) {
        if (limitCount == null || limitCount < 1 || limitCount > MAX_ITEMS) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'limitCount must be 1 to ' + MAX_ITEMS);
        }
        PW_MatchingRankingSelector selector = new PW_MatchingRankingSelector();
        PW_Shift__c shift = findShift(selector, shiftId);
        PW_MatchingRankingScorer scorer = new PW_MatchingRankingScorer(
            shift,
            selector.selectRoleSkills(shift.PW_Role__c)
        );
        List<Contact> pool = selector.selectActiveVolunteers(scorer.skillWeights.keySet(), scorer.day);
        Set<Id> busy = selector.selectBusy(new Map<Id, Contact>(pool).keySet(), shift);
        List<Ranked> ranked = new List<Ranked>();
        for (Contact person : pool) {
            PW_MatchCandidateDto candidate = scorer.score(person, busy);
            if (candidate.eligible) {
                ranked.add(new Ranked(candidate));
            }
        }
        ranked.sort();
        List<PW_MatchCandidateDto> answer = new List<PW_MatchCandidateDto>();
        for (Integer index = 0; index < Math.min(limitCount, ranked.size()); index++) {
            answer.add(ranked[index].candidate);
        }
        return answer;
    }

    /**
     * Scores the given people for a shift, for coverage waves and auto-fill. Busy or inactive
     * people are scored too, with eligible false and the reason.
     * @param shiftId the shift
     * @param contactIds the people, at most 200
     * @return one candidate for each person the user can see, in the order asked
     */
    public List<PW_MatchCandidateDto> scoreForShift(Id shiftId, List<Id> contactIds) {
        Set<Id> ids = contactIds == null ? new Set<Id>() : new Set<Id>(contactIds);
        ids.remove(null);
        if (ids.size() > MAX_ITEMS) {
            throw PW_Exception.validation('PW_Error_Too_Many', 'At most ' + MAX_ITEMS + ' people a call');
        }
        PW_MatchingRankingSelector selector = new PW_MatchingRankingSystem();
        PW_Shift__c shift = findShift(selector, shiftId);
        if (ids.isEmpty()) {
            return new List<PW_MatchCandidateDto>();
        }
        PW_MatchingRankingScorer scorer = new PW_MatchingRankingScorer(
            shift,
            selector.selectRoleSkills(shift.PW_Role__c)
        );
        Map<Id, Contact> people = new Map<Id, Contact>(
            selector.selectPeople(ids, scorer.skillWeights.keySet(), scorer.day)
        );
        Set<Id> busy = selector.selectBusy(ids, shift);
        List<PW_MatchCandidateDto> answer = new List<PW_MatchCandidateDto>();
        for (Id contactId : contactIds) {
            Contact person = people.remove(contactId);
            if (person != null) {
                answer.add(scorer.score(person, busy));
            }
        }
        return answer;
    }

    /**
     * Not built yet (MAT-001 covers scoring first): email a one-click invite.
     * @param invite the invite
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public PW_InviteResultDto inviteCandidates(PW_FillShiftInviteDto invite) {
        throw PW_ContractSupport.notImplemented('Matching.inviteCandidates');
    }

    /**
     * Not built yet (MAT-001 covers scoring first): take the spot from an invite link.
     * @param inviteKey the invite key
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public PW_AssignmentResultDto acceptInvite(String inviteKey) {
        throw PW_ContractSupport.notImplemented('Matching.acceptInvite');
    }

    /**
     * Not built yet (MAT-001 covers scoring first): suggest shifts to a signed-in volunteer.
     * @param identity the signed-in volunteer
     * @param limitCount how many
     * @param chapters All or Followed
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public List<PW_RecommendedShiftDto> recommendShifts(PW_Identity identity, Integer limitCount, String chapters) {
        throw PW_ContractSupport.notImplemented('Matching.recommendShifts');
    }

    private static PW_Shift__c findShift(PW_MatchingRankingSelector selector, Id shiftId) {
        PW_Shift__c shift = shiftId == null ? null : selector.selectShift(shiftId);
        if (shift == null) {
            throw PW_Exception.validation('PW_Error_Not_Found', 'No shift ' + shiftId);
        }
        return shift;
    }

    /** Highest score first, then by name, then by Id, so ties always come out the same way. */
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
            Integer order = that.score - candidate.score;
            if (order == 0) {
                order = candidate.name.compareTo(that.name);
            }
            return order == 0 ? String.valueOf(candidate.contactId).compareTo(String.valueOf(that.contactId)) : order;
        }
    }
}
