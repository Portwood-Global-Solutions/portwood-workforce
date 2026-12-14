/**
 * Every query of the Stipends part of the ProviderSlots service that runs as the person calling.
 * Bind variables only, `WITH USER_MODE`.
 */
public inherited sharing class PW_ProviderSlotsStipendsSelector {
    private static final String APPROVED = 'Approved';
    private static final String FAILED = 'Failed';
    private static final Integer MAX_ROWS = 2000;
    private static final Set<String> ATTENDED = new Set<String>{ 'Checked In', 'Completed' };
    private static final Set<String> SHIFT_RATES = new Set<String>{ 'Per Hour', 'Per Shift' };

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
     * Attended assignments with approved hours on shifts that start in a period (D4: hours are
     * recorded on the Assignment). No-shows and hours not yet approved are left out.
     * @param startDate the first day
     * @param endDate the last day
     * @return the assignments with their hours, shift start, role, and program
     */
    public List<PW_Assignment__c> selectPaidShifts(Date startDate, Date endDate) {
        Datetime fromTime = Datetime.newInstance(startDate, Time.newInstance(0, 0, 0, 0));
        Datetime toTime = Datetime.newInstance(endDate.addDays(1), Time.newInstance(0, 0, 0, 0));
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Hours__c,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_Role__c,
                PW_Shift__r.PW_Role__r.PW_Program__c
            FROM PW_Assignment__c
            WHERE
                PW_Contact__c != NULL
                AND PW_Status__c IN :ATTENDED
                AND PW_Hours_Status__c = :APPROVED
                AND PW_Shift__r.PW_Start__c >= :fromTime
                AND PW_Shift__r.PW_Start__c < :toTime
            WITH USER_MODE
            ORDER BY PW_Contact__c
            LIMIT 10000
        ];
    }

    /**
     * Active Per Hour and Per Shift rules for a role or a program that are in effect on some day of
     * a period.
     * @param startDate the first day
     * @param endDate the last day
     * @return the rules, newest first
     */
    public List<PW_Stipend_Rule__c> selectShiftRules(Date startDate, Date endDate) {
        return [
            SELECT Id, PW_Role__c, PW_Program__c, PW_Rate_Type__c, PW_Rate__c, PW_Effective_From__c, PW_Effective_To__c
            FROM PW_Stipend_Rule__c
            WHERE
                PW_Active__c = TRUE
                AND PW_Rate_Type__c IN :SHIFT_RATES
                AND (PW_Role__c != NULL
                OR PW_Program__c != NULL)
                AND (PW_Effective_From__c = NULL
                OR PW_Effective_From__c <= :endDate)
                AND (PW_Effective_To__c = NULL
                OR PW_Effective_To__c >= :startDate)
            WITH USER_MODE
            ORDER BY PW_Effective_From__c DESC NULLS LAST
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Earlier batches, other than failed ones, whose period overlaps a period. Shifts on their days
     * were already paid.
     * @param startDate the first day
     * @param endDate the last day
     * @return the batches with their periods
     */
    public List<PW_Payout_Batch__c> selectOverlappingBatches(Date startDate, Date endDate) {
        return [
            SELECT Id, PW_Period_Start__c, PW_Period_End__c
            FROM PW_Payout_Batch__c
            WHERE PW_Status__c != :FAILED AND PW_Period_Start__c <= :endDate AND PW_Period_End__c >= :startDate
            WITH USER_MODE
            LIMIT :MAX_ROWS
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
}
