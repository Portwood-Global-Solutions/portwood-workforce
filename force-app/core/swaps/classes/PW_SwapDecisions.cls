/**
 * A coordinator's decision on claimed swaps, in user mode: the swaps are read through
 * PW_SwapsSwapsSelector and saved with AccessLevel.USER_MODE, so a user without access to Shift
 * Swaps and Assignments changes nothing. One result per swap, in the order given.
 */
public with sharing class PW_SwapDecisions {
    private static final Integer MAX_DECISIONS = 200;
    private static final Integer MAX_NOTE = 1000;

    /**
     * Approves or declines claimed swaps. Repeated and blank Ids are left out.
     * @param decision the swaps, the outcome, and an optional note for the email
     * @return the outcome for each swap
     */
    public static List<PW_RecordResultDto> decide(PW_SwapDecisionDto decision) {
        List<Id> swapIds = checked(decision);
        Map<Id, PW_Shift_Swap__c> found = new Map<Id, PW_Shift_Swap__c>(
            new PW_SwapsSwapsSelector().byId(new Set<Id>(swapIds))
        );
        Boolean approving = decision.outcome == PW_SwapRules.APPROVED;
        Set<String> cleared = approving ? PW_SwapEligibility.clearedClaimants(found.values()) : null;
        PW_SwapMoves moves = new PW_SwapMoves();
        PW_SwapNotices notices = new PW_SwapNotices(decision.note);
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        for (Id swapId : swapIds) {
            PW_Shift_Swap__c swap = found.get(swapId);
            String problem = problemWith(swap, cleared);
            if (problem == null && approving) {
                moves.approve(swap, UserInfo.getUserId());
            } else if (problem == null) {
                moves.decline(swap);
                notices.add(swap, swap.PW_Claimant__c, 'PW_Swap_Declined');
            }
            results.add(result(swapId, problem));
        }
        save(moves);
        moves.announce(notices);
        notices.enqueue();
        return results;
    }

    private static List<Id> checked(PW_SwapDecisionDto decision) {
        if (decision?.swapIds == null || decision.swapIds.isEmpty()) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The swaps are required');
        }
        if (decision.swapIds.size() > MAX_DECISIONS) {
            throw PW_Exception.validation(PW_SwapRules.TOO_MANY, 'More than ' + MAX_DECISIONS + ' swaps');
        }
        if (decision.outcome != PW_SwapRules.APPROVED && decision.outcome != PW_SwapRules.DECLINED) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The outcome is Approved or Declined');
        }
        PW_SwapRules.checkNote(decision.note, MAX_NOTE);
        Set<Id> unique = new Set<Id>(decision.swapIds);
        unique.remove(null);
        return new List<Id>(unique);
    }

    // Why a swap cannot be decided, or null. When approving, cleared holds the claimants
    // Eligibility cleared; when declining it is null.
    private static String problemWith(PW_Shift_Swap__c swap, Set<String> cleared) {
        if (swap == null) {
            return PW_SwapRules.NOT_FOUND;
        }
        if (swap.PW_Status__c != PW_SwapRules.CLAIMED) {
            return PW_Exception.LABEL_VALIDATION;
        }
        Boolean blocked =
            cleared != null &&
            !cleared.contains(PW_SwapEligibility.key(swap.PW_Claimant__c, PW_SwapRules.shiftOf(swap).Id));
        return blocked ? PW_SwapRules.NOT_ELIGIBLE : null;
    }

    private static void save(PW_SwapMoves moves) {
        List<SObject> changed = moves.changed();
        if (!changed.isEmpty()) {
            Database.update(changed, true, AccessLevel.USER_MODE);
        }
        if (!moves.created.isEmpty()) {
            Database.insert(moves.created, true, AccessLevel.USER_MODE);
        }
    }

    private static PW_RecordResultDto result(Id recordId, String problem) {
        PW_RecordResultDto answer = new PW_RecordResultDto();
        answer.recordId = recordId;
        answer.success = problem == null;
        answer.errorKey = problem;
        return answer;
    }
}
