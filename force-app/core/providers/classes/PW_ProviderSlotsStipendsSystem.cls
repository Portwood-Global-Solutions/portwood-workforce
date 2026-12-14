/**
 * The reads and writes of the Stipends part that no signed-in person may do in user mode: a
 * volunteer's own expense claim from the portal, the fields of a claim no person sets (Amount, the
 * receipt, Approved By, and Payout), the Payouts and their Provider Requests, and the payout
 * results an adapter sends back.
 *
 * A32 (RT-19, RT-22, RT-23, RT-26): a claim's Status, Person, and Date change only with
 * PW_ProviderSlotsGuard on, which the trigger PW_ExpenseClaimGuard checks with `EXPENSE_CLAIM`; the
 * portal has Read only on claims, so a portal login can neither approve nor re-price its own claim.
 * A mileage claim is always priced here, at the Per Mile rule in effect on its date.
 *
 * Why without sharing and system mode: a volunteer signed in by magic link is the site guest user,
 * which has no object access at all, so the claim, its receipt file, the assignment it names, and
 * the mileage rate are read and written here. Every claim is saved for the Contact of the resolved
 * identity, which the service passes in; an assignment Id from the client is used only after this
 * class has checked that the assignment is that Contact's own. Payout Request ID and Over Yearly
 * Limit are read-only for every permission set (systemManaged in the score), so staff cannot forge a
 * Correlation ID or clear the yearly limit flag.
 *
 * A32 (RT-20, RT-24): Payout Batches and Payouts are Read only for every permission set, so a person
 * can neither mark a paid batch Failed nor delete it to have the period paid again. The service
 * saves a batch, its Payouts, and their links to claims and Assignments here only for a holder of
 * the `PW_Manage_Payouts` custom permission; the batch's unique Covered Period refuses a second
 * build of a period. Nothing is sent when a batch is built: approving it saves one Outgoing Provider
 * Request per Payout through `PW_ProviderRequestOutbox`, which the outbox's change-event trigger
 * sends, so no person publishes the event. Results come in as the user the adapter runs as, who
 * holds no Payout access: the service lets only a holder of the `PW_Provider_Intake` custom
 * permission reach `recordResults`, and a result is stored only when its Correlation ID matches an
 * open Payout and its status is an allowed next step. A failed Payout frees its claims and
 * Assignments, so the next batch pays them.
 */
