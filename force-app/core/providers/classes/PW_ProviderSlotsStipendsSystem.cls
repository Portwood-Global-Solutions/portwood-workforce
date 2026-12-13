/**
 * The reads and writes of the Stipends part that no signed-in person may do in user mode: a
 * volunteer's own expense claim from the portal, the Payouts and their Provider Requests, and the
 * payout results an adapter sends back.
 *
 * Why without sharing and system mode: a volunteer signed in by magic link is the site guest user,
 * which has no object access at all, so the claim, its receipt file, the assignment it names, and
 * the mileage rate are read and written here. Every claim is saved for the Contact of the resolved
 * identity, which the service passes in; an assignment Id from the client is used only after this
 * class has checked that the assignment is that Contact's own. Payout Request ID and Over Yearly
 * Limit are read-only for every permission set (systemManaged in the score), so staff cannot forge a
 * Correlation ID or clear the yearly limit flag; the service inserts Payouts here only under a batch
 * the coordinator just saved in user mode, and each event carries only that Payout's Id and amount.
 * Results come in as the user the adapter runs as, who holds no Payout access: the service lets only
 * a holder of the `PW_Provider_Intake` custom permission reach `recordResults`, and a result is
 * stored only when its Correlation ID matches an open Payout and its status is an allowed next step.
 */
public without sharing class PW_ProviderSlotsStipendsSystem {
    private static final String SLOT = 'Stipend';
    private static final String PER_MILE = 'Per Mile';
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
    private static final Map<Boolean, String> BAD_CHANGE_IF_FALSE = new Map<Boolean, String>{
        true => null,
        false => 'PW_Error_Prv_Bad_Status_Change'
    };

    /**
     * What a claim is worth: miles times the mileage rate for a mileage claim when a rule pays by
     * the mile, and otherwise the amount the volunteer gave. A claim that names an assignment must
     * name one of the claimant's own; mileage then uses that assignment's program's rule.
     * @param claim the claim
     * @param contactId the claimant, from the resolved identity
     * @return the amount, or null when there is none
     */
    public static Decimal claimAmount(PW_ExpenseClaimInputDto claim, Id contactId) {
        PW_Assignment__c assignment = ownAssignment(claim.assignmentId, contactId);
        Decimal rate = claim.kind == 'Mileage' ? mileageRate(claim.claimDate, assignment) : null;
        return rate == null ? claim.amount : (rate * claim.miles).setScale(2);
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

    // The mileage rate on a day: with an assignment, the newest active Per Mile rule for its role,
    // then its program, then the whole org; without one, the newest active Per Mile rule.
    private static Decimal mileageRate(Date onDay, PW_Assignment__c assignment) {
        if (assignment == null) {
            List<PW_Stipend_Rule__c> rules = [
                SELECT PW_Rate__c
                FROM PW_Stipend_Rule__c
                WHERE
                    PW_Active__c = TRUE
                    AND PW_Rate_Type__c = :PER_MILE
                    AND (PW_Effective_From__c = NULL
                    OR PW_Effective_From__c <= :onDay)
                    AND (PW_Effective_To__c = NULL
                    OR PW_Effective_To__c >= :onDay)
                WITH SYSTEM_MODE
                ORDER BY PW_Effective_From__c DESC NULLS LAST
                LIMIT 1
            ];
            return rules.isEmpty() ? null : rules[0].PW_Rate__c;
        }
        Id roleId = assignment.PW_Shift__r?.PW_Role__c;
        Id programId = assignment.PW_Shift__r?.PW_Role__r?.PW_Program__c;
        List<PW_Stipend_Rule__c> rules = [
            SELECT PW_Rate__c
            FROM PW_Stipend_Rule__c
            WHERE
                PW_Active__c = TRUE
                AND PW_Rate_Type__c = :PER_MILE
                AND (PW_Effective_From__c = NULL
                OR PW_Effective_From__c <= :onDay)
                AND (PW_Effective_To__c = NULL
                OR PW_Effective_To__c >= :onDay)
                AND (PW_Program__c = NULL
                OR PW_Program__c = :programId)
                AND (PW_Role__c = NULL
                OR PW_Role__c = :roleId)
            WITH SYSTEM_MODE
            ORDER BY PW_Role__c NULLS LAST, PW_Program__c NULLS LAST, PW_Effective_From__c DESC NULLS LAST
            LIMIT 1
        ];
        return rules.isEmpty() ? null : rules[0].PW_Rate__c;
    }

    /**
     * Saves a volunteer's claim and its receipt photo, linked to the claim.
     * @param claim the claim, already set to the resolved identity's Contact
     * @param receipt the receipt photo, or null
     * @return the saved claim
     */
    public static PW_Expense_Claim__c saveClaim(PW_Expense_Claim__c claim, PW_FileInputDto receipt) {
        Database.insert(claim, AccessLevel.SYSTEM_MODE);
        if (receipt == null) {
            return claim;
        }
        ContentVersion file = new ContentVersion(
            Title = receipt.fileName,
            PathOnClient = receipt.fileName,
            VersionData = EncodingUtil.base64Decode(receipt.fileBase64),
            FirstPublishLocationId = claim.Id
        );
        Database.insert(file, AccessLevel.SYSTEM_MODE);
        claim.PW_Receipt_File_Id__c = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :file.Id
            WITH SYSTEM_MODE
        ]
        .ContentDocumentId;
        Database.update(
            new PW_Expense_Claim__c(Id = claim.Id, PW_Receipt_File_Id__c = claim.PW_Receipt_File_Id__c),
            AccessLevel.SYSTEM_MODE
        );
        return claim;
    }

    /**
     * Saves new Payouts, each with a fresh Correlation ID as its Request ID and its Over Yearly
     * Limit flag, and publishes a payout request for each.
     * @param payouts the payouts, not yet saved
     * @param adapter the adapter that fills the slot
     */
    public static void payOut(List<PW_Payout__c> payouts, String adapter) {
        if (payouts.isEmpty()) {
            return;
        }
        for (PW_Payout__c payout : payouts) {
            payout.PW_Request_Id__c = EncodingUtil.convertToHex(Crypto.generateAesKey(128));
        }
        Database.insert(payouts, AccessLevel.SYSTEM_MODE);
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
                    PW_Provider_Ref__c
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
                }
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
            return BAD_CHANGE_IF_FALSE.get(allowed.contains(item.status));
        }

        // A reference that fits the field.
        private String invalid(PW_PayoutResultDto item, PW_Payout__c payout) {
            return INVALID_IF_FALSE.get((item.providerReference?.length() ?? 0) <= 255);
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

        private List<PW_Payout_Batch__c> batchUpdates(Set<Id> batchIds) {
            Map<Id, Set<String>> statusesByBatch = new Map<Id, Set<String>>();
            for (PW_Payout__c payout : [
                SELECT PW_Payout_Batch__c, PW_Status__c
                FROM PW_Payout__c
                WHERE PW_Payout_Batch__c IN :batchIds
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
