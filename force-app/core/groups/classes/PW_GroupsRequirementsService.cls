/**
 * The Requirements part of the Groups service: court, school, and scholarship hours and
 * verification letters (score/contracts/groups.yaml).
 *
 * Hours done are the Approved Time Entry hours tied to the requirement. Staff operations run in
 * user mode through PW_GroupsRequirementsSelector; portal operations read only the signed-in
 * volunteer's own requirements through PW_GroupsRequirementsSystem. Answers and the pace rule are in
 * PW_GroupsRequirementsViews.
 *
 * Input rules are in PW_GroupsRequirementsRules and letters in PW_GroupsRequirementsLetters.
 */
public with sharing class PW_GroupsRequirementsService implements PW_IGroupsRequirementsService {
    private static final Integer MAX_PEOPLE = 200;

    private final PW_GroupsRequirementsSelector selector = new PW_GroupsRequirementsSelector();

    /**
     * Saves a requirement. A new one is Active.
     * @param draft the requirement
     * @return the requirement with its progress
     */
    public PW_ServiceRequirementViewDto saveServiceRequirement(PW_ServiceRequirementDraftDto draft) {
        PW_GroupsRequirementsRules.checkDraft(draft);
        Map<Id, Contact> people = selector.contactsById(new Set<Id>{ draft.contactId });
        if (people.isEmpty()) {
            throw PW_GroupsRequirementsRules.invalid('The person is not one the user can see');
        }
        PW_Service_Requirement__c current = currentRequirement(draft);
        PW_Service_Requirement__c changes = current.Id == null
            ? new PW_Service_Requirement__c(PW_Contact__c = draft.contactId, PW_Status__c = current.PW_Status__c)
            : new PW_Service_Requirement__c(Id = current.Id);
        try {
            Database.upsert(PW_GroupsRequirementsRules.applyDraft(changes, draft), AccessLevel.USER_MODE);
        } catch (DmlException error) {
            throw PW_GroupsRequirementsRules.invalid('The requirement could not be saved: ' + error.getDmlType(0));
        }
        Boolean isNew = current.Id == null;
        current = PW_GroupsRequirementsRules.applyDraft(current, draft);
        current.Id = changes.Id;
        current.putSObject('PW_Contact__r', people.get(draft.contactId));
        Decimal hoursDone = isNew ? 0 : selector.approvedHours(new Set<Id>{ current.Id }).get(current.Id);
        return PW_GroupsRequirementsViews.view(current, hoursDone, null);
    }

    /**
     * Service requirements for up to 200 people, with progress and the letter link for staff.
     * @param contactIds the people
     * @return their requirements, soonest due first
     */
    public List<PW_ServiceRequirementViewDto> listServiceRequirements(List<Id> contactIds) {
        if (contactIds == null) {
            throw PW_GroupsRequirementsRules.invalid('A list of people is required');
        }
        Set<Id> people = new Set<Id>(contactIds);
        if (people.size() > MAX_PEOPLE) {
            throw new PW_Exception('More than 200 people').withLabelKey('PW_Error_Too_Many');
        }
        List<PW_Service_Requirement__c> records = selector.requirementsForContacts(people);
        Map<Id, Decimal> hours = selector.approvedHours(new Map<Id, PW_Service_Requirement__c>(records).keySet());
        Map<Id, ContentVersion> letters = selector.lettersById(PW_GroupsRequirementsRules.letterIdsOf(records));
        List<PW_ServiceRequirementViewDto> answer = new List<PW_ServiceRequirementViewDto>();
        for (PW_Service_Requirement__c record : records) {
            ContentVersion letter = letters.get(PW_GroupsRequirementsRules.letterIdOf(record));
            answer.add(
                PW_GroupsRequirementsViews.view(
                    record,
                    hours.get(record.Id),
                    letter == null ? null : PW_GroupsRequirementsViews.fileLink(letter)
                )
            );
        }
        return answer;
    }

    /**
     * The signed-in volunteer's own requirements and progress, with no file links.
     * @param identity the resolved portal identity
     * @return their requirements, soonest due first
     */
    public List<PW_ServiceRequirementViewDto> listMyServiceRequirements(PW_Identity identity) {
        requireSelf(identity);
        List<PW_Service_Requirement__c> records = PW_GroupsRequirementsSystem.requirementsForContact(
            identity.contactId
        );
        Map<Id, Decimal> hours = PW_GroupsRequirementsSystem.approvedHours(
            new Map<Id, PW_Service_Requirement__c>(records).keySet()
        );
        List<PW_ServiceRequirementViewDto> answer = new List<PW_ServiceRequirementViewDto>();
        for (PW_Service_Requirement__c record : records) {
            answer.add(PW_GroupsRequirementsViews.view(record, hours.get(record.Id), null));
        }
        return answer;
    }

    /**
     * Makes the verification letter once the hours are met, or returns the one already made. The
     * requirement is marked Met and keeps the file for staff.
     * @param identity the resolved portal identity
     * @param requirementId the volunteer's requirement
     * @return the requirement and its letter
     */
    public PW_LetterResultDto requestVerificationLetter(PW_Identity identity, Id requirementId) {
        requireSelf(identity);
        PW_Service_Requirement__c record = ownRequirement(identity, requirementId);
        Decimal hoursDone = PW_GroupsRequirementsSystem.approvedHours(new Set<Id>{ record.Id }).get(record.Id);
        if (!PW_GroupsRequirementsViews.isMet(hoursDone == null ? 0 : hoursDone, record.PW_Target_Hours__c)) {
            throw PW_Exception.validation('PW_Error_Grp_No_Letter_Yet', 'The hours are not met and approved yet');
        }
        Id letterId = PW_GroupsRequirementsRules.letterIdOf(record);
        ContentVersion letter = letterId == null ? null : PW_GroupsRequirementsSystem.letterVersion(letterId);
        if (letter == null) {
            letter = PW_GroupsRequirementsLetters.makeLetter(record, hoursDone);
            record.PW_Status__c = PW_GroupsRequirementsViews.STATUS_MET;
            PW_GroupsRequirementsSystem.saveLetter(record, letter);
        }
        return PW_GroupsRequirementsLetters.result(PW_GroupsRequirementsViews.view(record, hoursDone, null), letter);
    }

    // The saved requirement the draft changes, or a new Active one; it must stay with its person.
    private PW_Service_Requirement__c currentRequirement(PW_ServiceRequirementDraftDto draft) {
        if (draft.requirementId == null) {
            return new PW_Service_Requirement__c(
                PW_Contact__c = draft.contactId,
                PW_Status__c = PW_GroupsRequirementsViews.STATUS_ACTIVE
            );
        }
        List<PW_Service_Requirement__c> found = selector.requirementsById(new Set<Id>{ draft.requirementId });
        if (found.isEmpty() || found[0].PW_Contact__c != draft.contactId) {
            throw PW_GroupsRequirementsRules.invalid(
                'The requirement is not one the user can see, or belongs to someone else'
            );
        }
        return found[0];
    }

    private static PW_Service_Requirement__c ownRequirement(PW_Identity identity, Id requirementId) {
        PW_Service_Requirement__c record = PW_GroupsRequirementsRules.isIdOf(
                requirementId,
                PW_Service_Requirement__c.SObjectType
            )
            ? PW_GroupsRequirementsSystem.requirementById(requirementId)
            : null;
        // Someone else's requirement answers exactly as one that does not exist, after the same one
        // query, so the volunteer stays signed in and learns nothing about the Id (red team RT-41).
        if (record == null || record.PW_Contact__c != identity.contactId) {
            throw new PW_Exception('The requirement is not the volunteer\'s').withLabelKey('PW_Error_Not_Found');
        }
        return record;
    }

    private static void requireSelf(PW_Identity identity) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('No signed-in volunteer');
        }
    }
}
