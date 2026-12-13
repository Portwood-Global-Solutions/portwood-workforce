/**
 * The Templates part of the Waiver service: the waiver wizard's drafts, publishing a version, the
 * Waiver Editor's list, and emailing people a link to sign. Runs in user mode: queries through
 * PW_WaiverTemplatesSelector and writes with AccessLevel.USER_MODE.
 */
public with sharing class PW_WaiverTemplatesService implements PW_IWaiverTemplatesService {
    /** The most people one request call takes. */
    public static final Integer MAX_ITEMS = 200;
    /** Label key for a waiver with no text. */
    public static final String LABEL_EMPTY_BODY = 'PW_Error_Wvr_Empty_Body';
    /** Label key for a request to sign a waiver that is not live. */
    public static final String LABEL_NOT_ACTIVE = 'PW_Error_Wvr_Not_Active';
    /** Label key for a record that does not exist or the user cannot see. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** Label key for a call over MAX_ITEMS. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';

    private static final String STATUS_DRAFT = 'Draft';
    private static final String STATUS_ACTIVE = 'Active';
    private static final String TEMPLATE_REQUEST = 'PW_Waiver_Request';
    private static final Integer MAX_NAME = 80;
    private static final Integer MAX_BODY = 131072;
    private static final Integer MAX_MONTHS = 120;

    private final PW_WaiverTemplatesSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_WaiverTemplatesService() {
        this.selector = new PW_WaiverTemplatesSelector();
    }

    /**
     * Saves the wizard's draft: updates a Draft version in place, or starts the next version of a
     * live waiver (reusing its open draft), or starts a new waiver at version 1.
     * @param draft the wizard's answers
     * @return the saved draft
     */
    public PW_WaiverTemplateViewDto saveTemplateDraft(PW_WaiverDraftDto draft) {
        checkDraft(draft);
        refuseIf(
            !Schema.SObjectType.PW_Waiver_Template__c.isCreateable() ||
            !Schema.SObjectType.PW_Waiver_Template__c.isUpdateable(),
            PW_Exception.notAuthorized('The user has no access to Waivers')
        );
        PW_Waiver_Template__c saved = new PW_Waiver_Template__c(
            Name = draft.name.trim(),
            PW_Body__c = draft.bodyHtml,
            PW_Validity_Months__c = draft.validityMonths,
            PW_Requires_Guardian__c = draft.guardianForMinors == true,
            PW_Scope_Json__c = scopeOf(draft)
        );
        placeInSeries(saved, draft.templateId);
        Database.upsert(saved, true, AccessLevel.USER_MODE);
        PW_WaiverTemplateViewDto view = viewOf(saved, 0);
        view.roleIds = draft.roleIds ?? new List<Id>();
        return view;
    }

    /**
     * Publishes a version: it goes Active, the live version retires, and the waiver's requirement
     * and Role Requirements follow it.
     * @param templateId the version to publish
     * @return the published version
     */
    public PW_WaiverTemplateViewDto activateTemplate(Id templateId) {
        PW_Waiver_Template__c template = templateId == null ? null : selector.selectTemplate(templateId);
        refuseIf(template == null, PW_Exception.validation(LABEL_NOT_FOUND, 'No such waiver'));
        refuseIf(String.isBlank(template.PW_Body__c?.stripHtmlTags()), emptyBody());
        List<Id> roleIds = new PW_WaiverTemplatesPublish(selector, template).publish();
        PW_WaiverTemplateViewDto view = viewOf(template, 0);
        view.roleIds = roleIds;
        return view;
    }

    /**
     * Every waiver version, with its signature count and the roles it is required for.
     * @return one view per version, by name and version
     */
    public List<PW_WaiverTemplateViewDto> listTemplates() {
        if (!Schema.SObjectType.PW_Waiver_Template__c.isAccessible()) {
            return new List<PW_WaiverTemplateViewDto>();
        }
        List<PW_Waiver_Template__c> templates = selector.selectAllTemplates();
        Set<Id> templateIds = new Map<Id, PW_Waiver_Template__c>(templates).keySet();
        Map<Id, Integer> counts = Schema.SObjectType.PW_Waiver_Acceptance__c.isAccessible()
            ? selector.countSignatures(templateIds)
            : new Map<Id, Integer>();
        Map<Id, List<Id>> rolesOf = new Map<Id, List<Id>>();
        for (PW_Role_Requirement__c link : selector.selectRolesRequiring(templateIds)) {
            Id templateId = link.PW_Requirement__r.PW_Waiver_Template__c;
            if (!rolesOf.containsKey(templateId)) {
                rolesOf.put(templateId, new List<Id>());
            }
            rolesOf.get(templateId).add(link.PW_Role__c);
        }
        List<PW_WaiverTemplateViewDto> views = new List<PW_WaiverTemplateViewDto>();
        for (PW_Waiver_Template__c template : templates) {
            PW_WaiverTemplateViewDto view = viewOf(template, counts.get(template.Id) ?? 0);
            view.roleIds = rolesOf.get(template.Id) ?? new List<Id>();
            views.add(view);
        }
        return views;
    }

    /**
     * Emails people PW_Waiver_Request with a link to the portal's Waivers page. A person the email
     * cannot reach fails alone.
     * @param contactIds the people, at most 200
     * @param templateId the live waiver
     * @return one result per person, in order
     */
    public List<PW_RecordResultDto> sendWaiverRequests(List<Id> contactIds, Id templateId) {
        refuseIf(contactIds == null || templateId == null, invalid());
        refuseIf(contactIds.size() > MAX_ITEMS, PW_Exception.validation(LABEL_TOO_MANY, 'More than 200 at once'));
        PW_Waiver_Template__c template = selector.selectForSending(templateId);
        refuseIf(template == null, PW_Exception.validation(LABEL_NOT_FOUND, 'No such waiver'));
        refuseIf(
            template.PW_Status__c != STATUS_ACTIVE,
            PW_Exception.validation(LABEL_NOT_ACTIVE, 'The waiver is not live')
        );
        if (contactIds.isEmpty()) {
            return new List<PW_RecordResultDto>();
        }
        String base = PW_PortalAddress.baseUrl();
        String signLink = base == null ? '' : base.removeEnd('/') + '/#/waivers';
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (Id contactId : contactIds) {
            PW_TemplatedSendDto send = new PW_TemplatedSendDto();
            send.contactId = contactId;
            send.relatedRecordId = template.Id;
            send.templateKey = TEMPLATE_REQUEST;
            send.mergeValues = new Map<String, String>{ 'waiverName' => template.Name, 'signLink' => signLink };
            sends.add(send);
        }
        return PW_MessagingServices.sends().sendTemplated(sends);
    }

    // Sets the series, version, and Id: the draft itself, the live waiver's open draft or next
    // version, or a new waiver.
    private void placeInSeries(PW_Waiver_Template__c saved, Id fromId) {
        saved.PW_Status__c = STATUS_DRAFT;
        PW_Waiver_Template__c source = fromId == null ? null : selector.selectTemplate(fromId);
        refuseIf(fromId != null && source == null, PW_Exception.validation(LABEL_NOT_FOUND, 'No such waiver'));
        if (source == null) {
            saved.PW_Series__c = newSeries(saved.Name);
            saved.PW_Version__c = 1;
            return;
        }
        saved.PW_Series__c = source.PW_Series__c;
        List<PW_Waiver_Template__c> versions = selector.selectSeries(source.PW_Series__c);
        for (PW_Waiver_Template__c version : versions) {
            if (version.PW_Status__c == STATUS_DRAFT) {
                saved.Id = version.Id;
                saved.PW_Version__c = version.PW_Version__c;
                return;
            }
        }
        saved.PW_Version__c = (versions.isEmpty() ? 0 : versions[0].PW_Version__c) + 1;
    }

    private static void checkDraft(PW_WaiverDraftDto draft) {
        refuseIf(draft == null, invalid());
        String name = draft.name?.trim();
        Boolean bad =
            String.isBlank(name) ||
            name.length() > MAX_NAME ||
            draft.bodyHtml?.length() > MAX_BODY ||
            (draft.validityMonths != null && (draft.validityMonths < 1 || draft.validityMonths > MAX_MONTHS)) ||
            draft.programIds?.size() > MAX_ITEMS ||
            draft.roleIds?.size() > MAX_ITEMS;
        refuseIf(bad, invalid());
        refuseIf(String.isBlank(draft.bodyHtml?.stripHtmlTags()), emptyBody());
    }

    private static String scopeOf(PW_WaiverDraftDto draft) {
        if (draft.programIds == null && draft.roleIds == null) {
            return null;
        }
        return JSON.serialize(
            new Map<String, List<Id>>{
                'programIds' => draft.programIds ?? new List<Id>(),
                'roleIds' => draft.roleIds ?? new List<Id>()
            }
        );
    }

    // A readable, unique code: the name in lowercase words, then 8 random hex characters.
    private static String newSeries(String name) {
        String words = name.toLowerCase().replaceAll('[^a-z0-9]+', '-').removeStart('-').removeEnd('-').left(60);
        String suffix = EncodingUtil.convertToHex(Crypto.generateAesKey(128)).left(8);
        return String.isBlank(words) ? 'waiver-' + suffix : words + '-' + suffix;
    }

    private static PW_WaiverTemplateViewDto viewOf(PW_Waiver_Template__c template, Integer signatures) {
        PW_WaiverTemplateViewDto view = new PW_WaiverTemplateViewDto();
        view.templateId = template.Id;
        view.name = template.Name;
        view.version = template.PW_Version__c?.intValue();
        view.status = template.PW_Status__c;
        view.bodyHtml = template.PW_Body__c;
        view.validityMonths = template.PW_Validity_Months__c?.intValue();
        view.guardianForMinors = template.PW_Requires_Guardian__c == true;
        view.activeSince = template.PW_Activated_On__c?.date();
        view.acceptedCount = signatures;
        return view;
    }

    private static PW_Exception invalid() {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The input failed a check');
    }

    private static PW_Exception emptyBody() {
        return PW_Exception.validation(LABEL_EMPTY_BODY, 'The waiver has no text');
    }

    private static void refuseIf(Boolean refused, PW_Exception refusal) {
        if (refused) {
            throw refusal;
        }
    }
}
