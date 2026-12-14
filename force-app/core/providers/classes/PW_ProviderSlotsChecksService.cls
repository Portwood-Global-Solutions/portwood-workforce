/**
 * The Checks part of the ProviderSlots service: order background checks, store the results a
 * provider sends back, and let a safety officer review them.
 *
 * Portwood never calls out, and nothing here publishes (A32, RT-21). Ordering a check saves an
 * Outgoing Provider Request (Action Order) with a fresh Correlation ID, saved as the check's
 * Request ID; the outbox's change-event trigger sends it (A33). A check is ordered only when its
 * own Authorization Form was signed for its package within the last 30 days (RT-27). Status and
 * Person change only with PW_ProviderSlotsGuard on. An adapter answers only through
 * `PW_RecordBackgroundCheckResultAction`, and a result must bring that ID back. A check keeps only
 * its status, dates, the provider's reference, and the Request ID, never a report. Ordering, lists,
 * and reviews run in user mode, so only safety officers and admins see or change checks; results
 * are stored by `PW_ProviderSlotsChecksSystem` for holders of the `PW_Provider_Intake` custom
 * permission only.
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
    /** The custom permission an adapter's user needs to store results. */
    public static final String INTAKE_PERMISSION = 'PW_Provider_Intake';
    private static final String OUTCOME_CLEAR = 'Clear';
    private static final String OUTCOME_NOTICE = 'Pre-Adverse Notice';
    private static final Map<String, String> STATUS_BY_OUTCOME = new Map<String, String>{
        OUTCOME_CLEAR => STATUS_CLEAR,
        OUTCOME_NOTICE => null,
        'Adverse Action' => STATUS_NOT_ELIGIBLE
    };
    private static final Integer DEFAULT_WAIT_DAYS = 5;
    /** How long a check's own consent counts, in days. */
    public static final Integer CONSENT_DAYS = 30;
    private static final String LABEL_BAD_CHANGE = 'PW_Error_Prv_Bad_Status_Change';
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String LABEL_NOT_READY = 'PW_Error_Prv_Slot_Not_Ready';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_WAITING = 'PW_Error_Prv_Waiting_Period';
    private static final String LOG_SOURCE = 'PW_ProviderSlotsChecksService';
    private static final PW_ProviderSlotsChecksSelector SELECTOR = new PW_ProviderSlotsChecksSelector();

    /**
     * Orders checks. A person whose check for this package waits on consent they gave within the
     * last 30 days gets it ordered: Status Requested and an Outgoing Provider Request. Everyone else
     * gets a check with Status Consent Needed (the waiting one, or a new one) and the consent email
     * again. A person with a check already out gets that check back, not a second one.
     * @param request the people and the check package
     * @return one entry per person
     */
    public List<PW_ProviderRequestResultDto> requestBackgroundChecks(PW_BackgroundCheckRequestDto request) {
        return new Ordering(request).run();
    }

    /**
     * Stores results from a provider: status, dates, and the provider's reference only. Only a
     * holder of the `PW_Provider_Intake` custom permission may call it. Each result must bring back
     * the Correlation ID of an open request and move the check to an allowed next status; one bad
     * result never stops the others. A Needs Review result tells the safety officers.
     * @param results the results, at most 200
     * @return one outcome per result, in order
     */
    public List<PW_RecordResultDto> recordBackgroundCheckResults(List<PW_BackgroundCheckResultDto> results) {
        require(FeatureManagement.checkPermission(INTAKE_PERMISSION), PW_Exception.LABEL_NOT_AUTHORIZED);
        List<PW_BackgroundCheckResultDto> items = results ?? new List<PW_BackgroundCheckResultDto>();
        require(items.size() <= MAX_ITEMS, LABEL_TOO_MANY);
        PW_ProviderSlotsChecksSystem.Recorded recorded = PW_ProviderSlotsChecksSystem.recordResults(items);
        tellSafetyOfficers(recorded.needsReview);
        return recorded.outcomes;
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
        List<PW_Background_Check__c> checks = SELECTOR.selectByStatuses(asked);
        Set<Id> readable = readablePeople(checks);
        for (PW_Background_Check__c check : checks) {
            byReview.get(check.PW_Status__c == STATUS_REVIEW).add(view(check, waitDays, readable));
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

    /**
     * RT-45: a user-mode query answers a lookup parent's Name even when the caller cannot open that
     * Contact, so a view shows the name only for people PW_ReadableRecords says the caller can read.
     * @param checks the checks the views are built from
     * @return the Ids of the checks' people the caller can read
     */
    private static Set<Id> readablePeople(List<PW_Background_Check__c> checks) {
        Set<Id> people = new Set<Id>();
        for (PW_Background_Check__c check : checks) {
            people.add(check.PW_Contact__c);
        }
        return PW_ReadableRecords.readable(people);
    }

    private static PW_BackgroundCheckViewDto view(PW_Background_Check__c check, Integer waitDays, Set<Id> readable) {
        PW_BackgroundCheckViewDto row = new PW_BackgroundCheckViewDto();
        row.checkId = check.Id;
        row.contactId = check.PW_Contact__c;
        row.contactName = readable.contains(check.PW_Contact__c) ? check.PW_Contact__r?.Name : null;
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

    private static void tellSafetyOfficers(Map<Id, String> names) {
        if (names.isEmpty()) {
            return;
        }
        try {
            String base = URL.getOrgDomainUrl().toExternalForm() + '/';
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (Id officerId : PW_ProviderSlotsChecksSystem.safetyOfficerIds()) {
                for (Id checkId : names.keySet()) {
                    PW_TemplatedSendDto notice = send(null, 'PW_Check_Needs_Review', checkId);
                    notice.userId = officerId;
                    notice.mergeValues.put('who', names.get(checkId));
                    notice.mergeValues.put('link', base + checkId);
                    sends.add(notice);
                }
            }
            deliver(sends);
        } catch (Exception error) {
            // The results are already stored; a notice that fails must not undo them.
            PW_ErrorLog.log(LOG_SOURCE, error);
        }
    }

    /** One call to requestBackgroundChecks. */
    private inherited sharing class Ordering {
        private final PW_BackgroundCheckRequestDto request;
        private final List<Id> contactIds = new List<Id>();
        private final Map<Id, ContactChecks> history = new Map<Id, ContactChecks>();
        private final Map<Id, PW_ProviderRequestResultDto> results = new Map<Id, PW_ProviderRequestResultDto>();
        private final List<PW_Background_Check__c> toOrder = new List<PW_Background_Check__c>();
        private final List<PW_Background_Check__c> toAsk = new List<PW_Background_Check__c>();
        private final List<PW_Background_Check__c> newChecks = new List<PW_Background_Check__c>();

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
                history.get(check.PW_Contact__c).add(check, request.packageName);
            }
            plan(adapter);
            permit();
            List<PW_ProviderRequestResultDto> sent = PW_ProviderSlotsChecksSystem.save(newChecks, toOrder, adapter);
            for (Integer i = 0; i < sent.size(); i++) {
                results.put(toOrder[i].PW_Contact__c, sent[i]);
            }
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
                if (past.open != null) {
                    continue;
                }
                if (past.consented()) {
                    toOrder.add(past.waiting);
                    continue;
                }
                PW_Background_Check__c check = past.waiting ?? past.newCheck(contactId, request.packageName, adapter);
                if (check.Id == null) {
                    newChecks.add(check);
                }
                toAsk.add(check);
            }
        }

        // A user-mode save of the new checks (Person and Status only) and of the checks to order
        // (no change) proves the caller may create the one and edit the other; Portwood then writes
        // the system-managed fields.
        private void permit() {
            List<PW_Background_Check__c> rows = new List<PW_Background_Check__c>();
            for (PW_Background_Check__c check : newChecks) {
                rows.add(
                    new PW_Background_Check__c(PW_Contact__c = check.PW_Contact__c, PW_Status__c = STATUS_CONSENT)
                );
            }
            for (PW_Background_Check__c check : toOrder) {
                rows.add(new PW_Background_Check__c(Id = check.Id));
            }
            if (rows.isEmpty()) {
                return;
            }
            Database.upsert(rows, AccessLevel.USER_MODE);
            for (Integer i = 0; i < newChecks.size(); i++) {
                newChecks[i].Id = rows[i].Id;
            }
        }

        private void askForConsent() {
            if (toAsk.isEmpty()) {
                return;
            }
            String link = (PW_PortalAddress.baseUrl() ?? '') + '/#/waivers';
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (PW_Background_Check__c check : toAsk) {
                PW_ProviderRequestResultDto row = PW_ProviderSlotsChecksSystem.requestResult(check.Id, null);
                row.action = 'Consent';
                results.put(check.PW_Contact__c, row);
                PW_TemplatedSendDto consent = send(check.PW_Contact__c, 'PW_Check_Consent_Request', check.Id);
                consent.mergeValues.put('link', link);
                sends.add(consent);
            }
            deliver(sends);
        }
    }

    /** One person's earlier checks: any check still out, and the one waiting on consent for this package. */
    private inherited sharing class ContactChecks {
        private PW_Background_Check__c open;
        private PW_Background_Check__c waiting;

        private void add(PW_Background_Check__c check, String packageName) {
            if (OPEN_STATUSES.contains(check.PW_Status__c)) {
                open = open ?? check;
            }
            if (check.PW_Status__c == STATUS_CONSENT && check.PW_Package_Name__c == packageName) {
                waiting = waiting ?? check;
            }
        }

        // Consent counts only when the waiting check's own Authorization Form was signed within the
        // last 30 days; consent on another check or for another package never does (RT-27).
        private Boolean consented() {
            Datetime given = waiting?.PW_Consent_Given_On__c;
            return waiting?.PW_Consent_Waiver__c != null &&
                given != null &&
                given >= Datetime.now().addDays(-CONSENT_DAYS);
        }

        private PW_ProviderRequestResultDto openResult() {
            return PW_ProviderSlotsChecksSystem.requestResult(open.Id, open.PW_Request_Id__c);
        }

        private PW_Background_Check__c newCheck(Id contactId, String packageName, String adapter) {
            return new PW_Background_Check__c(
                PW_Contact__c = contactId,
                PW_Package_Name__c = packageName,
                PW_Provider__c = adapter,
                PW_Status__c = STATUS_CONSENT
            );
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
            PW_Background_Check__c decided = decision();
            PW_ProviderSlotsGuard.turnOn();
            try {
                Database.update(decided, AccessLevel.USER_MODE);
            } finally {
                PW_ProviderSlotsGuard.turnOff();
            }
            notifyPerson();
            return view(check, waitDays, readablePeople(new List<PW_Background_Check__c>{ check }));
        }

        private PW_Background_Check__c decision() {
            // A notice already waiting is not sent again: the wait does not restart and no email goes out.
            require(review.outcome != OUTCOME_NOTICE || check.PW_Notice_Sent_On__c == null, LABEL_BAD_CHANGE);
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
