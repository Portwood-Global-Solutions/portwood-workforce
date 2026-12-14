/**
 * The Stipends part of the ProviderSlots service: expense claims, payout batches, and payout
 * results.
 *
 * Volunteers claim mileage or costs from the portal; staff approve or reject them, checking the
 * Yearly Stipend Limit; a coordinator gathers approved claims for a period into a payout batch.
 * A32: Portwood prices every mileage claim, checks each receipt by its first bytes, rate limits
 * claims, and saves claims through `PW_ProviderSlotsStipendsSystem` with PW_ProviderSlotsGuard on.
 * Portwood never calls out and never stores bank or tax details: building a batch publishes a
 * Provider Request event per payout through `PW_ProviderSlotsStipendsSystem`, and the org's payment
 * tool answers only through `PW_RecordPayoutAction`, as a user holding the `PW_Provider_Intake`
 * custom permission, bringing back the Correlation ID saved as the Payout's Request ID.
 */
public with sharing class PW_ProviderSlotsStipendsService implements PW_IProviderSlotsStipendsService {
    /** The slot this part fills. */
    public static final String SLOT = 'Stipend';
    /** The most items one call takes. */
    public static final Integer MAX_ITEMS = 200;
    /** The custom permission an adapter's user needs to store results. */
    public static final String INTAKE_PERMISSION = 'PW_Provider_Intake';

    private static final String MILEAGE = 'Mileage';
    private static final Set<String> KINDS = new Set<String>{ MILEAGE, 'Supplies', 'Meals', 'Other' };
    /** A receipt's file type by its first bytes, in hex: JPEG, PNG, and PDF. */
    private static final Map<String, String> TYPE_BY_START = new Map<String, String>{
        'ffd8ff' => 'jpg',
        '89504e470d0a1a0a' => 'png',
        '25504446' => 'pdf'
    };
    /** HEIC: bytes 4 to 11 are "ftyp" and a HEIF brand. */
    private static final Set<String> HEIC_BRANDS = new Set<String>{
        '6674797068656963',
        '6674797068656978',
        '6674797068657663',
        '6674797068657678',
        '667479706d696631',
        '667479706d736631'
    };
    /** Base64 of a 2 MB file. */
    private static final Integer MAX_RECEIPT_CHARS = 2796204;
    /** The most miles one claim may have, and the least. */
    public static final Decimal MAX_MILES = 500;
    private static final Decimal MIN_MILES = 0.1;
    /** The most another kind of claim may be, with a receipt, and the least. */
    public static final Decimal MAX_AMOUNT = 1000;
    private static final Decimal MIN_AMOUNT = 0.01;
    /** At most this many claims per person a day. */
    public static final Integer CLAIMS_PER_PERSON_A_DAY = 10;
    /** At most this many claims per network address an hour. */
    public static final Integer CLAIMS_PER_NETWORK_AN_HOUR = 30;
    private static final Integer DAY_SECONDS = 86400;
    /** The rate limit subjects: the person, and the network address. */
    @TestVisible
    private static final String PERSON_KEY = 'expense-claim:contact:';
    @TestVisible
    private static final String NETWORK_KEY = 'expense-claim:ip:';
    private static final Integer HOUR_SECONDS = 3600;
    private static final String SUBMITTED = 'Submitted';
    private static final String APPROVED = 'Approved';
    private static final String PENDING = 'Pending';
    private static final Set<String> CLAIM_STATUSES = new Set<String>{ SUBMITTED, APPROVED, 'Rejected', 'Paid' };
    private static final Map<String, String> STATUS_BY_OUTCOME = new Map<String, String>{
        APPROVED => APPROVED,
        'Declined' => 'Rejected'
    };
    private static final Map<String, String> TEMPLATE_BY_OUTCOME = new Map<String, String>{
        APPROVED => 'PW_Claim_Approved',
        'Declined' => 'PW_Claim_Rejected'
    };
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
    private static final String LOG_SOURCE = 'PW_ProviderSlotsStipendsService';
    private static final PW_ProviderSlotsStipendsSelector SELECTOR = new PW_ProviderSlotsStipendsSelector();

    @TestVisible
    private static PW_Settings__mdt settingsOverride;

    /**
     * The signed-in volunteer claims mileage or an expense. Mileage is always miles times the rate of
     * the Per Mile rule in effect on the claim's date (the assignment's program's rule first, else the
     * newest active one); an amount sent with it is ignored. Other kinds need an amount and a receipt
     * that is a JPEG, PNG, HEIC, or PDF by its first bytes. A named assignment must be the volunteer's
     * own. At most 10 claims per person a day and 30 per network address an hour, counted before
     * anything is saved.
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
        String extension = receiptType(claim.receipt);
        require(claim.receipt == null || extension != null, PW_Exception.LABEL_VALIDATION);
        countClaim(identity.contactId);
        Decimal amount = PW_ProviderSlotsStipendsSystem.claimAmount(claim, identity.contactId);
        PW_Expense_Claim__c saved = PW_ProviderSlotsStipendsSystem.saveClaim(
            new PW_Expense_Claim__c(
                PW_Contact__c = identity.contactId,
                PW_Category__c = claim.kind,
                PW_Spent_On__c = claim.claimDate,
                PW_Amount__c = amount,
                PW_Miles__c = new Map<Boolean, Decimal>{ true => claim.miles, false => null }
                    .get(claim.kind == MILEAGE),
                PW_Description__c = claim.description,
                PW_Booking__c = claim.assignmentId,
                PW_Status__c = SUBMITTED
            ),
            claim.receipt,
            extension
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
     * PW_Error_Prv_Needs_Note; a rejection never needs one. The total, for the calendar year of each
     * claim's Date, is the person's Sent and Paid payouts, every Approved claim not yet in a payout,
     * and the claims approved in this call. Each person gets PW_Claim_Approved or PW_Claim_Rejected.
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
     * Gathers the approved claims in a period that no payout has repaid, and the Per Hour and Per
     * Shift stipends earned on attended shifts with approved hours in the period, into one Draft
     * batch with one Pending payout per person, and publishes a payout request for each. Each shift
     * is paid by the rule for its role, else the rule for its program, in effect on the shift's day;
     * a shift on a day an earlier batch already covers is not paid again. A payout that takes the
     * person past the Yearly Stipend Limit for the period's year has Over Yearly Limit checked.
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
     * Stores payout results from the org's payment tool. Only a holder of the `PW_Provider_Intake`
     * custom permission may call it. Each result must bring back the Correlation ID of an open
     * Payout and move it to an allowed next status; one bad result never stops the others. A Paid
     * result sends PW_Payout_Paid. A batch whose payouts are all paid is Completed.
     * @param results the results, at most 200
     * @return one outcome per result, in order
     */
    public List<PW_RecordResultDto> recordPayoutResults(List<PW_PayoutResultDto> results) {
        require(FeatureManagement.checkPermission(INTAKE_PERMISSION), PW_Exception.LABEL_NOT_AUTHORIZED);
        List<PW_PayoutResultDto> items = results ?? new List<PW_PayoutResultDto>();
        require(items.size() <= MAX_ITEMS, LABEL_TOO_MANY);
        PW_ProviderSlotsStipendsSystem.Recorded recorded = PW_ProviderSlotsStipendsSystem.recordResults(items);
        if (!recorded.sends.isEmpty()) {
            deliver(recorded.sends);
        }
        return recorded.outcomes;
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

    // Every check must hold. The date runs from January 1 of last year to today. Mileage needs 0.1
    // to 500 miles; other kinds need 0.01 to 1,000 and a receipt.
    private static void validateClaim(PW_ExpenseClaimInputDto claim) {
        Boolean mileage = claim?.kind == MILEAGE;
        Date day = claim?.claimDate ?? Date.today().addDays(1);
        Decimal miles = claim?.miles ?? 0;
        Decimal amount = claim?.amount ?? 0;
        Integer size = claim?.receipt?.fileBase64?.length() ?? 1;
        List<Boolean> checks = new List<Boolean>{
            KINDS.contains(claim?.kind),
            day <= Date.today(),
            day >= Date.newInstance(Date.today().year() - 1, 1, 1),
            (claim?.description?.length() ?? 0) <= 255,
            !mileage || (miles >= MIN_MILES && miles <= MAX_MILES),
            mileage || (amount >= MIN_AMOUNT && amount <= MAX_AMOUNT),
            mileage || claim?.receipt != null,
            size > 0,
            size <= MAX_RECEIPT_CHARS
        };
        require(!checks.contains(false), PW_Exception.LABEL_VALIDATION);
    }

    // A receipt's file type by its first bytes, never its name; null when it is not an image or a PDF.
    private static String receiptType(PW_FileInputDto receipt) {
        String start = '';
        try {
            start = EncodingUtil.convertToHex(EncodingUtil.base64Decode(receipt?.fileBase64?.left(16) ?? ''));
        } catch (Exception notBase64) {
            return null;
        }
        // The JPEG, PDF, and PNG signatures are 3, 4, and 8 bytes long.
        return TYPE_BY_START.get(start.left(6)) ?? TYPE_BY_START.get(start.left(8)) ??
            TYPE_BY_START.get(start.left(16)) ??
            new Map<Boolean, String>{ true => 'heic', false => null }.get(HEIC_BRANDS.contains(start.mid(8, 16)));
    }

    // Counts the claim against the person's daily and the network's hourly limit, before anything
    // is saved; past either, the claim is refused.
    private static void countClaim(Id contactId) {
        Map<String, Boolean> allowed = PW_RateLimiter.tryAcquire(
            new List<PW_RateLimiter.Rule>{
                new PW_RateLimiter.Rule(PERSON_KEY + contactId, CLAIMS_PER_PERSON_A_DAY, DAY_SECONDS),
                new PW_RateLimiter.Rule(
                    NETWORK_KEY + PW_SourceNetwork.subject(null),
                    CLAIMS_PER_NETWORK_AN_HOUR,
                    HOUR_SECONDS
                )
            }
        );
        if (allowed.values().contains(false)) {
            throw PW_Exception.rateLimited('Too many expense claims');
        }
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
        private final Map<String, Decimal> yearToDate = new Map<String, Decimal>();
        private final List<PW_RecordResultDto> outcomes = new List<PW_RecordResultDto>();
        private final List<PW_Expense_Claim__c> changes = new List<PW_Expense_Claim__c>();
        private final List<PW_RecordResultDto> changeRows = new List<PW_RecordResultDto>();

        private Decision(String outcome, String note) {
            this.outcome = outcome;
            this.note = note;
            this.approving = outcome == APPROVED;
        }

        private List<PW_RecordResultDto> run(List<Id> claimIds) {
            byId.putAll(SELECTOR.selectClaimsByIds(new Set<Id>(claimIds)));
            if (approving) {
                yearToDate.putAll(SELECTOR.selectYearTotals(byId.values()));
            }
            for (Id claimId : claimIds) {
                judge(byId.get(claimId));
            }
            Id approverId = new Map<Boolean, Id>{ true => UserInfo.getUserId(), false => null }.get(approving);
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (Integer i : keep(changeRows, PW_ProviderSlotsStipendsSystem.decide(changes, approverId))) {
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
                changes.add(
                    new PW_Expense_Claim__c(
                        Id = claim.Id,
                        PW_Status__c = STATUS_BY_OUTCOME.get(outcome),
                        PW_Decision_Note__c = note ?? claim.PW_Decision_Note__c
                    )
                );
                changeRows.add(row);
            }
        }

        private String notOpen(PW_Expense_Claim__c claim) {
            return new Map<Boolean, String>{ true => null, false => PW_Exception.LABEL_VALIDATION }
                .get(claim.PW_Status__c == SUBMITTED);
        }

        // Only an approval can need a note. A refused approval does not count toward the total.
        private String needsNote(PW_Expense_Claim__c claim) {
            if (!approving) {
                return null;
            }
            String key = PW_ProviderSlotsStipendsSelector.yearKey(claim.PW_Contact__c, claim.PW_Spent_On__c);
            Decimal running = (yearToDate.get(key) ?? 0) + (claim.PW_Amount__c ?? 0);
            Decimal cap = new Map<Boolean, Decimal>{ true => yearlyLimit(), false => null }.get(String.isBlank(note));
            Boolean over = running > (cap ?? running);
            if (!over) {
                yearToDate.put(key, running);
            }
            return new Map<Boolean, String>{ true => LABEL_NEEDS_NOTE, false => null }.get(over);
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
            ShiftPay shiftPay = new ShiftPay(range);
            Map<Id, Decimal> owed = shiftPay.owed.clone();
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
                        PW_Hours__c = shiftPay.hours.get(contactId),
                        PW_Status__c = PENDING,
                        PW_Over_Year_Limit__c = over
                    )
                );
            }
            PW_ProviderSlotsStipendsSystem.payOut(byContact.values(), adapter);
            for (PW_Expense_Claim__c claim : claims) {
                claim.PW_Payout__c = byContact.get(claim.PW_Contact__c).Id;
            }
            PW_ProviderSlotsStipendsSystem.linkClaims(claims);
            return view;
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

    /** Per Hour and Per Shift stipends for a period, from approved hours on attended shifts (D4). */
    private inherited sharing class ShiftPay {
        private final Map<Id, Decimal> owed = new Map<Id, Decimal>();
        private final Map<Id, Decimal> hours = new Map<Id, Decimal>();

        private ShiftPay(PW_DateRangeDto range) {
            List<PW_Assignment__c> shifts = SELECTOR.selectPaidShifts(range.startDate, range.endDate);
            List<PW_Stipend_Rule__c> rules = shifts.isEmpty()
                ? new List<PW_Stipend_Rule__c>()
                : SELECTOR.selectShiftRules(range.startDate, range.endDate);
            if (rules.isEmpty()) {
                return;
            }
            List<PW_Payout_Batch__c> earlier = SELECTOR.selectOverlappingBatches(range.startDate, range.endDate);
            for (PW_Assignment__c shift : shifts) {
                Date day = shift.PW_Shift__r.PW_Start__c.date();
                PW_Stipend_Rule__c rule = ruleFor(shift, day, rules);
                if (rule != null && !coveredBefore(day, earlier)) {
                    add(shift, rule);
                }
            }
        }

        // The newest rule for the shift's role in effect that day, else the newest for its program.
        private PW_Stipend_Rule__c ruleFor(PW_Assignment__c shift, Date day, List<PW_Stipend_Rule__c> rules) {
            Id roleId = shift.PW_Shift__r.PW_Role__c;
            Id programId = shift.PW_Shift__r.PW_Role__r?.PW_Program__c;
            PW_Stipend_Rule__c byProgram;
            for (PW_Stipend_Rule__c rule : rules) {
                Boolean inEffect = (rule.PW_Effective_From__c ?? day) <= day && (rule.PW_Effective_To__c ?? day) >= day;
                if (inEffect && rule.PW_Role__c != null && rule.PW_Role__c == roleId) {
                    return rule;
                }
                if (inEffect && byProgram == null && rule.PW_Role__c == null && rule.PW_Program__c == programId) {
                    byProgram = rule;
                }
            }
            return byProgram;
        }

        private Boolean coveredBefore(Date day, List<PW_Payout_Batch__c> earlier) {
            for (PW_Payout_Batch__c batch : earlier) {
                if (batch.PW_Period_Start__c <= day && batch.PW_Period_End__c >= day) {
                    return true;
                }
            }
            return false;
        }

        // A Per Hour rule pays the shift's approved hours; a Per Shift rule pays the shift once.
        private void add(PW_Assignment__c shift, PW_Stipend_Rule__c rule) {
            Id contactId = shift.PW_Contact__c;
            Decimal amount = rule.PW_Rate__c ?? 0;
            if (rule.PW_Rate_Type__c == 'Per Hour') {
                Decimal worked = shift.PW_Hours__c ?? 0;
                amount = (amount * worked).setScale(2, RoundingMode.HALF_UP);
                hours.put(contactId, (hours.get(contactId) ?? 0) + worked);
            }
            if (amount > 0) {
                owed.put(contactId, (owed.get(contactId) ?? 0) + amount);
            }
        }
    }
}
