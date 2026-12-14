/**
 * Every query of the Batches part of the ProviderSlots service (A45): payout batches and a page of
 * their payouts, read as the person calling. Bind variables only, `WITH USER_MODE`.
 */
public inherited sharing class PW_ProviderSlotsBatchesSelector {
    private static final Integer MAX_BATCHES = 50;
    private static final Set<Boolean> ANY_FLAG = new Set<Boolean>{ true, false };
    private static final Set<Boolean> OVER_ONLY = new Set<Boolean>{ true };

    /**
     * Payout batches in some statuses, newest first.
     * @param statuses the statuses to keep
     * @return at most 50 batches
     */
    public List<PW_Payout_Batch__c> selectBatches(Set<String> statuses) {
        return [
            SELECT Id, PW_Period_Start__c, PW_Period_End__c, PW_Status__c, PW_Payout_Count__c, PW_Total_Amount__c
            FROM PW_Payout_Batch__c
            WHERE PW_Status__c IN :statuses
            WITH USER_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT :MAX_BATCHES
        ];
    }

    /**
     * How many payouts of each batch put a person over the Yearly Stipend Limit.
     * @param batchIds the batches
     * @return one row per batch with any, with batchId and payouts
     */
    public List<AggregateResult> selectOverLimitCounts(Set<Id> batchIds) {
        return [
            SELECT PW_Payout_Batch__c batchId, COUNT(Id) payouts
            FROM PW_Payout__c
            WHERE PW_Payout_Batch__c IN :batchIds AND PW_Over_Year_Limit__c = TRUE
            WITH USER_MODE
            GROUP BY PW_Payout_Batch__c
        ];
    }

    /**
     * One payout batch with its approval and a page of its payouts in Id order, after a payout. The
     * page holds each person's name as the lookup gives it, readable or not; see selectReadablePeople.
     * @param page which batch and which of its payouts
     * @return the batch, or an empty list when it is not there or the caller cannot see it
     */
    public List<PW_Payout_Batch__c> selectBatchWithPage(PayoutPage page) {
        Set<Boolean> flags = page.overLimitOnly ? OVER_ONLY : ANY_FLAG;
        return [
            SELECT
                Id,
                PW_Period_Start__c,
                PW_Period_End__c,
                PW_Status__c,
                PW_Payout_Count__c,
                PW_Total_Amount__c,
                PW_Approval_Note__c,
                PW_Approved_By__r.Name,
                PW_Approved_On__c,
                (
                    SELECT
                        Id,
                        PW_Contact__c,
                        PW_Contact__r.Name,
                        PW_Amount__c,
                        PW_Hours__c,
                        PW_Status__c,
                        PW_Over_Year_Limit__c
                    FROM PW_Payouts__r
                    WHERE Id > :page.afterId AND PW_Over_Year_Limit__c IN :flags
                    ORDER BY Id
                    LIMIT :page.size
                )
            FROM PW_Payout_Batch__c
            WHERE Id = :page.batchId
            WITH USER_MODE
            LIMIT 1
        ];
    }

    /**
     * Which of some people the caller can read. A lookup gives a person's name even to someone who
     * cannot open the record, so the service checks here before answering a name.
     * @param contactIds the people
     * @return the ones the caller can read
     */
    public Map<Id, Contact> selectReadablePeople(Set<Id> contactIds) {
        return new Map<Id, Contact>([SELECT Id FROM Contact WHERE Id IN :contactIds WITH USER_MODE]);
    }

    /** Which page of a batch's payouts to read. */
    public class PayoutPage {
        /** The batch. */
        public Id batchId;
        /** The last payout of the page before; the first page starts after the lowest Id. */
        public Id afterId;
        /** Only the payouts with Over Yearly Limit checked. */
        public Boolean overLimitOnly = false;
        /** How many payouts to read. */
        public Integer size;
    }
}
