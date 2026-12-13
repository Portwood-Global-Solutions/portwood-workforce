/**
 * The Checks part of the ProviderSlots service: order background checks, store the results a
 * provider sends back, and let a safety officer review them.
 *
 * Portwood never calls out. Ordering a check publishes a Provider Request event with a fresh
 * Correlation ID, saved as the check's Request ID; an adapter answers only through
 * `PW_RecordBackgroundCheckResultAction`, and a result must bring that ID back. A check keeps only
 * its status, dates, the provider's reference, and the Request ID, never a report. Everything runs
 * in user mode, so only safety officers and admins see or change checks.
 */
public with sharing class PW_ProviderSlotsChecksService implements PW_IProviderSlotsChecksService {
    /** The slot this part fills. */
    public static final String SLOT = 'Background Check';
    /** The most items one call takes. */
    public static final Integer MAX_ITEMS = 200;

    private static final String STATUS_CONSENT = 'Consent Needed';
    private static final String STATUS_REQUESTED = 'Requested';
    private static final String STATUS_IN_PROGRESS = 'In Progress';
    private static final String STATUS_CLEAR = 'Clear';
    private static final String STATUS_REVIEW = 'Needs Review';
    private static final String STATUS_NOT_ELIGIBLE = 'Not Eligible';
    private static final Set<String> RESULT_STATUSES = new Set<String>{
        STATUS_REQUESTED,
        STATUS_IN_PROGRESS,
        STATUS_CLEAR,
        STATUS_REVIEW,
        STATUS_NOT_ELIGIBLE,
        'Cancelled',
        'Expired'
    };
    private static final Set<String> OPEN_STATUSES = new Set<String>{ STATUS_REQUESTED, STATUS_IN_PROGRESS };
    private static final String LABEL_REPLAYED = 'PW_Error_Prv_Replayed_Result';
    /** Why a result for a check in each status is refused; open checks take results. */
    private static final Map<String, String> REFUSAL_BY_STATUS = new Map<String, String>{
        'Consent Needed' => 'PW_Error_Prv_Consent_Missing',
        STATUS_CLEAR => LABEL_REPLAYED,
        STATUS_REVIEW => LABEL_REPLAYED,
        STATUS_NOT_ELIGIBLE => LABEL_REPLAYED,
        'Cancelled' => LABEL_REPLAYED,
        'Expired' => LABEL_REPLAYED
    };
    private static final Map<Boolean, String> ERROR_BY_SAVED = new Map<Boolean, String>{
        true => null,
        false => PW_Exception.LABEL_NOT_AUTHORIZED
    };
    private static final String OUTCOME_CLEAR = 'Clear';
    private static final String OUTCOME_NOTICE = 'Pre-Adverse Notice';
    private static final Map<String, String> STATUS_BY_OUTCOME = new Map<String, String>{
        OUTCOME_CLEAR => STATUS_CLEAR,
        OUTCOME_NOTICE => null,
        'Adverse Action' => STATUS_NOT_ELIGIBLE
    };
    private static final Integer DEFAULT_WAIT_DAYS = 5;
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String LABEL_NOT_READY = 'PW_Error_Prv_Slot_Not_Ready';
    private static final String LABEL_UNKNOWN = 'PW_Error_Prv_Unknown_Request';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_WAITING = 'PW_Error_Prv_Waiting_Period';
    private static final String LOG_SOURCE = 'PW_ProviderSlotsChecksService';
    private static final PW_ProviderSlotsChecksSelector SELECTOR = new PW_ProviderSlotsChecksSelector();

    /**
     * Orders checks. People who signed the consent form get a check with Status Requested and a
     * Provider Request event; the others get a check with Status Consent Needed and the consent
     * email. A person with a check already out gets that check back, not a second one.
     * @param request the people and the check package
     * @return one entry per person
     */
    public List<PW_ProviderRequestResultDto> requestBackgroundChecks(PW_BackgroundCheckRequestDto request) {
        return new Ordering(request).run();
    }

    /**
     * Stores results from a provider: status, dates, and the provider's reference only. Each
     * result must bring back the Correlation ID Portwood sent; one bad result never stops the
     * others. A Needs Review result tells the safety officers.
     * @param results the results, at most 200
     * @return one outcome per result, in order
     */
    public List<PW_RecordResultDto> recordBackgroundCheckResults(List<PW_BackgroundCheckResultDto> results) {
        return new Intake(results).run();
    }

    /**
     * Lists checks for the safety officer, the ones needing review first. Anyone without
     * Background Check access gets an empty list.
     * @param statuses the statuses to keep; empty or null keeps them all
     * @return the checks
     */
    public List<PW_BackgroundCheckViewDto> listBackgroundChecks(List<String> statuses) {
        Set<String> known = new Set<String>(RESULT_STATUSES);
        known.add(STATUS_CONSENT);
        Set<String> asked = new Set<String>(statuses ?? new List<String>());
        require(known.containsAll(asked), PW_Exception.LABEL_VALIDATION);
        if (asked.isEmpty()) {
            asked = known;
        }
        Map<Boolean, List<PW_BackgroundCheckViewDto>> byReview = new Map<Boolean, List<PW_BackgroundCheckViewDto>>{
            true => new List<PW_BackgroundCheckViewDto>(),
            false => new List<PW_BackgroundCheckViewDto>()
        };
        if (!Schema.SObjectType.PW_Background_Check__c.isAccessible()) {
            return byReview.get(true);
        }
        Integer waitDays = waitDays();
        for (PW_Background_Check__c check : SELECTOR.selectByStatuses(asked)) {
            byReview.get(check.PW_Status__c == STATUS_REVIEW).add(view(check, waitDays));
        }
        byReview.get(true).addAll(byReview.get(false));
        return byReview.get(true);
    }

    /**
     * Records the safety officer's decision on a check that needs review. Clear clears it.
     * Pre-Adverse Notice emails the person and starts the waiting period. Adverse Action, once
     * the waiting period is over, marks the check Not Eligible and sends the final notice.
     * @param review the decision
     * @return the check after the decision
     */
    public PW_BackgroundCheckViewDto reviewBackgroundCheck(PW_CheckReviewDto review) {
        return new Review(review).run();
    }

    private static void require(Boolean condition, String labelKey) {
        if (!condition) {
            throw PW_Exception.validation(labelKey, 'Refused: ' + labelKey);
        }
    }

    private static String readyAdapter() {
        Map<String, PW_SlotStatusDto> bySlot = new Map<String, PW_SlotStatusDto>();
        for (PW_SlotStatusDto status : PW_ProviderSlotsServices.slots().getSlotStatuses()) {
            bySlot.put(status.slot, status);
        }
        PW_SlotStatusDto status = bySlot.get(SLOT);
        require(status?.ready == true, LABEL_NOT_READY);
        return status.adapterName ?? status.adapterKind;
    }

    private static Integer waitDays() {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance('Default');
        return (settings?.PW_Adverse_Wait_Days__c ?? DEFAULT_WAIT_DAYS).intValue();
    }

    private static PW_BackgroundCheckViewDto view(PW_Background_Check__c check, Integer waitDays) {
        PW_BackgroundCheckViewDto row = new PW_BackgroundCheckViewDto();
        row.checkId = check.Id;
        row.contactId = check.PW_Contact__c;
        row.contactName = check.PW_Contact__r?.Name;
        row.packageName = check.PW_Package_Name__c;
        row.status = check.PW_Status__c;
        row.requestedOn = check.PW_Requested_On__c?.date();
        row.completedOn = check.PW_Completed_On__c?.date();
        row.expiresOn = check.PW_Expires_On__c;
        row.noticeSentOn = check.PW_Notice_Sent_On__c;
        row.nextStepDue = check.PW_Notice_Sent_On__c?.addDays(waitDays);
        return row;
    }

    private static PW_TemplatedSendDto send(Id contactId, String template, Id relatedId) {
        PW_TemplatedSendDto row = new PW_TemplatedSendDto();
        row.contactId = contactId;
        row.templateKey = template;
        row.relatedRecordId = relatedId;
        row.mergeValues = new Map<String, String>();
        return row;
    }

    private static void deliver(List<PW_TemplatedSendDto> sends) {
        if (!sends.isEmpty()) {
            PW_MessagingServices.sends().sendTemplated(sends);
        }
    }

    private static PW_ProviderRequestResultDto requestResult(Id checkId, String requestKey) {
        PW_ProviderRequestResultDto row = new PW_ProviderRequestResultDto();
        row.requestKey = requestKey;
        row.slot = SLOT;
        row.recordId = checkId;
        row.action = 'Order';
        row.published = false;
        return row;
    }

    /** One call to requestBackgroundChecks. */
    private inherited sharing class Ordering {
        private final PW_BackgroundCheckRequestDto request;
        private final List<Id> contactIds = new List<Id>();
        private final Map<Id, ContactChecks> history = new Map<Id, ContactChecks>();
        private final Map<Id, PW_ProviderRequestResultDto> results = new Map<Id, PW_ProviderRequestResultDto>();
        private final List<PW_Background_Check__c> toOrder = new List<PW_Background_Check__c>();
        private final List<PW_Background_Check__c> toAsk = new List<PW_Background_Check__c>();
        private final Map<Boolean, List<PW_Background_Check__c>> byConsent = new Map<Boolean, List<PW_Background_Check__c>>{
            true => toOrder,
            false => toAsk
        };

        private Ordering(PW_BackgroundCheckRequestDto request) {
            this.request = request;
        }

        private List<PW_ProviderRequestResultDto> run() {
            validate();
            if (contactIds.isEmpty()) {
                return new List<PW_ProviderRequestResultDto>();
            }
            require(Schema.SObjectType.PW_Background_Check__c.isCreateable(), PW_Exception.LABEL_NOT_AUTHORIZED);
            String adapter = readyAdapter();
            for (PW_Background_Check__c check : SELECTOR.selectByContactIds(history.keySet())) {
                history.get(check.PW_Contact__c).add(check);
            }
            plan(adapter);
            List<PW_Background_Check__c> toSave = new List<PW_Background_Check__c>(toOrder);
            toSave.addAll(toAsk);
            Database.upsert(toSave, AccessLevel.USER_MODE);
            order(adapter);
            askForConsent();
            List<PW_ProviderRequestResultDto> ordered = new List<PW_ProviderRequestResultDto>();
            for (Id contactId : contactIds) {
                ordered.add(results.get(contactId) ?? history.get(contactId).openResult());
            }
            return ordered;
        }

        private void validate() {
            require(request?.contactIds != null, PW_Exception.LABEL_VALIDATION);
            require(request.contactIds.size() <= MAX_ITEMS, LABEL_TOO_MANY);
            require(
                String.isNotBlank(request.packageName) && request.packageName.length() <= 80,
                PW_Exception.LABEL_VALIDATION
            );
            for (Id contactId : request.contactIds) {
                require(contactId?.getSObjectType() == Contact.SObjectType, PW_Exception.LABEL_NOT_AUTHORIZED);
                if (history.put(contactId, new ContactChecks()) == null) {
                    contactIds.add(contactId);
                }
            }
        }

        private void plan(String adapter) {
            for (Id contactId : contactIds) {
                ContactChecks past = history.get(contactId);
                if (past.open == null) {
                    PW_Background_Check__c next = past.next(contactId, request.packageName, adapter);
                    byConsent.get(past.consented).add(next);
                }
            }
        }

        private void order(String adapter) {
            Map<Id, String> requestIds = new Map<Id, String>();
            List<PW_Provider_Request__e> events = new List<PW_Provider_Request__e>();
            List<PW_ProviderRequestResultDto> rows = new List<PW_ProviderRequestResultDto>();
            for (PW_Background_Check__c check : toOrder) {
                String key = EncodingUtil.convertToHex(Crypto.generateAesKey(128));
                requestIds.put(check.Id, key);
                events.add(requestEvent(check, adapter, key));
                rows.add(requestResult(check.Id, key));
                results.put(check.PW_Contact__c, rows[rows.size() - 1]);
            }
            PW_ProviderSlotsChecksSystem.saveRequestIds(requestIds);
            List<Database.SaveResult> published = EventBus.publish(events);
            for (Integer i = 0; i < published.size(); i++) {
                rows[i].published = published[i].isSuccess();
            }
        }

        private PW_Provider_Request__e requestEvent(PW_Background_Check__c check, String adapter, String key) {
            return new PW_Provider_Request__e(
                PW_Slot__c = SLOT,
                PW_Adapter_Name__c = adapter,
                PW_Action__c = 'Order',
                PW_Record_Id__c = check.Id,
                PW_Correlation_Id__c = key,
                PW_Payload_Json__c = JSON.serialize(
                    new Map<String, Object>{ 'packageName' => check.PW_Package_Name__c }
                )
            );
        }

        private void askForConsent() {
            if (toAsk.isEmpty()) {
                return;
            }
            String link = (PW_PortalAddress.baseUrl() ?? '') + '/#/waivers';
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (PW_Background_Check__c check : toAsk) {
                PW_ProviderRequestResultDto row = requestResult(check.Id, null);
                row.action = 'Consent';
                results.put(check.PW_Contact__c, row);
                PW_TemplatedSendDto consent = send(check.PW_Contact__c, 'PW_Check_Consent_Request', check.Id);
                consent.mergeValues.put('link', link);
                sends.add(consent);
            }
            deliver(sends);
        }
    }

    /** One person's earlier checks: whether they consented, and any check still out or waiting. */
    private inherited sharing class ContactChecks {
        private Boolean consented = false;
        private PW_Background_Check__c open;
        private PW_Background_Check__c waiting;

        private void add(PW_Background_Check__c check) {
            consented = consented || check.PW_Consent_Given_On__c != null || check.PW_Consent_Waiver__c != null;
            if (OPEN_STATUSES.contains(check.PW_Status__c)) {
                open = open ?? check;
            }
            if (check.PW_Status__c == STATUS_CONSENT) {
                waiting = waiting ?? check;
            }
        }

        private PW_ProviderRequestResultDto openResult() {
            return requestResult(open.Id, open.PW_Request_Id__c);
        }

        private PW_Background_Check__c next(Id contactId, String packageName, String adapter) {
            PW_Background_Check__c check = new PW_Background_Check__c(
                Id = waiting?.Id,
                PW_Contact__c = contactId,
                PW_Package_Name__c = packageName,
                PW_Provider__c = adapter,
                PW_Status__c = STATUS_CONSENT
            );
            if (consented) {
                check.PW_Status__c = STATUS_REQUESTED;
                check.PW_Requested_On__c = Datetime.now();
            }
            return check;
        }
    }

    /** One call to recordBackgroundCheckResults. */
    private inherited sharing class Intake {
        private final List<PW_BackgroundCheckResultDto> items;
        private final Map<String, PW_Background_Check__c> byKey = new Map<String, PW_Background_Check__c>();
        private final Set<String> used = new Set<String>();
        private final List<PW_RecordResultDto> outcomes = new List<PW_RecordResultDto>();
        private final List<PW_Background_Check__c> updates = new List<PW_Background_Check__c>();
        private final List<PW_RecordResultDto> updateRows = new List<PW_RecordResultDto>();
        private final Map<Boolean, List<Id>> reviewIds = new Map<Boolean, List<Id>>{
            true => new List<Id>(),
            false => new List<Id>()
        };

        private Intake(List<PW_BackgroundCheckResultDto> results) {
            this.items = results ?? new List<PW_BackgroundCheckResultDto>();
        }

        private List<PW_RecordResultDto> run() {
            require(items.size() <= MAX_ITEMS, LABEL_TOO_MANY);
            Set<String> keys = new Set<String>();
            for (PW_BackgroundCheckResultDto item : items) {
                keys.add(item?.requestKey);
            }
            for (PW_Background_Check__c check : SELECTOR.selectByRequestIds(keys)) {
                byKey.put(check.PW_Request_Id__c, check);
            }
            for (PW_BackgroundCheckResultDto item : items) {
                judge(item);
            }
            List<Database.SaveResult> saved = Database.update(updates, false, AccessLevel.USER_MODE);
            for (Integer i = 0; i < saved.size(); i++) {
                updateRows[i].success = saved[i].isSuccess();
                updateRows[i].errorKey = ERROR_BY_SAVED.get(saved[i].isSuccess());
                reviewIds.get(saved[i].isSuccess() && updates[i].PW_Status__c == STATUS_REVIEW).add(updates[i].Id);
            }
            tellSafetyOfficers(reviewIds.get(true));
            return outcomes;
        }

        private void judge(PW_BackgroundCheckResultDto item) {
            PW_Background_Check__c check = byKey.get(item?.requestKey);
            String errorKey = matchRefusal(item, check) ?? contentRefusal(item);
            PW_RecordResultDto row = new PW_RecordResultDto();
            row.recordId = check?.Id;
            row.success = errorKey == null;
            row.errorKey = errorKey;
            outcomes.add(row);
            if (errorKey == null) {
                used.add(item.requestKey);
                updates.add(applied(check.Id, item));
                updateRows.add(row);
            }
        }

        private String matchRefusal(PW_BackgroundCheckResultDto item, PW_Background_Check__c check) {
            if (check == null || (item.checkId ?? check.Id) != check.Id) {
                return LABEL_UNKNOWN;
            }
            return used.contains(item.requestKey) ? LABEL_REPLAYED : REFUSAL_BY_STATUS.get(check.PW_Status__c);
        }

        private String contentRefusal(PW_BackgroundCheckResultDto item) {
            if (RESULT_STATUSES.contains(item.status) && (item.providerReference?.length() ?? 0) <= 255) {
                return null;
            }
            return PW_Exception.LABEL_VALIDATION;
        }

        private PW_Background_Check__c applied(Id checkId, PW_BackgroundCheckResultDto item) {
            PW_Background_Check__c change = new PW_Background_Check__c(
                Id = checkId,
                PW_Status__c = item.status,
                PW_Expires_On__c = item.expiresOn,
                PW_Provider_Ref__c = item.providerReference
            );
            if (!OPEN_STATUSES.contains(item.status)) {
                Date completed = item.completedOn ?? Date.today();
                change.PW_Completed_On__c = Datetime.newInstance(completed, Time.newInstance(12, 0, 0, 0));
            }
            return change;
        }

        private void tellSafetyOfficers(List<Id> checkIds) {
            if (checkIds.isEmpty()) {
                return;
            }
            try {
                deliver(reviewSends(checkIds));
            } catch (Exception error) {
                // The results are already stored; a notice that fails must not undo them.
                PW_ErrorLog.log(LOG_SOURCE, error);
            }
        }

        private List<PW_TemplatedSendDto> reviewSends(List<Id> checkIds) {
            Map<Id, String> names = new Map<Id, String>();
            for (PW_Background_Check__c check : byKey.values()) {
                names.put(check.Id, check.PW_Contact__r?.Name);
            }
            String base = URL.getOrgDomainUrl().toExternalForm() + '/';
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (Id officerId : SELECTOR.selectSafetyOfficerIds()) {
                for (Id checkId : checkIds) {
                    PW_TemplatedSendDto notice = send(null, 'PW_Check_Needs_Review', checkId);
                    notice.userId = officerId;
                    notice.mergeValues.put('who', names.get(checkId));
                    notice.mergeValues.put('link', base + checkId);
                    sends.add(notice);
                }
            }
            return sends;
        }
    }

    /** One call to reviewBackgroundCheck. */
    private inherited sharing class Review {
        private final PW_CheckReviewDto review;
        private PW_Background_Check__c check;
        private Integer waitDays;

        private Review(PW_CheckReviewDto review) {
            this.review = review;
        }

        private PW_BackgroundCheckViewDto run() {
            require(
                review?.checkId != null &&
                    STATUS_BY_OUTCOME.containsKey(review.outcome) &&
                    (review.note?.length() ?? 0) <= 2000 &&
                    (review.outcome == OUTCOME_CLEAR || String.isNotBlank(review.note)),
                PW_Exception.LABEL_VALIDATION
            );
            require(review.checkId.getSObjectType() == PW_Background_Check__c.SObjectType, LABEL_NOT_FOUND);
            require(Schema.SObjectType.PW_Background_Check__c.isUpdateable(), PW_Exception.LABEL_NOT_AUTHORIZED);
            List<PW_Background_Check__c> found = SELECTOR.selectForReview(review.checkId);
            require(!found.isEmpty(), LABEL_NOT_FOUND);
            check = found[0];
            require(check.PW_Status__c == STATUS_REVIEW, PW_Exception.LABEL_VALIDATION);
            waitDays = waitDays();
            Database.update(decision(), AccessLevel.USER_MODE);
            notifyPerson();
            return view(check, waitDays);
        }

        private PW_Background_Check__c decision() {
            if (STATUS_BY_OUTCOME.get(review.outcome) == STATUS_NOT_ELIGIBLE) {
                Date due = check.PW_Notice_Sent_On__c?.addDays(waitDays);
                require(due != null && Date.today() >= due, LABEL_WAITING);
            }
            check.PW_Status__c = STATUS_BY_OUTCOME.get(review.outcome) ?? check.PW_Status__c;
            return new PW_Background_Check__c(
                Id = check.Id,
                PW_Status__c = check.PW_Status__c,
                PW_Reviewed_By__c = UserInfo.getUserId(),
                PW_Decision_Note__c = review.note ?? check.PW_Decision_Note__c
            );
        }

        private void notifyPerson() {
            if (review.outcome == OUTCOME_CLEAR) {
                return;
            }
            PW_TemplatedSendDto notice = send(check.PW_Contact__c, 'PW_Check_Adverse_Action', check.Id);
            notice.mergeValues.put('provider', check.PW_Provider__c);
            if (review.outcome == OUTCOME_NOTICE) {
                PW_ProviderSlotsChecksSystem.saveNoticeSentOn(check.Id, Date.today());
                check.PW_Notice_Sent_On__c = Date.today();
                notice.templateKey = 'PW_Check_Pre_Adverse_Notice';
                notice.mergeValues.put('days', String.valueOf(waitDays));
            }
            deliver(new List<PW_TemplatedSendDto>{ notice });
        }
    }
}
