/**
 * Every query of the Stipends part of the ProviderSlots service that runs as the person calling.
 * Bind variables only, `WITH USER_MODE`.
 */
public inherited sharing class PW_ProviderSlotsStipendsSelector {
    private static final String APPROVED = 'Approved';
    private static final String FAILED = 'Failed';
    private static final Integer MAX_ROWS = 2000;

    /**
     * Claims for the staff list, oldest first.
     * @param statuses the statuses to keep
     * @return the claims with the person's name
     */
    public List<PW_Expense_Claim__c> selectClaimsByStatuses(Set<String> statuses) {
        return [
            SELECT Id, PW_Contact__r.Name, PW_Category__c, PW_Spent_On__c, PW_Amount__c, PW_Status__c
            FROM PW_Expense_Claim__c
            WHERE PW_Status__c IN :statuses
            WITH USER_MODE
            ORDER BY PW_Spent_On__c, Name
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Claims to approve or reject.
     * @param claimIds the claims
     * @return the claims
     */
    public List<PW_Expense_Claim__c> selectClaimsByIds(Set<Id> claimIds) {
        return [
            SELECT Id, PW_Contact__c, PW_Amount__c, PW_Status__c, PW_Decision_Note__c
            FROM PW_Expense_Claim__c
            WHERE Id IN :claimIds
            WITH USER_MODE
            LIMIT 200
        ];
    }

    /**
     * Approved claims in a period that no payout has repaid yet.
     * @param startDate the first day
     * @param endDate the last day
     * @return the claims
     */
    public List<PW_Expense_Claim__c> selectApprovedClaims(Date startDate, Date endDate) {
        return [
            SELECT Id, PW_Contact__c, PW_Amount__c
            FROM PW_Expense_Claim__c
            WHERE
                PW_Status__c = :APPROVED
                AND PW_Payout__c = NULL
                AND PW_Spent_On__c >= :startDate
                AND PW_Spent_On__c <= :endDate
            WITH USER_MODE
            ORDER BY PW_Contact__c
            LIMIT 10000
        ];
    }

    /**
     * What each person has been paid, or is being paid, in batches that end in a year. Failed
     * payouts do not count.
     * @param contactIds the people
     * @param year the calendar year
     * @return the total for each person who has one
     */
    public Map<Id, Decimal> selectYearToDate(Set<Id> contactIds, Integer year) {
        Map<Id, Decimal> totals = new Map<Id, Decimal>();
        for (AggregateResult row : [
            SELECT PW_Contact__c contactId, SUM(PW_Amount__c) total
            FROM PW_Payout__c
            WHERE
                PW_Contact__c IN :contactIds
                AND PW_Status__c != :FAILED
                AND CALENDAR_YEAR(PW_Payout_Batch__r.PW_Period_End__c) = :year
            WITH USER_MODE
            GROUP BY PW_Contact__c
        ]) {
            totals.put((Id) row.get('contactId'), (Decimal) row.get('total'));
        }
        return totals;
    }

    /**
     * What the people behind some claims have been paid, or are being paid, in batches that end in
     * a year. Failed payouts do not count.
     * @param claimIds the claims
     * @param year the calendar year
     * @return the total for each person who has one
     */
    public Map<Id, Decimal> selectYearToDateForClaims(Set<Id> claimIds, Integer year) {
        Map<Id, Decimal> totals = new Map<Id, Decimal>();
        for (AggregateResult row : [
            SELECT PW_Contact__c contactId, SUM(PW_Amount__c) total
            FROM PW_Payout__c
            WHERE
                PW_Contact__c IN (SELECT PW_Contact__c FROM PW_Expense_Claim__c WHERE Id IN :claimIds)
                AND PW_Status__c != :FAILED
                AND CALENDAR_YEAR(PW_Payout_Batch__r.PW_Period_End__c) = :year
            WITH USER_MODE
            GROUP BY PW_Contact__c
        ]) {
            totals.put((Id) row.get('contactId'), (Decimal) row.get('total'));
        }
        return totals;
    }

    /**
     * A payout batch with its payouts, for the CSV.
     * @param batchId the batch
     * @return the batch, or an empty list when it is not there
     */
    public List<PW_Payout_Batch__c> selectBatchWithPayouts(Id batchId) {
        return [
            SELECT
                Id,
                Name,
                (
                    SELECT Name, PW_Contact__r.Name, PW_Amount__c, PW_Status__c, PW_Over_Year_Limit__c, PW_Request_Id__c
                    FROM PW_Payouts__r
                    ORDER BY Name
                )
            FROM PW_Payout_Batch__c
            WHERE Id = :batchId
            WITH USER_MODE
            LIMIT 1
        ];
    }

    /**
     * The Payouts a provider's results point to.
     * @param requestIds the Correlation IDs the results brought back
     * @return the matching Payouts
     */
    public List<PW_Payout__c> selectPayoutsByRequestIds(Set<String> requestIds) {
        return [
            SELECT
                Id,
                PW_Status__c,
                PW_Amount__c,
                PW_Contact__c,
                PW_Payout_Batch__c,
                PW_Request_Id__c,
                PW_Provider_Ref__c
            FROM PW_Payout__c
            WHERE PW_Request_Id__c IN :requestIds
            WITH USER_MODE
            LIMIT 200
        ];
    }

    /**
     * The status of every payout in some batches, to tell whether each batch is done.
     * @param batchIds the batches
     * @return the payouts
     */
    public List<PW_Payout__c> selectPayoutStatuses(Set<Id> batchIds) {
        return [
            SELECT PW_Payout_Batch__c, PW_Status__c
            FROM PW_Payout__c
            WHERE PW_Payout_Batch__c IN :batchIds
            WITH USER_MODE
            LIMIT 10000
        ];
    }
}
