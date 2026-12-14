/**
 * The shared scoring behind scoreForShift and scoreForShifts (A31, MAT-008): one read each of the
 * shifts, their roles' skills, the people, and the people's bookings, whatever the number of
 * shifts, then every pair scored in memory by PW_MatchingRankingScorer. Both operations have system
 * callers only, so the reads go through PW_MatchingRankingSystem.
 */
public inherited sharing class PW_MatchingRankingShifts {
    /**
     * Scores the people for each shift.
     * @param shiftIds the shifts
     * @param contactIds the people
     * @param order the people in the order the caller asked
     * @return each shift that exists, with one candidate per person found, in the order asked
     */
    public static Map<Id, List<PW_MatchCandidateDto>> score(Set<Id> shiftIds, Set<Id> contactIds, List<Id> order) {
        Map<Id, List<PW_MatchCandidateDto>> scored = new Map<Id, List<PW_MatchCandidateDto>>();
        if (shiftIds.isEmpty()) {
            return scored;
        }
        PW_MatchingRankingSelector selector = new PW_MatchingRankingSystem();
        List<PW_Shift__c> shifts = selector.selectShifts(shiftIds);
        Map<Id, PW_MatchingRankingScorer> scorers = scorersFor(selector, shifts);
        Set<Id> skillIds = new Set<Id>();
        Set<String> days = new Set<String>();
        for (Id shiftId : scorers.keySet()) {
            skillIds.addAll(scorers.get(shiftId).skillWeights.keySet());
            days.add(scorers.get(shiftId).day);
            scored.put(shiftId, new List<PW_MatchCandidateDto>());
        }
        if (contactIds.isEmpty() || shifts.isEmpty()) {
            return scored;
        }
        List<Contact> people = inOrder(selector.selectPeople(contactIds, skillIds, days), order);
        List<PW_Assignment__c> bookings = selector.selectBookings(contactIds, shifts);
        for (Id shiftId : scorers.keySet()) {
            PW_MatchingRankingScorer scorer = scorers.get(shiftId);
            Set<Id> busy = scorer.busyAmong(bookings);
            List<PW_MatchCandidateDto> candidates = scored.get(shiftId);
            for (Contact person : people) {
                candidates.add(scorer.score(person, busy));
            }
        }
        return scored;
    }

    // One scorer per shift, each with its role's wanted skills.
    private static Map<Id, PW_MatchingRankingScorer> scorersFor(
        PW_MatchingRankingSelector selector,
        List<PW_Shift__c> shifts
    ) {
        Map<Id, List<PW_Role_Skill__c>> skillsByRole = wantedByRole(selector, shifts);
        Map<Id, PW_MatchingRankingScorer> scorers = new Map<Id, PW_MatchingRankingScorer>();
        for (PW_Shift__c shift : shifts) {
            List<PW_Role_Skill__c> wanted = skillsByRole.get(shift.PW_Role__c);
            scorers.put(
                shift.Id,
                new PW_MatchingRankingScorer(shift, wanted == null ? new List<PW_Role_Skill__c>() : wanted)
            );
        }
        return scorers;
    }

    private static Map<Id, List<PW_Role_Skill__c>> wantedByRole(
        PW_MatchingRankingSelector selector,
        List<PW_Shift__c> shifts
    ) {
        Set<Id> roleIds = new Set<Id>();
        for (PW_Shift__c shift : shifts) {
            roleIds.add(shift.PW_Role__c);
        }
        roleIds.remove(null);
        Map<Id, List<PW_Role_Skill__c>> grouped = new Map<Id, List<PW_Role_Skill__c>>();
        List<PW_Role_Skill__c> found = roleIds.isEmpty()
            ? new List<PW_Role_Skill__c>()
            : selector.selectRoleSkills(roleIds);
        for (PW_Role_Skill__c wanted : found) {
            if (!grouped.containsKey(wanted.PW_Role__c)) {
                grouped.put(wanted.PW_Role__c, new List<PW_Role_Skill__c>());
            }
            grouped.get(wanted.PW_Role__c).add(wanted);
        }
        return grouped;
    }

    // The people in the order the caller asked, each once.
    private static List<Contact> inOrder(List<Contact> found, List<Id> order) {
        Map<Id, Contact> byId = new Map<Id, Contact>(found);
        List<Contact> ordered = new List<Contact>();
        for (Id contactId : order) {
            Contact person = byId.remove(contactId);
            if (person != null) {
                ordered.add(person);
            }
        }
        return ordered;
    }
}
