/**
 * Clearance for PW_ScreeningPipelineService (getClearance): whether each person has finished every
 * required step for each role. A role is covered by the active plans for the role and for its
 * program; a role no plan covers needs nothing. Reads through PW_ScreeningPipelineSelector in user
 * mode; PW_ScreeningPipelineProgress works out what each person still has to finish.
 */
public with sharing class PW_ScreeningPipelineClearance {
    private final PW_ScreeningPipelineSelector selector;
    private PW_ScreeningPipelineProgress done;

    /**
     * Builds the helper.
     * @param selector the Pipeline selector
     */
    public PW_ScreeningPipelineClearance(PW_ScreeningPipelineSelector selector) {
        this.selector = selector;
    }

    /**
     * Whether each person has finished every required step for each role.
     * @param contactIds the people, at most 200
     * @param roleIds the roles, at most 50
     * @return one view per person and role, person by person
     */
    public List<PW_ClearanceViewDto> views(List<Id> contactIds, List<Id> roleIds) {
        List<Id> people = contactIds == null ? new List<Id>() : contactIds;
        List<Id> roles = roleIds == null ? new List<Id>() : roleIds;
        PW_ScreeningPipelineService.requireAtMost(people.size(), PW_ScreeningPipelineService.MAX_ITEMS);
        PW_ScreeningPipelineService.requireAtMost(roles.size(), PW_ScreeningPipelineService.MAX_ROLES);
        List<PW_ClearanceViewDto> views = new List<PW_ClearanceViewDto>();
        if (people.isEmpty() || roles.isEmpty()) {
            return views;
        }
        Map<Id, Set<Id>> plansOf = plansCovering(new Set<Id>(roles));
        Set<Id> planIds = new Set<Id>();
        for (Set<Id> ids : plansOf.values()) {
            planIds.addAll(ids);
        }
        done = new PW_ScreeningPipelineProgress(selector, planIds, new Set<Id>(people));
        for (Id contactId : people) {
            for (Id roleId : roles) {
                views.add(viewOf(contactId, roleId, plansOf.get(roleId)));
            }
        }
        return views;
    }

    // The active plans covering each role: the role's own, and its program's.
    private Map<Id, Set<Id>> plansCovering(Set<Id> roleIds) {
        Map<Id, Id> programOf = new Map<Id, Id>();
        for (PW_Role__c role : selector.rolesWithProgram(roleIds)) {
            programOf.put(role.Id, role.PW_Program__c);
        }
        Map<Id, Set<Id>> plansOf = new Map<Id, Set<Id>>();
        for (Id roleId : roleIds) {
            plansOf.put(roleId, new Set<Id>());
        }
        for (PW_Screening_Plan__c plan : selector.activePlansFor(roleIds, new Set<Id>(programOf.values()))) {
            for (Id roleId : roleIds) {
                plansOf.get(roleId).add(covers(plan, roleId, programOf.get(roleId)) ? plan.Id : null);
            }
        }
        for (Set<Id> ids : plansOf.values()) {
            ids.remove(null);
        }
        return plansOf;
    }

    private static Boolean covers(PW_Screening_Plan__c plan, Id roleId, Id programId) {
        return plan.PW_Role__c == roleId || (plan.PW_Program__c != null && plan.PW_Program__c == programId);
    }

    private PW_ClearanceViewDto viewOf(Id contactId, Id roleId, Set<Id> planIds) {
        PW_ClearanceViewDto view = new PW_ClearanceViewDto();
        view.contactId = contactId;
        view.roleId = roleId;
        view.missingSteps = new List<String>();
        for (Id planId : planIds) {
            view.missingSteps.addAll(done.missingSteps(contactId, planId));
        }
        view.cleared = view.missingSteps.isEmpty();
        return view;
    }
}