public without sharing class PW_ProviderSlotsStipendsSystem {
    /** Expense Claims: Status, Person, and Date change only through Portwood; a new claim starts Submitted. */
    public static final PW_ProviderSlotsGuard.Rule EXPENSE_CLAIM = new PW_ProviderSlotsGuard.Rule(
        new List<SObjectField>{
            PW_Expense_Claim__c.PW_Status__c,
            PW_Expense_Claim__c.PW_Contact__c,
            PW_Expense_Claim__c.PW_Spent_On__c
        },
        PW_Expense_Claim__c.PW_Status__c,
        'Submitted'
    );
    private static final String RECEIPT_TITLE = 'Receipt ';
    private static final String LABEL_NO_MILEAGE_RULE = 'PW_Error_Prv_No_Mileage_Rule';
    private static final String PER_MILE = 'Per Mile';
    private static final String SLOT = 'Stipend';
    private static final String SEND = 'Send';
    private static final String PENDING = 'Pending';
    private static final String SENT = 'Sent';
    private static final String PAID = 'Paid';
    private static final String FAILED = 'Failed';
    private static final Set<String> OPEN_STATUSES = new Set<String>{ PENDING, SENT };
    /** The statuses an open Payout may move to. */
    private static final Map<String, Set<String>> NEXT_BY_STATUS = new Map<String, Set<String>>{
        PENDING => new Set<String>{ SENT, PAID, FAILED },
        SENT => new Set<String>{ PAID, FAILED }
    };
    private static final Map<Boolean, String> UNKNOWN_IF_FALSE = new Map<Boolean, String>{
        true => null,
        false => 'PW_Error_Prv_Unknown_Request'
    };
    private static final Map<Boolean, String> REPLAYED_IF_FALSE = new Map<Boolean, String>{
        true => null,
        false => 'PW_Error_Prv_Replayed_Result'
    };
    private static final Map<Boolean, String> INVALID_IF_FALSE = new Map<Boolean, String>{
        true => null,
        false => PW_Exception.LABEL_VALIDATION
    };
    private static final String LABEL_BAD_CHANGE = 'PW_Error_Prv_Bad_Status_Change';
    private static final String LABEL_PERIOD_TAKEN = 'PW_Error_Prv_Period_Taken';

    /**
     * What a claim is worth. A mileage claim is always miles times the rate of the Per Mile rule in
     * effect on the claim's date, the rule for the assignment's program first, else the newest
     * active one; any amount sent with it is ignored. Other claims are worth the amount given. A
     * claim that names an assignment must name one of the claimant's own.
     * @param claim the claim, already checked by the caller
     * @param contactId the claimant, from the resolved identity
     * @return the amount
     */
    public static Decimal claimAmount(PW_ExpenseClaimInputDto claim, Id contactId) {
        PW_Assignment__c assignment = ownAssignment(claim.assignmentId, contactId);
        if (claim.kind != 'Mileage') {
            return claim.amount;
        }
        return (mileageRate(claim.claimDate, assignment) * claim.miles).setScale(2);
    }

    // The claimant's own assignment, or null when the claim names none; any other Id is refused.
    private static PW_Assignment__c ownAssignment(Id assignmentId, Id contactId) {
        if (assignmentId == null) {
            return null;
        }
        List<PW_Assignment__c> found = new List<PW_Assignment__c>();
        if (assignmentId.getSObjectType() == PW_Assignment__c.SObjectType) {
            found = [
                SELECT Id, PW_Shift__r.PW_Role__c, PW_Shift__r.PW_Role__r.PW_Program__c
                FROM PW_Assignment__c
                WHERE Id = :assignmentId AND PW_Contact__c = :contactId
                WITH SYSTEM_MODE
                LIMIT 1
            ];
        }
        if (found.isEmpty()) {
            throw PW_Exception.validation('PW_Error_Not_Found', 'No such assignment for the claimant');
        }
        return found[0];
    }

    // The rate of the Per Mile rule in effect on a day that fits the assignment best: a rule for its
    // role, then for its program, then for every program; among equals, the newest. Without an
    // assignment, a rule for every program comes first. With no rule in effect, the claim is refused.
    private static Decimal mileageRate(Date onDay, PW_Assignment__c assignment) {
        Id roleId = assignment?.PW_Shift__r?.PW_Role__c;
        Id programId = assignment?.PW_Shift__r?.PW_Role__r?.PW_Program__c;
        PW_Stipend_Rule__c chosen;
        Integer chosenFit;
        for (PW_Stipend_Rule__c rule : [
            SELECT PW_Rate__c, PW_Program__c, PW_Role__c
            FROM PW_Stipend_Rule__c
            WHERE
                PW_Active__c = TRUE
                AND PW_Rate_Type__c = :PER_MILE
                AND PW_Rate__c != NULL
                AND (PW_Effective_From__c = NULL
                OR PW_Effective_From__c <= :onDay)
                AND (PW_Effective_To__c = NULL
                OR PW_Effective_To__c >= :onDay)
            WITH SYSTEM_MODE
            ORDER BY PW_Effective_From__c DESC NULLS LAST, CreatedDate DESC
            LIMIT 200
        ]) {
            Integer fit = 2 * fit(rule.PW_Role__c, roleId) + fit(rule.PW_Program__c, programId);
            if (chosen == null || fit > chosenFit) {
                chosen = rule;
                chosenFit = fit;
            }
        }
        if (chosen == null) {
            throw PW_Exception.validation(LABEL_NO_MILEAGE_RULE, 'No Per Mile rule in effect on the claim date');
        }
        return chosen.PW_Rate__c;
    }

    // 1 when a rule names the claim's role or program, 0 when it names none, -4 when it names another.
    private static Integer fit(Id ruleValue, Id claimValue) {
        return ruleValue == null ? 0 : (ruleValue == claimValue ? 1 : -4);
    }

    /**
     * Saves a volunteer's claim, with the guard on, and its receipt, linked to the claim and titled
     * Receipt and the claim number, never the uploaded name.
     * @param claim the claim, already set to the resolved identity's Contact
     * @param receipt the receipt, already checked to be an image or a PDF, or null
     * @param extension the receipt's file type by its first bytes, such as pdf
     * @return the saved claim
     */
    public static PW_Expense_Claim__c saveClaim(PW_Expense_Claim__c claim, PW_FileInputDto receipt, String extension) {
        PW_ProviderSlotsGuard.turnOn();
        try {
            Database.insert(claim, AccessLevel.SYSTEM_MODE);
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
        if (receipt == null) {
            return claim;
        }
        // The file is titled at insert: a guest's new file belongs to the site's default owner, so the
        // site guest can neither read it back nor rename it, even in system mode. The claim (a Portwood
        // record this class saves) gives its number, and the file's link to the claim gives its document.
        List<PW_Expense_Claim__c> numbered = [
            SELECT Name
            FROM PW_Expense_Claim__c
            WHERE Id = :claim.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        ContentVersion file = new ContentVersion(
            Title = RECEIPT_TITLE + (numbered.isEmpty() ? '' : numbered[0].Name),
            PathOnClient = RECEIPT_TITLE.trim() + '.' + extension,
            VersionData = EncodingUtil.base64Decode(receipt.fileBase64),
            FirstPublishLocationId = claim.Id
        );
        Database.insert(file, AccessLevel.SYSTEM_MODE);
        List<ContentDocumentLink> links = [
            SELECT ContentDocumentId
            FROM ContentDocumentLink
            WHERE LinkedEntityId = :claim.Id
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        claim.PW_Receipt_File_Id__c = links.isEmpty() ? null : links[0].ContentDocumentId;
        Database.update(
            new PW_Expense_Claim__c(Id = claim.Id, PW_Receipt_File_Id__c = claim.PW_Receipt_File_Id__c),
            AccessLevel.SYSTEM_MODE
        );
        return claim;
    }

    /**
     * Saves a decision on claims: Status and Decision Note in the decider's user mode, with the guard
     * on, so their edit access still counts; then Approved By, which no person sets, for approvals.
     * @param changes the claims with their new Status and Decision Note
     * @param approverId the approver, or null for a rejection
     * @return one save result per claim, in order
     */
    public static List<Database.SaveResult> decide(List<PW_Expense_Claim__c> changes, Id approverId) {
        List<Database.SaveResult> saved;
        PW_ProviderSlotsGuard.turnOn();
        try {
            saved = Database.update(changes, false, AccessLevel.USER_MODE);
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
        List<PW_Expense_Claim__c> approved = new List<PW_Expense_Claim__c>();
        for (Integer i = 0; i < saved.size() && approverId != null; i++) {
            if (saved[i].isSuccess()) {
                approved.add(new PW_Expense_Claim__c(Id = changes[i].Id, PW_Approved_By__c = approverId));
            }
        }
        if (!approved.isEmpty()) {
            Database.update(approved, AccessLevel.SYSTEM_MODE);
        }
        return saved;
    }

    /**
     * Saves a new Draft payout batch. Its Covered Period is unique, so a second build of the same
     * period, even at the same moment, is refused.
     * @param batch the batch, not yet saved
     */
    public static void saveBatch(PW_Payout_Batch__c batch) {
        try {
            Database.insert(batch, AccessLevel.SYSTEM_MODE);
        } catch (DmlException error) {
            if (error.getDmlType(0) == StatusCode.DUPLICATE_VALUE) {
                throw PW_Exception.validation(LABEL_PERIOD_TAKEN, 'A batch for this period exists');
            }
            throw error;
        }
    }

    /**
     * Saves the Payouts of a batch just saved. Nothing is sent until the batch is approved.
     * @param payouts the payouts, not yet saved
     */
    public static void savePayouts(List<PW_Payout__c> payouts) {
        if (!payouts.isEmpty()) {
            Database.insert(payouts, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * Points claims and Assignments at the Payout that pays them (Payout, Stipend Paid In).
     * @param links the claims and Assignments, each with only its Id and its payout link
     */
    public static void link(List<SObject> links) {
        if (!links.isEmpty()) {
            Database.update(links, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * Saves an approved batch, and sends its payouts: each gets a fresh Correlation ID as its Request
     * ID, saved with the batch in one statement, and one Outgoing Provider Request (Action Send),
     * which the outbox's change-event trigger sends. The request carries only the payout's Id and
     * amount.
     * @param batch the batch, with its approval fields
     * @param sent the payouts to send
     */
    public static void approve(PW_Payout_Batch__c batch, List<PW_Payout__c> sent) {
        List<SObject> changes = new List<SObject>{ batch };
        List<PW_ProviderRequestOutbox.Request> requests = new List<PW_ProviderRequestOutbox.Request>();
        for (PW_Payout__c payout : sent) {
            PW_ProviderRequestOutbox.Request request = PW_ProviderRequestOutbox.request(
                    SLOT,
                    SEND,
                    new Map<String, Object>{ 'amount' => payout.PW_Amount__c }
                )
                .about(payout.Id);
            requests.add(request);
            changes.add(new PW_Payout__c(Id = payout.Id, PW_Request_Id__c = request.correlationId));
        }
        Database.update(changes, AccessLevel.SYSTEM_MODE);
        PW_ProviderRequestOutbox.save(requests);
    }

    /**
     * Stores payout results. A result is stored only when its Correlation ID matches an open
     * Payout (Pending or Sent), it names no other Payout, the Payout has not already taken a result
     * in this call, and its status is an allowed next step. Each batch then moves to Sent while any
     * payout is open, Failed when none is open but one failed, and Completed when all are paid.
     * @param items the results, at most 200, already checked by the caller
     * @return the outcome per result, and the PW_Payout_Paid email for each stored Paid result
     */
    public static Recorded recordResults(List<PW_PayoutResultDto> items) {
        return new Intake(items).run();
    }

    /** What `recordResults` did. */
    public class Recorded {
        /** One outcome per result, in order. */
        public List<PW_RecordResultDto> outcomes = new List<PW_RecordResultDto>();
        /** The emails to send. */
        public List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
    }

    /** One call to recordResults. */
    private without sharing class Intake {
        private final List<PW_PayoutResultDto> items;
        private final Map<String, PW_Payout__c> byKey = new Map<String, PW_Payout__c>();
        private final Set<String> used = new Set<String>();
        private final Recorded recorded = new Recorded();
        private final List<PW_Payout__c> changes = new List<PW_Payout__c>();
        private final List<PW_RecordResultDto> changeRows = new List<PW_RecordResultDto>();
        private final List<PW_Payout__c> matched = new List<PW_Payout__c>();
        private final List<SObject> freed = new List<SObject>();

        private Intake(List<PW_PayoutResultDto> items) {
            this.items = items;
        }

        private Recorded run() {
            Set<String> keys = new Set<String>();
            for (PW_PayoutResultDto item : items) {
                keys.add(item?.requestKey);
            }
            keys.remove(null);
            for (PW_Payout__c payout : [
                SELECT
                    Id,
                    PW_Status__c,
                    PW_Amount__c,
                    PW_Contact__c,
                    PW_Payout_Batch__c,
                    PW_Request_Id__c,
                    PW_Provider_Ref__c,
                    (SELECT Id FROM PW_Expense_Claims__r),
                    (SELECT Id FROM PW_Paid_Assignments__r)
                FROM PW_Payout__c
                WHERE PW_Request_Id__c IN :keys
                WITH SYSTEM_MODE
                LIMIT 200
            ]) {
                byKey.put(payout.PW_Request_Id__c, payout);
            }
            for (PW_PayoutResultDto item : items) {
                judge(item);
            }
            Set<Id> batchIds = new Set<Id>();
            List<Database.SaveResult> saved = Database.update(changes, false, AccessLevel.SYSTEM_MODE);
            for (Integer i = 0; i < saved.size(); i++) {
                changeRows[i].success = saved[i].isSuccess();
                changeRows[i].errorKey = INVALID_IF_FALSE.get(saved[i].isSuccess());
                if (saved[i].isSuccess()) {
                    batchIds.add(matched[i].PW_Payout_Batch__c);
                    addMessage(matched[i], changes[i].PW_Status__c);
                    free(matched[i], changes[i].PW_Status__c);
                }
            }
            if (!freed.isEmpty()) {
                Database.update(freed, AccessLevel.SYSTEM_MODE);
            }
            Database.update(batchUpdates(batchIds), false, AccessLevel.SYSTEM_MODE);
            return recorded;
        }

        private void judge(PW_PayoutResultDto item) {
            PW_Payout__c payout = byKey.get(item?.requestKey);
            String errorKey = unknown(item, payout) ?? replayed(item, payout) ?? badChange(item, payout) ??
                invalid(item, payout);
            PW_RecordResultDto row = new PW_RecordResultDto();
            row.recordId = payout?.Id;
            row.success = errorKey == null;
            row.errorKey = errorKey;
            recorded.outcomes.add(row);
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
            return UNKNOWN_IF_FALSE.get(payout != null && (item.payoutId ?? payout.Id) == payout.Id);
        }

        // A Payout already in the status the result brings, or already answered in this call.
        private String replayed(PW_PayoutResultDto item, PW_Payout__c payout) {
            return REPLAYED_IF_FALSE.get(item.status != payout.PW_Status__c && !used.contains(item.requestKey));
        }

        // An allowed next step for the Payout's status; a closed Payout takes none.
        private String badChange(PW_PayoutResultDto item, PW_Payout__c payout) {
            Set<String> allowed = NEXT_BY_STATUS.get(payout.PW_Status__c) ?? new Set<String>();
            return allowed.contains(item.status) ? null : LABEL_BAD_CHANGE;
        }

        // A reference that fits the field.
        private String invalid(PW_PayoutResultDto item, PW_Payout__c payout) {
            return INVALID_IF_FALSE.get((item.providerReference?.length() ?? 0) <= 255);
        }

        // A failed payout clears the payout link on its claims and Assignments, so the next batch pays them.
        private void free(PW_Payout__c payout, String status) {
            if (status != FAILED) {
                return;
            }
            for (PW_Expense_Claim__c claim : payout.PW_Expense_Claims__r) {
                freed.add(new PW_Expense_Claim__c(Id = claim.Id, PW_Payout__c = null));
            }
            for (PW_Assignment__c shift : payout.PW_Paid_Assignments__r) {
                freed.add(new PW_Assignment__c(Id = shift.Id, PW_Payout__c = null));
            }
        }

        private void addMessage(PW_Payout__c payout, String status) {
            if (status != PAID) {
                return;
            }
            PW_TemplatedSendDto message = new PW_TemplatedSendDto();
            message.contactId = payout.PW_Contact__c;
            message.templateKey = 'PW_Payout_Paid';
            message.relatedRecordId = payout.Id;
            message.mergeValues = new Map<String, String>{
                'amount' => String.valueOf(payout.PW_Amount__c?.setScale(2))
            };
            recorded.sends.add(message);
        }

        // A batch is Completed once every payout it sent has a result, and Failed only when none was
        // paid. A payout held over the yearly limit was never sent, so it does not keep the batch open.
        private List<PW_Payout_Batch__c> batchUpdates(Set<Id> batchIds) {
            Map<Id, Set<String>> statusesByBatch = new Map<Id, Set<String>>();
            for (PW_Payout__c payout : [
                SELECT PW_Payout_Batch__c, PW_Status__c
                FROM PW_Payout__c
                WHERE PW_Payout_Batch__c IN :batchIds AND PW_Request_Id__c != NULL
                WITH SYSTEM_MODE
                LIMIT 10000
            ]) {
                Set<String> statuses = statusesByBatch.get(payout.PW_Payout_Batch__c) ?? new Set<String>();
                statuses.add(payout.PW_Status__c);
                statusesByBatch.put(payout.PW_Payout_Batch__c, statuses);
            }
            List<PW_Payout_Batch__c> batches = new List<PW_Payout_Batch__c>();
            for (Id batchId : statusesByBatch.keySet()) {
                Set<String> statuses = statusesByBatch.get(batchId);
                Set<String> open = new Set<String>(statuses);
                open.retainAll(OPEN_STATUSES);
                String settled = new Map<Boolean, String>{ true => 'Completed', false => FAILED }
                    .get(statuses.contains(PAID));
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
