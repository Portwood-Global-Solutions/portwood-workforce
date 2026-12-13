/**
 * The Stipends part of the ProviderSlots service: expense claims, payout batches, and payout
 * results.
 *
 * Volunteers claim mileage or costs from the portal; staff approve or reject them, checking the
 * Yearly Stipend Limit; a coordinator gathers approved claims for a period into a payout batch.
 * Portwood never calls out and never stores bank or tax details: building a batch publishes a
 * Provider Request event per payout, and the org's payment tool answers only through
 * `PW_RecordPayoutAction`, bringing back the Correlation ID saved as the Payout's Request ID.
 */
public with sharing class PW_ProviderSlotsStipendsService implements PW_IProviderSlotsStipendsService {
    /** The slot this part fills. */
    public static final String SLOT = 'Stipend';
    /** The most items one call takes. */
    public static final Integer MAX_ITEMS = 200;

    private static final String MILEAGE = 'Mileage';
    private static final Set<String> KINDS = new Set<String>{ MILEAGE, 'Supplies', 'Meals', 'Other' };
    private static final Set<String> RECEIPT_TYPES = new Set<String>{
        'jpg',
        'jpeg',
        'png',
        'gif',
        'heic',
        'webp',
        'pdf'
    };
    /** Base64 of a 3 MB file. */
    private static final Integer MAX_RECEIPT_CHARS = 4194304;
    private static final String SUBMITTED = 'Submitted';
    private static final String APPROVED = 'Approved';
    private static final String PAID = 'Paid';
    private static final String FAILED = 'Failed';
    private static final String PENDING = 'Pending';
    private static final String SENT = 'Sent';
    private static final Set<String> CLAIM_STATUSES = new Set<String>{ SUBMITTED, APPROVED, 'Rejected', PAID };
    private static final Map<String, String> STATUS_BY_OUTCOME = new Map<String, String>{
        APPROVED => APPROVED,
        'Declined' => 'Rejected'
    };
    private static final Map<String, String> TEMPLATE_BY_OUTCOME = new Map<String, String>{
        APPROVED => 'PW_Claim_Approved',
        'Declined' => 'PW_Claim_Rejected'
    };
    private static final Set<String> PAYOUT_STATUSES = new Set<String>{ PENDING, SENT, PAID, FAILED };
    private static final Set<String> OPEN_PAYOUT_STATUSES = new Set<String>{ PENDING, SENT };
    private static final Set<String> FORMULA_STARTS = new Set<String>{ '=', '+', '-', '@', '\t', '\r' };
    private static final Map<Boolean, Integer> ONE_IF = new Map<Boolean, Integer>{ true => 1, false => 0 };
    private static final Map<Boolean, String> ERROR_BY_SAVED = new Map<Boolean, String>{
        true => null,
        false => PW_Exception.LABEL_NOT_AUTHORIZED
    };
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String LABEL_FEATURE_OFF = 'PW_Error_Feature_Off';
    private static final String LABEL_NOT_READY = 'PW_Error_Prv_Slot_Not_Ready';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_NEEDS_NOTE = 'PW_Error_Prv_Needs_Note';
    private static final String LABEL_UNKNOWN = 'PW_Error_Prv_Unknown_Request';
    private static final String LABEL_REPLAYED = 'PW_Error_Prv_Replayed_Result';
    private static final String LOG_SOURCE = 'PW_ProviderSlotsStipendsService';
    private static final PW_ProviderSlotsStipendsSelector SELECTOR = new PW_ProviderSlotsStipendsSelector();

    @TestVisible
    private static PW_Settings__mdt settingsOverride;

    /**
     * The signed-in volunteer claims mileage or an expense. Mileage is paid at the active Per Mile
     * Stipend Rule's rate; other kinds need an amount and a receipt photo.
     * @param identity the resolved portal identity; the claim is always for its Contact
     * @param claim the claim
     * @return the saved claim
     */
    public PW_ExpenseClaimViewDto submitMyExpenseClaim(PW_Identity identity, PW_ExpenseClaimInputDto claim) {
        if (identity?.hasScope(PW_Identity.SCOPE_SELF) != true || identity.contactId == null) {
            throw PW_Exception.notAuthorized('A claim needs a signed-in volunteer');
        }
        require(settings()?.PW_Stipends_Enabled__c == true, LABEL_FEATURE_OFF);
        validateClaim(claim);
        Decimal amount = PW_ProviderSlotsStipendsSystem.claimAmount(claim);
        require(amount != null, PW_Exception.LABEL_VALIDATION);
        PW_Expense_Claim__c saved = PW_ProviderSlotsStipendsSystem.saveClaim(
            new PW_Expense_Claim__c(
                PW_Contact__c = identity.contactId,
                PW_Category__c = claim.kind,
                PW_Spent_On__c = claim.claimDate,
                PW_Amount__c = amount,
                PW_Miles__c = claim.miles,
                PW_Description__c = claim.description,
                PW_Status__c = SUBMITTED
            ),
            claim.receipt
        );
        return claimView(saved);
    }

    /**
     * Claims for staff to review, oldest first. Anyone without Expense Claim access gets an empty
     * list.
     * @param statuses the statuses to keep; empty or null keeps them all
     * @return the claims
     */
    public List<PW_ExpenseClaimViewDto> listExpenseClaims(List<String> statuses) {
        Set<String> asked = new Set<String>(statuses ?? new List<String>());
        require(asked.size() <= MAX_ITEMS, PW_Exception.LABEL_VALIDATION);
        require(CLAIM_STATUSES.containsAll(asked), PW_Exception.LABEL_VALIDATION);
        Set<String> wanted = new Map<Boolean, Set<String>>{ true => CLAIM_STATUSES, false => asked }
            .get(asked.isEmpty());
        List<PW_ExpenseClaimViewDto> views = new List<PW_ExpenseClaimViewDto>();
        if (!Schema.SObjectType.PW_Expense_Claim__c.isAccessible()) {
            return views;
        }
        for (PW_Expense_Claim__c claim : SELECTOR.selectClaimsByStatuses(wanted)) {
            views.add(claimView(claim));
        }
        return views;
    }

    /**
     * Approves or rejects Submitted claims, saving the note as Decision Note. Approving a claim
     * that takes the person past the Yearly Stipend Limit needs a note, or that row fails with
     * PW_Error_Prv_Needs_Note. Each person gets PW_Claim_Approved or PW_Claim_Rejected.
     * @param claimIds the claims, at most 200
     * @param outcome Approved or Declined
     * @param note the note, up to 255 characters
     * @return one outcome per claim, in order
     */
    public List<PW_RecordResultDto> decideExpenseClaims(List<Id> claimIds, String outcome, String note) {
        require(claimIds != null, PW_Exception.LABEL_VALIDATION);
        require(STATUS_BY_OUTCOME.containsKey(outcome), PW_Exception.LABEL_VALIDATION);
        require(claimIds.size() <= MAX_ITEMS, LABEL_TOO_MANY);
        require((note?.length() ?? 0) <= 255, PW_Exception.LABEL_VALIDATION);
        return new Decision(outcome, note).run(claimIds);
    }

    /**
     * Gathers the approved claims in a period that no payout has repaid into one Draft batch with
     * one Pending payout per person, and publishes a payout request for each. A payout that takes
     * the person past the Yearly Stipend Limit for the period's year has Over Yearly Limit checked.
     * @param range the period
     * @return the batch
     */
    public PW_PayoutBatchViewDto buildPayoutBatch(PW_DateRangeDto range) {
        require(range?.startDate != null, PW_Exception.LABEL_VALIDATION);
        require(range.endDate != null, PW_Exception.LABEL_VALIDATION);
        require(range.endDate >= range.startDate, PW_Exception.LABEL_VALIDATION);
        return new Batch(range).run(readyAdapter());
    }

    /**
     * A CSV of a payout batch for the org's accounts payable tool, saved as a file on the batch.
     * It holds the payout number, person, amount, status, yearly limit flag, and Request ID; no
     * bank or tax details.
     * @param batchId the batch
     * @return the file
     */
    public PW_FileLinkDto exportPayoutCsv(Id batchId) {
        require(batchId?.getSObjectType() == PW_Payout_Batch__c.SObjectType, LABEL_NOT_FOUND);
        List<PW_Payout_Batch__c> found = SELECTOR.selectBatchWithPayouts(batchId);
        require(!found.isEmpty(), LABEL_NOT_FOUND);
        List<String> header = new List<String>{
            csvCell(PW_Payout__c.Name.getDescribe().getLabel()),
            csvCell(PW_Payout__c.PW_Contact__c.getDescribe().getLabel()),
            csvCell(PW_Payout__c.PW_Amount__c.getDescribe().getLabel()),
            csvCell(PW_Payout__c.PW_Status__c.getDescribe().getLabel()),
            csvCell(PW_Payout__c.PW_Over_Year_Limit__c.getDescribe().getLabel()),
            csvCell(PW_Payout__c.PW_Request_Id__c.getDescribe().getLabel())
        };
        List<String> lines = new List<String>{ String.join(header, ',') };
        for (PW_Payout__c payout : found[0].PW_Payouts__r) {
            lines.add(
                String.join(
                    new List<String>{
                        csvCell(payout.Name),
                        csvCell(payout.PW_Contact__r?.Name),
                        csvCell(String.valueOf(payout.PW_Amount__c?.setScale(2))),
                        csvCell(payout.PW_Status__c),
                        csvCell(String.valueOf(payout.PW_Over_Year_Limit__c)),
                        csvCell(payout.PW_Request_Id__c)
                    },
                    ','
                )
            );
        }
        String fileName = found[0].Name.replaceAll('[^0-9A-Za-z-]+', '_') + '.csv';
        ContentVersion file = new ContentVersion(
            Title = fileName,
            PathOnClient = fileName,
            VersionData = Blob.valueOf(String.join(lines, '\r\n') + '\r\n'),
            FirstPublishLocationId = batchId
        );
        Database.insert(file, AccessLevel.USER_MODE);
        PW_FileLinkDto link = new PW_FileLinkDto();
        link.contentVersionId = file.Id;
        link.fileName = fileName;
        link.downloadUrl = '/sfc/servlet.shepherd/version/download/' + file.Id;
        return link;
    }

    /**
     * Stores payout results from the org's payment tool. Each result must bring back the
     * Correlation ID Portwood sent; one bad result never stops the others. A Paid result sends
     * PW_Payout_Paid. A batch whose payouts are all paid is Completed.
     * @param results the results, at most 200
     * @return one outcome per result, in order
     */
    public List<PW_RecordResultDto> recordPayoutResults(List<PW_PayoutResultDto> results) {
        List<PW_PayoutResultDto> items = results ?? new List<PW_PayoutResultDto>();
        require(items.size() <= MAX_ITEMS, LABEL_TOO_MANY);
        return new Intake().run(items);
    }

    private static PW_Settings__mdt settings() {
        return settingsOverride ?? PW_Settings__mdt.getInstance('Default');
    }

    private static Decimal yearlyLimit() {
        return settings()?.PW_Stipend_Year_Limit__c;
    }

    private static void require(Boolean condition, String labelKey) {
        if (!condition) {
            throw PW_Exception.validation(labelKey, 'Refused: ' + labelKey);
        }
    }

    // Every check must hold. Mileage needs miles; other kinds need an amount and a receipt photo.
    private static void validateClaim(PW_ExpenseClaimInputDto claim) {
        Boolean mileage = claim?.kind == MILEAGE;
        PW_FileInputDto receipt = claim?.receipt ?? new PW_FileInputDto();
        String fileName = receipt.fileName ?? 'none.jpg';
        Integer size = receipt.fileBase64?.length() ?? 1;
        List<Boolean> checks = new List<Boolean>{
            KINDS.contains(claim?.kind),
            (claim?.claimDate ?? Date.today().addDays(1)) <= Date.today(),
            (claim?.amount ?? 0) >= 0,
            (claim?.miles ?? 0) >= 0,
            (claim?.miles ?? 0) < 1000000,
            (claim?.description?.length() ?? 0) <= 255,
            mileage || claim?.amount != null,
            mileage || claim?.receipt != null,
            !mileage || (claim?.miles ?? 0) > 0,
            fileName.length() <= 255,
            RECEIPT_TYPES.contains(fileName.substringAfterLast('.').toLowerCase()),
            size > 0,
            size <= MAX_RECEIPT_CHARS
        };
        require(!checks.contains(false), PW_Exception.LABEL_VALIDATION);
    }

    private static PW_ExpenseClaimViewDto claimView(PW_Expense_Claim__c claim) {
        PW_ExpenseClaimViewDto view = new PW_ExpenseClaimViewDto();
        view.claimId = claim.Id;
        view.contactName = claim.PW_Contact__r?.Name;
        view.kind = claim.PW_Category__c;
        view.claimDate = claim.PW_Spent_On__c;
        view.amount = claim.PW_Amount__c;
        view.status = claim.PW_Status__c;
        return view;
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

    // Quotes a CSV cell, and keeps a spreadsheet from reading it as a formula.
    private static String csvCell(String value) {
        String text = value ?? '';
        String guard = new Map<Boolean, String>{ true => '\'', false => '' }.get(FORMULA_STARTS.contains(text.left(1)));
        return '"' + (guard + text).replace('"', '""') + '"';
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
        try {
            PW_MessagingServices.sends().sendTemplated(sends);
        } catch (Exception error) {
            // The changes are already stored; an email that fails must not undo them.
            PW_ErrorLog.log(LOG_SOURCE, error);
        }
    }

    // Marks the rows whose save failed, and returns the indexes that saved.
    private static List<Integer> keep(List<PW_RecordResultDto> rows, List<Database.SaveResult> saved) {
        List<Integer> kept = new List<Integer>();
        for (Integer i = 0; i < saved.size(); i++) {
            rows[i].success = saved[i].isSuccess();
            rows[i].errorKey = ERROR_BY_SAVED.get(saved[i].isSuccess());
            kept.addAll(
                new Map<Boolean, List<Integer>>{ true => new List<Integer>{ i }, false => new List<Integer>() }
                    .get(saved[i].isSuccess())
            );
        }
        return kept;
    }

    private static PW_RecordResultDto outcomeRow(Id recordId, String errorKey) {
        PW_RecordResultDto row = new PW_RecordResultDto();
        row.recordId = recordId;
        row.success = errorKey == null;
        row.errorKey = errorKey;
        return row;
    }

    /** One call to decideExpenseClaims. */
    private inherited sharing class Decision {
        private final String outcome;
        private final String note;
        private final Boolean approving;
        private final Map<Id, PW_Expense_Claim__c> byId = new Map<Id, PW_Expense_Claim__c>();
        private final Map<Id, Decimal> yearToDate = new Map<Id, Decimal>();
        private final List<PW_RecordResultDto> outcomes = new List<PW_RecordResultDto>();
        private final List<PW_Expense_Claim__c> changes = new List<PW_Expense_Claim__c>();
        private final List<PW_RecordResultDto> changeRows = new List<PW_RecordResultDto>();

        private Decision(String outcome, String note) {
            this.outcome = outcome;
            this.note = note;
            this.approving = outcome == APPROVED;
        }

        private List<PW_RecordResultDto> run(List<Id> claimIds) {
            Set<Id> wanted = new Set<Id>(claimIds);
            byId.putAll(SELECTOR.selectClaimsByIds(wanted));
            yearToDate.putAll(SELECTOR.selectYearToDateForClaims(wanted, Date.today().year()));
            for (Id claimId : claimIds) {
                judge(byId.get(claimId));
            }
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (Integer i : keep(changeRows, Database.update(changes, false, AccessLevel.USER_MODE))) {
                PW_Expense_Claim__c claim = byId.get(changes[i].Id);
                PW_TemplatedSendDto message = send(claim.PW_Contact__c, TEMPLATE_BY_OUTCOME.get(outcome), claim.Id);
                message.mergeValues.put('amount', String.valueOf(claim.PW_Amount__c?.setScale(2)));
                message.mergeValues.put('reason', note ?? '');
                sends.add(message);
            }
            deliver(sends);
            return outcomes;
        }

        private void judge(PW_Expense_Claim__c claim) {
            String errorKey = new Map<Boolean, String>{ true => LABEL_NOT_FOUND, false => null }.get(claim == null);
            errorKey = errorKey ?? notOpen(claim) ?? needsNote(claim);
            PW_RecordResultDto row = outcomeRow(claim?.Id, errorKey);
            outcomes.add(row);
            if (row.success) {
                PW_Expense_Claim__c change = new PW_Expense_Claim__c(
                    Id = claim.Id,
                    PW_Status__c = STATUS_BY_OUTCOME.get(outcome),
                    PW_Decision_Note__c = note ?? claim.PW_Decision_Note__c
                );
                change.PW_Approved_By__c = new Map<Boolean, Id>{ true => UserInfo.getUserId(), false => null }
                    .get(approving);
                changes.add(change);
                changeRows.add(row);
            }
        }

        private String notOpen(PW_Expense_Claim__c claim) {
            return new Map<Boolean, String>{ true => null, false => PW_Exception.LABEL_VALIDATION }
                .get(claim.PW_Status__c == SUBMITTED);
        }

        private String needsNote(PW_Expense_Claim__c claim) {
            Decimal added = new Map<Boolean, Decimal>{ true => claim.PW_Amount__c ?? 0, false => 0 }.get(approving);
            Decimal running = (yearToDate.get(claim.PW_Contact__c) ?? 0) + added;
            Decimal cap = new Map<Boolean, Decimal>{ true => yearlyLimit(), false => null }.get(String.isBlank(note));
            yearToDate.put(claim.PW_Contact__c, running);
            return new Map<Boolean, String>{ true => LABEL_NEEDS_NOTE, false => null }.get(running > (cap ?? running));
        }
    }

    /** One call to buildPayoutBatch. */
    private inherited sharing class Batch {
        private final PW_DateRangeDto range;

        private Batch(PW_DateRangeDto range) {
            this.range = range;
        }

        private PW_PayoutBatchViewDto run(String adapter) {
            List<PW_Expense_Claim__c> claims = SELECTOR.selectApprovedClaims(range.startDate, range.endDate);
            Map<Id, Decimal> owed = new Map<Id, Decimal>();
            for (PW_Expense_Claim__c claim : claims) {
                owed.put(claim.PW_Contact__c, (owed.get(claim.PW_Contact__c) ?? 0) + (claim.PW_Amount__c ?? 0));
            }
            Map<Id, Decimal> yearToDate = SELECTOR.selectYearToDate(owed.keySet(), range.endDate.year());
            PW_Payout_Batch__c batch = new PW_Payout_Batch__c(
                Name = String.valueOf(range.startDate) + ' - ' + String.valueOf(range.endDate),
                PW_Period_Start__c = range.startDate,
                PW_Period_End__c = range.endDate,
                PW_Status__c = 'Draft',
                PW_Provider__c = adapter
            );
            Database.insert(batch, AccessLevel.USER_MODE);
            Map<Id, PW_Payout__c> byContact = new Map<Id, PW_Payout__c>();
            PW_PayoutBatchViewDto view = view(batch, owed.size());
            for (Id contactId : owed.keySet()) {
                Decimal total = (yearToDate.get(contactId) ?? 0) + owed.get(contactId);
                Boolean over = total > (yearlyLimit() ?? total);
                view.total += owed.get(contactId);
                view.overYearLimit += ONE_IF.get(over);
                byContact.put(
                    contactId,
                    new PW_Payout__c(
                        PW_Payout_Batch__c = batch.Id,
                        PW_Contact__c = contactId,
                        PW_Amount__c = owed.get(contactId),
                        PW_Status__c = PENDING,
                        PW_Request_Id__c = EncodingUtil.convertToHex(Crypto.generateAesKey(128)),
                        PW_Over_Year_Limit__c = over
                    )
                );
            }
            PW_ProviderSlotsStipendsSystem.insertPayouts(byContact.values());
            for (PW_Expense_Claim__c claim : claims) {
                claim.PW_Payout__c = byContact.get(claim.PW_Contact__c).Id;
            }
            Database.update(claims, AccessLevel.USER_MODE);
            publish(byContact.values(), adapter);
            return view;
        }

        private void publish(List<PW_Payout__c> payouts, String adapter) {
            List<PW_Provider_Request__e> events = new List<PW_Provider_Request__e>();
            for (PW_Payout__c payout : payouts) {
                events.add(
                    new PW_Provider_Request__e(
                        PW_Slot__c = SLOT,
                        PW_Adapter_Name__c = adapter,
                        PW_Action__c = 'Payout',
                        PW_Record_Id__c = payout.Id,
                        PW_Correlation_Id__c = payout.PW_Request_Id__c,
                        PW_Payload_Json__c = JSON.serialize(new Map<String, Object>{ 'amount' => payout.PW_Amount__c })
                    )
                );
            }
            EventBus.publish(events);
        }

        private PW_PayoutBatchViewDto view(PW_Payout_Batch__c batch, Integer payouts) {
            PW_PayoutBatchViewDto view = new PW_PayoutBatchViewDto();
            view.batchId = batch.Id;
            view.range = range;
            view.payouts = payouts;
            view.total = 0;
            view.overYearLimit = 0;
            view.status = batch.PW_Status__c;
            return view;
        }
    }

    /** One call to recordPayoutResults. */
    private inherited sharing class Intake {
        private final Map<String, PW_Payout__c> byKey = new Map<String, PW_Payout__c>();
        private final Set<String> used = new Set<String>();
        private final List<PW_RecordResultDto> outcomes = new List<PW_RecordResultDto>();
        private final List<PW_Payout__c> changes = new List<PW_Payout__c>();
        private final List<PW_RecordResultDto> changeRows = new List<PW_RecordResultDto>();
        private final List<PW_Payout__c> matched = new List<PW_Payout__c>();

        private List<PW_RecordResultDto> run(List<PW_PayoutResultDto> items) {
            Set<String> keys = new Set<String>();
            for (PW_PayoutResultDto item : items) {
                keys.add(item?.requestKey);
            }
            for (PW_Payout__c payout : SELECTOR.selectPayoutsByRequestIds(keys)) {
                byKey.put(payout.PW_Request_Id__c, payout);
            }
            for (PW_PayoutResultDto item : items) {
                judge(item);
            }
            Set<Id> batchIds = new Set<Id>();
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (Integer i : keep(changeRows, Database.update(changes, false, AccessLevel.USER_MODE))) {
                PW_Payout__c payout = matched[i];
                batchIds.add(payout.PW_Payout_Batch__c);
                PW_TemplatedSendDto message = send(payout.PW_Contact__c, 'PW_Payout_Paid', payout.Id);
                message.mergeValues.put('amount', String.valueOf(payout.PW_Amount__c?.setScale(2)));
                sends.addAll(
                    new Map<Boolean, List<PW_TemplatedSendDto>>{
                            true => new List<PW_TemplatedSendDto>{ message },
                            false => new List<PW_TemplatedSendDto>()
                        }
                        .get(changes[i].PW_Status__c == PAID)
                );
            }
            Database.update(batchUpdates(batchIds), false, AccessLevel.USER_MODE);
            deliver(sends);
            return outcomes;
        }

        private void judge(PW_PayoutResultDto item) {
            PW_Payout__c payout = byKey.get(item?.requestKey);
            String errorKey = unknown(item, payout) ?? invalid(item) ?? replayed(item, payout);
            PW_RecordResultDto row = outcomeRow(payout?.Id, errorKey);
            outcomes.add(row);
            if (row.success) {
                used.add(item.requestKey);
                PW_Payout__c change = new PW_Payout__c(
                    Id = payout.Id,
                    PW_Status__c = item.status,
                    PW_Provider_Ref__c = item.providerReference ?? payout.PW_Provider_Ref__c
                );
                change.PW_Paid_On__c = new Map<Boolean, Date>{ true => Date.today(), false => null }
                    .get(item.status == PAID);
                changes.add(change);
                matched.add(payout);
                changeRows.add(row);
            }
        }

        private String unknown(PW_PayoutResultDto item, PW_Payout__c payout) {
            Boolean known = payout != null && (item.payoutId ?? payout.Id) == payout.Id;
            return new Map<Boolean, String>{ true => null, false => LABEL_UNKNOWN }.get(known);
        }

        private String invalid(PW_PayoutResultDto item) {
            Boolean valid = PAYOUT_STATUSES.contains(item.status) && (item.providerReference?.length() ?? 0) <= 255;
            return new Map<Boolean, String>{ true => null, false => PW_Exception.LABEL_VALIDATION }.get(valid);
        }

        private String replayed(PW_PayoutResultDto item, PW_Payout__c payout) {
            Boolean open = OPEN_PAYOUT_STATUSES.contains(payout.PW_Status__c) && !used.contains(item.requestKey);
            return new Map<Boolean, String>{ true => null, false => LABEL_REPLAYED }.get(open);
        }

        // A batch is Sent while any payout is open, Failed when none is open but one failed, and
        // Completed when every payout is paid.
        private List<PW_Payout_Batch__c> batchUpdates(Set<Id> batchIds) {
            Map<Id, Set<String>> statusesByBatch = new Map<Id, Set<String>>();
            for (PW_Payout__c payout : SELECTOR.selectPayoutStatuses(batchIds)) {
                Set<String> statuses = statusesByBatch.get(payout.PW_Payout_Batch__c) ?? new Set<String>();
                statuses.add(payout.PW_Status__c);
                statusesByBatch.put(payout.PW_Payout_Batch__c, statuses);
            }
            List<PW_Payout_Batch__c> batches = new List<PW_Payout_Batch__c>();
            for (Id batchId : statusesByBatch.keySet()) {
                Set<String> statuses = statusesByBatch.get(batchId);
                Set<String> open = new Set<String>(statuses);
                open.retainAll(OPEN_PAYOUT_STATUSES);
                String settled = new Map<Boolean, String>{ true => FAILED, false => 'Completed' }
                    .get(statuses.contains(FAILED));
                batches.add(
                    new PW_Payout_Batch__c(
                        Id = batchId,
                        PW_Status__c = new Map<Boolean, String>{ true => settled, false => SENT }.get(open.isEmpty())
                    )
                );
            }
            return batches;
        }
    }
}
