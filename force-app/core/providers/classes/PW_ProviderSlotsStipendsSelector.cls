/**
 * Every query of the Stipends part of the ProviderSlots service that runs as the person calling.
 * Bind variables only, `WITH USER_MODE`.
 */
public inherited sharing class PW_ProviderSlotsStipendsSelector {
    private static final String APPROVED = 'Approved';
    private static final String FAILED = 'Failed';
    private static final Set<String> COUNTED_PAYOUTS = new Set<String>{ 'Sent', 'Paid' };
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
            SELECT Id, PW_Contact__c, PW_Contact__r.Name, PW_Category__c, PW_Spent_On__c, PW_Amount__c, PW_Status__c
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
            SELECT Id, PW_Contact__c, PW_Amount__c, PW_Status__c, PW_Decision_Note__c, PW_Spent_On__c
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
     * What the people behind some claims count toward the Yearly Stipend Limit, for each calendar
     * year of the claims' Dates: their Sent and Paid payouts in batches ending that year, and their
     * Approved claims dated that year that no payout has taken yet.
     * @param claims the claims, with Person and Date
     * @return the total for each person and year that has one, keyed by `yearKey`
     */
    public Map<String, Decimal> selectYearTotals(List<PW_Expense_Claim__c> claims) {
        Set<Id> contactIds = new Set<Id>();
        Integer first = Date.today().year();
        Integer last = first;
        for (PW_Expense_Claim__c claim : claims) {
            contactIds.add(claim.PW_Contact__c);
            Integer year = (claim.PW_Spent_On__c ?? Date.today()).year();
            first = Math.min(first, year);
            last = Math.max(last, year);
        }
        Date fromDay = Date.newInstance(first, 1, 1);
        Date toDay = Date.newInstance(last, 12, 31);
        Map<String, Decimal> totals = new Map<String, Decimal>();
        List<AggregateResult> rows = [
            SELECT
                PW_Contact__c contactId,
                CALENDAR_YEAR(PW_Payout_Batch__r.PW_Period_End__c) year,
                SUM(PW_Amount__c) total
            FROM PW_Payout__c
            WHERE
                PW_Contact__c IN :contactIds
                AND PW_Status__c IN :COUNTED_PAYOUTS
                AND PW_Payout_Batch__r.PW_Period_End__c >= :fromDay
                AND PW_Payout_Batch__r.PW_Period_End__c <= :toDay
            WITH USER_MODE
            GROUP BY PW_Contact__c, CALENDAR_YEAR(PW_Payout_Batch__r.PW_Period_End__c)
        ];
        rows.addAll(
            [
                SELECT PW_Contact__c contactId, CALENDAR_YEAR(PW_Spent_On__c) year, SUM(PW_Amount__c) total
                FROM PW_Expense_Claim__c
                WHERE
                    PW_Contact__c IN :contactIds
                    AND PW_Status__c = :APPROVED
                    AND PW_Payout__c = NULL
                    AND PW_Spent_On__c >= :fromDay
                    AND PW_Spent_On__c <= :toDay
                WITH USER_MODE
                GROUP BY PW_Contact__c, CALENDAR_YEAR(PW_Spent_On__c)
            ]
        );
        for (AggregateResult row : rows) {
            String key = (Id) row.get('contactId') + ':' + row.get('year');
            totals.put(key, (totals.get(key) ?? 0) + ((Decimal) row.get('total') ?? 0));
        }
        return totals;
    }

    /**
     * The key `selectYearTotals` uses for a person and the year of a day.
     * @param contactId the person
     * @param day the day; today when null
     * @return the key
     */
    public static String yearKey(Id contactId, Date day) {
        return contactId + ':' + (day ?? Date.today()).year();
    }

    /**
     * Approved claims dated up to a day that no payout has repaid yet, locked so two builds cannot
     * pay the same claim (A32, RT-20). A claim left out of an earlier batch, or freed by a failed
     * payout, is picked up.
     * @param endDate the period's last day
     * @return the claims
     */
    public List<PW_Expense_Claim__c> selectUnpaidClaimsForUpdate(Date endDate) {
        return [
            SELECT Id, PW_Contact__c, PW_Amount__c
            FROM PW_Expense_Claim__c
            WHERE PW_Status__c = :APPROVED AND PW_Payout__c = NULL AND PW_Spent_On__c <= :endDate
            WITH USER_MODE
            LIMIT :MAX_ROWS
            FOR UPDATE
        ];
    }

    /**
     * Attended assignments with approved hours on shifts that start up to a day, with no Stipend Paid
     * In, locked so two builds cannot pay the same shift (A32, RT-20).
     * @param endDate the period's last day
     * @return the assignments with their hours, shift start, role, and program
     */
    public List<PW_Assignment__c> selectUnpaidShiftsForUpdate(Date endDate) {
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
                AND PW_Payout__c = NULL
                AND PW_Status__c IN :ATTENDED
                AND PW_Hours_Status__c = :APPROVED
                AND PW_Shift__r.PW_Start__c < :toTime
            WITH USER_MODE
            LIMIT :MAX_ROWS
            FOR UPDATE
        ];
    }

    /**
     * A payout batch, locked so two approvals cannot send it twice.
     * @param batchId the batch
     * @return the batch with its status and period, or an empty list when it is not there
     */
    public List<PW_Payout_Batch__c> selectBatchForUpdate(Id batchId) {
        return [
            SELECT Id, Name, PW_Status__c, PW_Period_Start__c, PW_Period_End__c
            FROM PW_Payout_Batch__c
            WHERE Id = :batchId
            WITH USER_MODE
            LIMIT 1
            FOR UPDATE
        ];
    }

    /**
     * The payouts of a batch, for its approval.
     * @param batchId the batch
     * @return the payouts with their person, amount, status, and yearly limit flag
     */
    public List<PW_Payout__c> selectPayoutsOfBatch(Id batchId) {
        return [
            SELECT Id, PW_Contact__c, PW_Amount__c, PW_Status__c, PW_Over_Year_Limit__c
            FROM PW_Payout__c
            WHERE PW_Payout_Batch__c = :batchId
            WITH USER_MODE
            ORDER BY Name
            LIMIT :MAX_ROWS
        ];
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
                    SELECT
                        Name,
                        PW_Contact__c,
                        PW_Contact__r.Name,
                        PW_Amount__c,
                        PW_Hours__c,
                        PW_Status__c,
                        PW_Over_Year_Limit__c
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
