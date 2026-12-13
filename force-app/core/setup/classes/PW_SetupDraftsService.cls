/**
 * The Drafts part of the Setup service: the drafts a wizard's Stop button saves, so anyone can pick
 * up where it stopped. Reads go through PW_SetupDraftsSelector and writes run in user mode, so a
 * person saves, sees, and throws away only the drafts their access allows.
 */
public with sharing class PW_SetupDraftsService implements PW_ISetupDraftsService {
    /** Label key for a draft someone finished or threw away. */
    public static final String LABEL_DRAFT_GONE = 'PW_Error_Set_Draft_Gone';
    /** Days a draft is kept after its last save. */
    @TestVisible
    private static final Integer KEEP_DAYS = 30;
    private static final Integer MAX_WIZARD_KEY = 60;
    private static final Integer MAX_TITLE = 120;
    private static final Integer MAX_STEP_KEY = 60;
    private static final Integer MAX_PAYLOAD = 131072;
    private static final Set<StatusCode> GONE_CODES = new Set<StatusCode>{
        StatusCode.ENTITY_IS_DELETED,
        StatusCode.INVALID_CROSS_REFERENCE_KEY
    };

    private final PW_SetupDraftsSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_SetupDraftsService() {
        this.selector = new PW_SetupDraftsSelector();
    }

    /**
     * Saves a wizard's place when someone presses Stop: a new draft, or the same draft again.
     * @param input what Stop saves
     * @return the saved draft
     */
    public PW_WizardDraftViewDto saveWizardDraft(PW_WizardDraftInputDto input) {
        validate(input);
        PW_Wizard_Draft__c draft = new PW_Wizard_Draft__c(
            PW_Wizard_Name__c = input.wizardKey.trim(),
            PW_Title__c = input.title.trim(),
            PW_Step__c = input.stepKey.trim(),
            PW_State_Json__c = input.payloadJson,
            PW_Expires_On__c = Date.today().addDays(KEEP_DAYS)
        );
        String ownerName = UserInfo.getName();
        if (input.draftId == null) {
            requireAccess(Schema.SObjectType.PW_Wizard_Draft__c.isCreateable());
            Database.insert(draft, AccessLevel.USER_MODE);
        } else {
            requireAccess(Schema.SObjectType.PW_Wizard_Draft__c.isUpdateable());
            PW_Wizard_Draft__c existing = findDraft(input.draftId);
            draft.Id = existing.Id;
            ownerName = existing.Owner.Name;
            updateDraft(draft);
        }
        return toView(draft, Datetime.now(), ownerName);
    }

    /**
     * Lists the unfinished wizards for Home, newest first.
     * @return the drafts the running user can see
     */
    public List<PW_WizardDraftViewDto> listWizardDrafts() {
        List<PW_WizardDraftViewDto> views = new List<PW_WizardDraftViewDto>();
        if (!Schema.SObjectType.PW_Wizard_Draft__c.isAccessible()) {
            return views;
        }
        for (PW_Wizard_Draft__c draft : selector.selectOpenStaffDrafts(Date.today())) {
            views.add(toView(draft, draft.LastModifiedDate, draft.Owner.Name));
        }
        return views;
    }

    /**
     * Throws away an unfinished wizard.
     * @param draftId the draft to throw away
     * @return the drafts still left, for Home
     */
    public List<PW_WizardDraftViewDto> discardWizardDraft(Id draftId) {
        requireAccess(Schema.SObjectType.PW_Wizard_Draft__c.isDeletable());
        if (draftId == null) {
            throw goneError('No draft to throw away');
        }
        PW_Wizard_Draft__c existing = findDraft(draftId);
        try {
            Database.delete(existing, AccessLevel.USER_MODE);
        } catch (DmlException error) {
            throw translate(error);
        }
        return listWizardDrafts();
    }

    private PW_Wizard_Draft__c findDraft(Id draftId) {
        if (draftId.getSobjectType() != PW_Wizard_Draft__c.SObjectType) {
            throw goneError('Not a draft Id: ' + draftId);
        }
        List<PW_Wizard_Draft__c> found = selector.selectByIds(new Set<Id>{ draftId });
        if (found.isEmpty()) {
            throw goneError('The draft is gone or hidden: ' + draftId);
        }
        return found[0];
    }

    private void updateDraft(PW_Wizard_Draft__c draft) {
        try {
            Database.update(draft, AccessLevel.USER_MODE);
        } catch (DmlException error) {
            throw translate(error);
        }
    }

    @TestVisible
    private static Exception translate(DmlException error) {
        if (GONE_CODES.contains(error.getDmlType(0))) {
            return goneError(error.getMessage());
        }
        if (error.getDmlType(0) == StatusCode.INSUFFICIENT_ACCESS_OR_READONLY) {
            return PW_Exception.notAuthorized(error.getMessage());
        }
        return error;
    }

    private static void validate(PW_WizardDraftInputDto input) {
        if (input == null) {
            throw invalid('No draft to save');
        }
        requireText(input.wizardKey, MAX_WIZARD_KEY, 'wizardKey');
        requireText(input.title, MAX_TITLE, 'title');
        requireText(input.stepKey, MAX_STEP_KEY, 'stepKey');
        requireText(input.payloadJson, MAX_PAYLOAD, 'payloadJson');
        try {
            JSON.deserializeUntyped(input.payloadJson);
        } catch (JSONException error) {
            throw invalid('payloadJson is not JSON');
        }
    }

    private static void requireText(String value, Integer maxLength, String name) {
        if (String.isBlank(value) || value.trim().length() > maxLength) {
            throw invalid(name + ' is blank or longer than ' + maxLength);
        }
    }

    private static void requireAccess(Boolean allowed) {
        if (!allowed) {
            throw PW_Exception.notAuthorized('The user has no access to Wizard Drafts');
        }
    }

    private static PW_Exception invalid(String detail) {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
    }

    private static PW_Exception goneError(String detail) {
        return PW_Exception.validation(LABEL_DRAFT_GONE, detail);
    }

    private static PW_WizardDraftViewDto toView(PW_Wizard_Draft__c draft, Datetime updatedAt, String ownerName) {
        PW_WizardDraftViewDto view = new PW_WizardDraftViewDto();
        view.draftId = draft.Id;
        view.wizardKey = draft.PW_Wizard_Name__c;
        view.title = draft.PW_Title__c;
        view.stepKey = draft.PW_Step__c;
        view.payloadJson = draft.PW_State_Json__c;
        view.updatedAt = updatedAt;
        view.ownerName = ownerName;
        return view;
    }
}
