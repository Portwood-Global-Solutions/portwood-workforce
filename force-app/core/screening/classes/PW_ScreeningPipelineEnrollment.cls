/**
 * Puts people on a screening plan for PW_ScreeningPipelineService (enrollVolunteers): one Not
 * Started Screening Progress per step, linked to the person's latest approved application to the
 * plan's program. It never starts a background check. Reads through PW_ScreeningPipelineSelector
 * and writes in user mode.
 */
public with sharing class PW_ScreeningPipelineEnrollment {
    private static final String LABEL_ENROLLED = 'PW_Error_Scr_Already_Enrolled';
    private static final String NOT_STARTED = 'Not Started';

    private final PW_ScreeningPipelineSelector selector;

    /**
     * Builds the helper.
     * @param selector the Pipeline selector
     */
    public PW_ScreeningPipelineEnrollment(PW_ScreeningPipelineSelector selector) {
        this.selector = selector;
    }

    /**
     * Puts people on a plan. Each person gets their own answer and one person never fails the
     * call: someone already on the plan answers Already Enrolled while the rest go on it. Ids that
     * are not people, and everyone when the plan is gone, answer Not Found; everyone answers
     * Validation when the plan is inactive or has no steps.
     * @param planId the plan
     * @param contactIds the people, at most 200
     * @return one result per person, in the order given
     */
    public List<PW_RecordResultDto> enroll(Id planId, List<Id> contactIds) {
        List<Id> people = contactIds == null ? new List<Id>() : contactIds;
        PW_ScreeningPipelineService.requireAtMost(people.size(), PW_ScreeningPipelineService.MAX_ITEMS);
        if (!Schema.SObjectType.PW_Volunteer_Screening__c.isCreateable()) {
            throw PW_ScreeningPipelineService.noAccess();
        }
        Map<Id, String> failureOf = new Map<Id, String>();
        Set<Id> wanted = new Set<Id>();
        for (Id contactId : people) {
            failureOf.put(contactId, PW_ScreeningPipelineService.LABEL_NOT_FOUND);
            wanted.add(contactId?.getSobjectType() == Contact.SObjectType ? contactId : null);
        }
        wanted.remove(null);
        PW_Screening_Plan__c plan = wanted.isEmpty() ? null : planFor(planId, wanted, failureOf);
        if (plan != null) {
            save(plan, wanted, failureOf);
        }
        return results(people, failureOf);
    }

    // The plan, when it is active and has steps; otherwise null, with everyone's failure set.
    private PW_Screening_Plan__c planFor(Id planId, Set<Id> wanted, Map<Id, String> failureOf) {
        List<PW_Screening_Plan__c> found = selector.plansWithSteps(new Set<Id>{ planId });
        String problem = found.isEmpty() ? PW_ScreeningPipelineService.LABEL_NOT_FOUND : null;
        if (problem == null && (!found[0].PW_Active__c || found[0].PW_Steps__r.isEmpty())) {
            problem = PW_Exception.LABEL_VALIDATION;
        }
        for (Id contactId : wanted) {
            failureOf.put(contactId, problem);
        }
        return problem == null ? found[0] : null;
    }

    private void save(PW_Screening_Plan__c plan, Set<Id> wanted, Map<Id, String> failureOf) {
        Map<Id, PW_Screening_Step__c> steps = new Map<Id, PW_Screening_Step__c>(plan.PW_Steps__r);
        for (PW_Volunteer_Screening__c already : selector.progressOf(wanted, steps.keySet())) {
            failureOf.put(already.PW_Contact__c, LABEL_ENROLLED);
            wanted.remove(already.PW_Contact__c);
        }
        if (wanted.isEmpty()) {
            return;
        }
        Map<Id, Id> applicationOf = latestApplications(plan, wanted);
        List<PW_Volunteer_Screening__c> created = new List<PW_Volunteer_Screening__c>();
        for (Id contactId : wanted) {
            for (Id stepId : steps.keySet()) {
                created.add(
                    new PW_Volunteer_Screening__c(
                        PW_Contact__c = contactId,
                        PW_Screening_Step__c = stepId,
                        PW_Status__c = NOT_STARTED,
                        PW_Application__c = applicationOf.get(contactId)
                    )
                );
            }
        }
        List<Database.SaveResult> saved = Database.insert(created, false, AccessLevel.USER_MODE);
        for (Integer i = 0; i < saved.size(); i++) {
            if (!saved[i].isSuccess()) {
                failureOf.put(created[i].PW_Contact__c, keyOf(saved[i].getErrors()));
            }
        }
    }

    // Each person's newest approved application to the plan's program (a role's plan uses the
    // role's program).
    private Map<Id, Id> latestApplications(PW_Screening_Plan__c plan, Set<Id> wanted) {
        Id programId = plan.PW_Program__c != null ? plan.PW_Program__c : plan.PW_Role__r?.PW_Program__c;
        Map<Id, Id> applicationOf = new Map<Id, Id>();
        for (PW_Application__c application : selector.approvedApplications(wanted, new Set<Id>{ programId })) {
            if (!applicationOf.containsKey(application.PW_Contact__c)) {
                applicationOf.put(application.PW_Contact__c, application.Id);
            }
        }
        return applicationOf;
    }

    private static String keyOf(List<Database.Error> errors) {
        StatusCode code = errors.isEmpty() ? null : errors[0].getStatusCode();
        return code == StatusCode.INSUFFICIENT_ACCESS_OR_READONLY ||
            code == StatusCode.INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY
            ? PW_ScreeningPipelineService.LABEL_NOT_FOUND
            : PW_Exception.LABEL_VALIDATION;
    }

    private static List<PW_RecordResultDto> results(List<Id> recordIds, Map<Id, String> failureOf) {
        List<PW_RecordResultDto> answers = new List<PW_RecordResultDto>();
        for (Id recordId : recordIds) {
            PW_RecordResultDto answer = new PW_RecordResultDto();
            answer.recordId = recordId;
            answer.errorKey = failureOf.get(recordId);
            answer.success = answer.errorKey == null;
            answers.add(answer);
        }
        return answers;
    }
}
