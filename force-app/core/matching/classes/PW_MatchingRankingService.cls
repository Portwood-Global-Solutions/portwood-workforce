/**
 * The Ranking part of Matching: deterministic scores for people on a shift (no AI). Every query
 * runs in user mode, so the running user's object, field, and sharing access apply. The scoring
 * rules are in PW_MatchingRankingScorer.
 *
 * scoreForShift and scoreForShifts have system callers only (coverage waves, the nightly auto-fill,
 * and a lead's cover request that runs as the portal guest user), so they read through
 * PW_MatchingRankingSystem. Both run the same scoring code (A31), with four reads whatever the
 * number of shifts. Recency comes from the person's Last Shift Date, which the hours rollup keeps,
 * so past service needs no read of its own.
 *
 * Eligible here means the person is an Active volunteer whose time is free. The full requirement
 * check (Eligibility.checkEligibility) runs when a spot is taken, because it does not fit this
 * operation's query budget.
 */
public with sharing class PW_MatchingRankingService implements PW_IMatchingRankingService {
    private static final Integer MAX_ITEMS = 200;
    private static final Integer MAX_SHIFTS = 50;
    private static final Integer MAX_PEOPLE = 400;
    private static final String TOO_MANY_KEY = 'PW_Error_Too_Many';
    private static final String NOT_FOUND_KEY = 'PW_Error_Not_Found';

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
        List<PW_MatchCandidateDto> eligible = new List<PW_MatchCandidateDto>();
        for (Contact person : pool) {
            PW_MatchCandidateDto candidate = scorer.score(person, busy);
            if (candidate.eligible) {
                eligible.add(candidate);
            }
        }
        List<PW_MatchCandidateDto> ranked = PW_MatchingRankingOrder.bestFirst(eligible);
        List<PW_MatchCandidateDto> answer = new List<PW_MatchCandidateDto>();
        for (Integer index = 0; index < Math.min(limitCount, ranked.size()); index++) {
            answer.add(ranked[index]);
        }
        return answer;
    }

    /**
     * Scores the given people for a shift, for coverage waves and auto-fill. Busy or inactive
     * people are scored too, with eligible false and the reason. Runs the same code as
     * scoreForShifts, so the two always agree.
     * @param shiftId the shift
     * @param contactIds the people, at most 200
     * @return one candidate for each person the user can see, in the order asked
     */
    public List<PW_MatchCandidateDto> scoreForShift(Id shiftId, List<Id> contactIds) {
        Set<Id> ids = idSet(contactIds);
        if (ids.size() > MAX_ITEMS) {
            throw PW_Exception.validation(TOO_MANY_KEY, 'At most ' + MAX_ITEMS + ' people a call');
        }
        Map<Id, List<PW_MatchCandidateDto>> scored = shiftId == null
            ? new Map<Id, List<PW_MatchCandidateDto>>()
            : PW_MatchingRankingShifts.score(new Set<Id>{ shiftId }, ids, contactIds);
        if (!scored.containsKey(shiftId)) {
            throw PW_Exception.validation(NOT_FOUND_KEY, 'No shift ' + shiftId);
        }
        return scored.get(shiftId);
    }

    /**
     * Scores the same people for many shifts with a fixed number of queries, whatever the number
     * of shifts (A31, for coverage waves and auto-fill). Same scores as scoreForShift.
     * @param shiftIds the shifts, at most 50
     * @param contactIds the people, at most 400
     * @return one entry per shift, in the order given, eligible people first and then best score
     *     first; an unknown or deleted shift gets an empty list
     */
    public List<PW_ShiftScoresDto> scoreForShifts(List<Id> shiftIds, List<Id> contactIds) {
        Set<Id> shifts = idSet(shiftIds);
        Set<Id> people = idSet(contactIds);
        if (shifts.size() > MAX_SHIFTS || people.size() > MAX_PEOPLE) {
            throw PW_Exception.validation(
                TOO_MANY_KEY,
                'At most ' + MAX_SHIFTS + ' shifts and ' + MAX_PEOPLE + ' people a call'
            );
        }
        Map<Id, List<PW_MatchCandidateDto>> scored = PW_MatchingRankingShifts.score(shifts, people, contactIds);
        List<PW_ShiftScoresDto> answer = new List<PW_ShiftScoresDto>();
        for (Id shiftId : shiftIds == null ? new List<Id>() : shiftIds) {
            PW_ShiftScoresDto entry = new PW_ShiftScoresDto();
            entry.shiftId = shiftId;
            entry.candidates = PW_MatchingRankingOrder.bestFirst(scored.get(shiftId));
            answer.add(entry);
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

    private static Set<Id> idSet(List<Id> ids) {
        Set<Id> unique = ids == null ? new Set<Id>() : new Set<Id>(ids);
        unique.remove(null);
        return unique;
    }

    private static PW_Shift__c findShift(PW_MatchingRankingSelector selector, Id shiftId) {
        PW_Shift__c shift = shiftId == null ? null : selector.selectShift(shiftId);
        if (shift == null) {
            throw PW_Exception.validation(NOT_FOUND_KEY, 'No shift ' + shiftId);
        }
        return shift;
    }
}
