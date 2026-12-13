/**
 * Screening plans for PW_ScreeningPipelineService: checks and saves a plan with its ordered steps
 * (savePlan), and lists the plans (listPlans). Reads through PW_ScreeningPipelineSelector and
 * writes in user mode.
 */
public with sharing class PW_ScreeningPipelinePlans {
    private static final String LABEL_NO_STEPS = 'PW_Error_Scr_Plan_Has_No_Steps';
    private static final Integer MAX_STEPS = 20;
    private static final Integer MAX_NAME = 80;
    private static final Set<String> STEP_TYPES = new Set<String>{
        'Interview',
        'Reference',
        'Background Check',
        'Training',
        'Orientation',
        'Document Upload'
    };

    private final PW_ScreeningPipelineSelector selector;

    /**
     * Builds the helper.
     * @param selector the Pipeline selector
     */
    public PW_ScreeningPipelinePlans(PW_ScreeningPipelineSelector selector) {
        this.selector = selector;
    }

    /**
     * Saves a plan and its steps. Steps keep their Ids when saved again; steps left out of the
     * draft are removed, and the save is refused before anything changes when one cannot be.
     * @param draft the plan and its steps
     * @return the saved plan, with a planId and a stepId for each step, in step order
     */
    public PW_ScreeningPlanDraftDto save(PW_ScreeningPlanDraftDto draft) {
        check(draft);
        requireAccess(mayEditPlans());
        removeSteps(stepsLeftOut(draft));
        PW_Screening_Plan__c plan = new PW_Screening_Plan__c(
            Id = draft.planId,
            Name = draft.name.trim(),
            PW_Program__c = draft.programId,
            PW_Role__c = draft.roleId
        );
        if (draft.planId == null) {
            plan.PW_Active__c = true;
        }
        Database.upsert(plan, AccessLevel.USER_MODE);
        List<PW_Screening_Step__c> steps = new List<PW_Screening_Step__c>();
        for (PW_ScreeningStepDraftDto step : draft.steps) {
            steps.add(toStep(step, plan.Id));
        }
        Database.upsert(steps, AccessLevel.USER_MODE);
        return saved(draft, plan, steps);
    }

    /**
     * Lists every plan with its program or role, its step count, and how many people are in
     * progress. Inactive plans come last.
     * @return one view per plan; none for a user who cannot read plans
     */
    public List<PW_ScreeningPlanViewDto> views() {
        List<PW_ScreeningPlanViewDto> views = new List<PW_ScreeningPlanViewDto>();
        if (!Schema.SObjectType.PW_Screening_Plan__c.isAccessible()) {
            return views;
        }
        List<PW_Screening_Plan__c> plans = selector.allPlansWithSteps();
        Map<Id, Integer> inProgress = selector.countInProgress(new Map<Id, PW_Screening_Plan__c>(plans).keySet());
        for (PW_Screening_Plan__c plan : plans) {
            PW_ScreeningPlanViewDto view = new PW_ScreeningPlanViewDto();
            view.planId = plan.Id;
            view.name = plan.Name;
            view.programId = plan.PW_Program__c;
            view.programName = plan.PW_Program__r?.Name;
            view.roleId = plan.PW_Role__c;
            view.roleName = plan.PW_Role__r?.Name;
            view.stepCount = plan.PW_Steps__r.size();
            view.inProgress = inProgress.get(plan.Id);
            view.active = plan.PW_Active__c;
            views.add(view);
        }
        return views;
    }

    // The saved plan's steps that the draft leaves out. Every stepId in the draft must be one of
    // the plan's own steps.
    private List<PW_Screening_Step__c> stepsLeftOut(PW_ScreeningPlanDraftDto draft) {
        Map<Id, PW_Screening_Step__c> leftOut = new Map<Id, PW_Screening_Step__c>();
        if (draft.planId != null) {
            List<PW_Screening_Plan__c> found = selector.plansWithSteps(new Set<Id>{ draft.planId });
            requireValid(!found.isEmpty());
            leftOut.putAll(found[0].PW_Steps__r);
        }
        for (PW_ScreeningStepDraftDto step : draft.steps) {
            requireValid(step.stepId == null || leftOut.remove(step.stepId) != null);
        }
        return leftOut.values();
    }

    // Steps with people on them cannot be removed; the save is refused before anything changes.
    private static void removeSteps(List<PW_Screening_Step__c> steps) {
        if (steps.isEmpty()) {
            return;
        }
        requireAccess(Schema.SObjectType.PW_Screening_Step__c.isDeletable());
        for (Database.DeleteResult result : Database.delete(steps, false, AccessLevel.USER_MODE)) {
            requireValid(result.isSuccess());
        }
    }

    private static PW_Screening_Step__c toStep(PW_ScreeningStepDraftDto step, Id planId) {
        PW_Screening_Step__c saved = new PW_Screening_Step__c(
            Id = step.stepId,
            Name = step.name.trim(),
            PW_Step_Type__c = step.stepType,
            PW_Order__c = step.sortOrder,
            PW_Required__c = step.required != false,
            PW_References_Needed__c = step.referencesNeeded,
            PW_Course__c = step.courseId,
            PW_Instructions__c = step.instructions
        );
        if (step.stepId == null) {
            saved.PW_Screening_Plan__c = planId;
        }
        return saved;
    }

    private static PW_ScreeningPlanDraftDto saved(
        PW_ScreeningPlanDraftDto draft,
        PW_Screening_Plan__c plan,
        List<PW_Screening_Step__c> steps
    ) {
        draft.planId = plan.Id;
        draft.name = plan.Name;
        for (Integer i = 0; i < steps.size(); i++) {
            draft.steps[i].stepId = steps[i].Id;
            draft.steps[i].name = steps[i].Name;
            draft.steps[i].required = steps[i].PW_Required__c;
        }
        draft.steps.sort(new StepOrder());
        return draft;
    }

    // Checks a plan draft before anything is read or saved.
    private static void check(PW_ScreeningPlanDraftDto draft) {
        requireValid(draft != null);
        if (draft.steps == null || draft.steps.isEmpty()) {
            throw PW_Exception.validation(LABEL_NO_STEPS, 'The plan has no steps');
        }
        requireValid(isName(draft.name) && hasOneScope(draft) && draft.steps.size() <= MAX_STEPS);
        Set<Id> stepIds = new Set<Id>();
        for (PW_ScreeningStepDraftDto step : draft.steps) {
            requireValid(isStep(step) && (step.stepId == null || stepIds.add(step.stepId)));
        }
    }

    private static Boolean mayEditPlans() {
        return Schema.SObjectType.PW_Screening_Plan__c.isCreateable() &&
            Schema.SObjectType.PW_Screening_Plan__c.isUpdateable() &&
            Schema.SObjectType.PW_Screening_Step__c.isCreateable() &&
            Schema.SObjectType.PW_Screening_Step__c.isUpdateable();
    }

    private static Boolean isName(String name) {
        return String.isNotBlank(name) && name.trim().length() <= MAX_NAME;
    }

    // A plan is for exactly one program or one role.
    private static Boolean hasOneScope(PW_ScreeningPlanDraftDto draft) {
        Id scopeId = draft.programId != null ? draft.programId : draft.roleId;
        SObjectType wanted = draft.programId != null ? PW_Program__c.SObjectType : PW_Role__c.SObjectType;
        return (draft.programId == null || draft.roleId == null) && scopeId?.getSobjectType() == wanted;
    }

    private static Boolean isStep(PW_ScreeningStepDraftDto step) {
        return step != null &&
            isName(step.name) &&
            STEP_TYPES.contains(step.stepType) &&
            step.sortOrder != null &&
            step.sortOrder >= 0 &&
            step.sortOrder <= 999 &&
            (step.referencesNeeded == null || (step.referencesNeeded >= 1 && step.referencesNeeded <= 99)) &&
            (step.courseId == null ||
            step.courseId.getSobjectType() == PW_Course__c.SObjectType) &&
            (step.instructions == null ||
            step.instructions.length() <= 4000);
    }

    private static void requireValid(Boolean valid) {
        if (!valid) {
            throw PW_ScreeningPipelineService.invalid();
        }
    }

    private static void requireAccess(Boolean allowed) {
        if (!allowed) {
            throw PW_ScreeningPipelineService.noAccess();
        }
    }

    /** Sorts step drafts by their order. */
    private class StepOrder implements Comparator<PW_ScreeningStepDraftDto> {
        /**
         * Compares two steps by their order.
         * @param left one step
         * @param right the other step
         * @return negative, zero, or positive as left comes first, ties, or comes second
         */
        public Integer compare(PW_ScreeningStepDraftDto left, PW_ScreeningStepDraftDto right) {
            return left.sortOrder - right.sortOrder;
        }
    }
}
