/**
 * Staff queries for team days: Team Day Requests, the closed dates inside their dates, the role and
 * company a conversion needs, and the approved hours behind the partner report. Every query runs in
 * user mode with bind variables, so object, field, and sharing access are those of the running user.
 */
public inherited sharing class PW_GroupsTeamDaysSelector {
    /** The most requests one list answers. */
    public static final Integer MAX_REQUESTS = 2000;
    /** The most Accounts read when looking for a company by name. */
    public static final Integer MAX_ACCOUNTS = 50;
    private static final String APPROVED = 'Approved';
    private static final String COMPANY_TEAM = 'Company Team';

    /**
     * Reads one Team Day Request.
     * @param requestId the request
     * @return the request, or null when the running user cannot see it or it was removed
     */
    public PW_Team_Day_Request__c requestById(Id requestId) {
        List<PW_Team_Day_Request__c> found = [
            SELECT
                Id,
                PW_Company_Name__c,
                PW_Requester_Name__c,
                PW_Requester_Email__c,
                PW_Headcount__c,
                PW_Earliest_Date__c,
                PW_Latest_Date__c,
                PW_Interests__c,
                PW_Status__c,
                PW_Event__c,
                PW_Program__c,
                PW_Account__c
            FROM PW_Team_Day_Request__c
            WHERE Id = :requestId
            WITH USER_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads the Team Day Requests with some statuses, soonest first.
     * @param statuses the statuses
     * @return the requests, at most MAX_REQUESTS
     */
    public List<PW_Team_Day_Request__c> requestsWithStatuses(Set<String> statuses) {
        return [
            SELECT
                Id,
                PW_Company_Name__c,
                PW_Requester_Name__c,
                PW_Requester_Email__c,
                PW_Headcount__c,
                PW_Earliest_Date__c,
                PW_Latest_Date__c,
                PW_Interests__c,
                PW_Status__c,
                PW_Event__c,
                PW_Program__c
            FROM PW_Team_Day_Request__c
            WHERE PW_Status__c IN :statuses
            WITH USER_MODE
            ORDER BY PW_Earliest_Date__c ASC NULLS LAST, CreatedDate ASC, Id ASC
            LIMIT :MAX_REQUESTS
        ];
    }

    /**
     * Reads the closed dates from one day to another that close every location, or one of some programs.
     * @param firstDay the first day
     * @param lastDay the last day
     * @param programIds the programs whose own closed dates count
     * @return the closed dates, earliest first
     */
    public List<PW_Closed_Date__c> closedDatesBetween(Date firstDay, Date lastDay, Set<Id> programIds) {
        return [
            SELECT Id, Name, PW_Date__c, PW_Reason__c, PW_Program__c
            FROM PW_Closed_Date__c
            WHERE
                PW_Date__c >= :firstDay
                AND PW_Date__c <= :lastDay
                AND ((PW_Program__c = NULL
                AND PW_Location__c = NULL)
                OR PW_Program__c IN :programIds)
            WITH USER_MODE
            ORDER BY PW_Date__c ASC, Id ASC
        ];
    }

    /**
     * Reads a role when it belongs to a program.
     * @param roleId the role
     * @param programId the program it must belong to
     * @return the role, or null when it is not in the program or the user cannot see it
     */
    public PW_Role__c roleInProgram(Id roleId, Id programId) {
        List<PW_Role__c> found = [
            SELECT Id, PW_Program__c
            FROM PW_Role__c
            WHERE Id = :roleId AND PW_Program__c = :programId
            WITH USER_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Reads the Accounts that could be a request's company: the one it names and those with the
     * company's name, oldest first.
     * @param accountId the Account the request already names; may be null
     * @param companyName the company name typed on the form
     * @return the Accounts the running user can see, at most MAX_ACCOUNTS
     */
    public List<Account> companyAccounts(Id accountId, String companyName) {
        return [
            SELECT Id, Name, PW_Is_Corporate_Partner__c
            FROM Account
            WHERE Id = :accountId OR Name = :companyName
            WITH USER_MODE
            ORDER BY CreatedDate ASC, Id ASC
            LIMIT :MAX_ACCOUNTS
        ];
    }

    /**
     * Reads the Company Team group already kept for an Account.
     * @param accountId the Account
     * @return the group, or null when there is none
     */
    public PW_Volunteer_Group__c companyTeam(Id accountId) {
        List<PW_Volunteer_Group__c> found = [
            SELECT Id
            FROM PW_Volunteer_Group__c
            WHERE PW_Account__c = :accountId AND PW_Group_Type__c = :COMPANY_TEAM
            WITH USER_MODE
            ORDER BY CreatedDate ASC, Id ASC
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Sums approved Time Entry hours per corporate partner and person, from one day to another.
     * @param firstDay the first day
     * @param lastDay the last day
     * @return rows with accountId, contactId, and hours
     */
    public List<AggregateResult> timeEntryHours(Date firstDay, Date lastDay) {
        return [
            SELECT PW_Contact__r.AccountId accountId, PW_Contact__c contactId, SUM(PW_Hours__c) hours
            FROM PW_Time_Entry__c
            WHERE
                PW_Status__c = :APPROVED
                AND PW_Date__c >= :firstDay
                AND PW_Date__c <= :lastDay
                AND PW_Contact__r.Account.PW_Is_Corporate_Partner__c = TRUE
            WITH USER_MODE
            GROUP BY PW_Contact__r.AccountId, PW_Contact__c
        ];
    }

    /**
     * Sums approved shift hours (recorded on the Assignment at check-out) per corporate partner and
     * person, for shifts that start from one moment up to another.
     * @param startsFrom the earliest shift start
     * @param startsBefore the shift start every counted shift is before
     * @return rows with accountId, contactId, and hours
     */
    public List<AggregateResult> assignmentHours(Datetime startsFrom, Datetime startsBefore) {
        return [
            SELECT PW_Contact__r.AccountId accountId, PW_Contact__c contactId, SUM(PW_Hours__c) hours
            FROM PW_Assignment__c
            WHERE
                PW_Hours_Status__c = :APPROVED
                AND PW_Hours__c != NULL
                AND PW_Shift__r.PW_Start__c >= :startsFrom
                AND PW_Shift__r.PW_Start__c < :startsBefore
                AND PW_Contact__r.Account.PW_Is_Corporate_Partner__c = TRUE
            WITH USER_MODE
            GROUP BY PW_Contact__r.AccountId, PW_Contact__c
        ];
    }

    /**
     * Reads corporate partner Accounts with their matching terms.
     * @param accountIds the Accounts
     * @return the Accounts by Id
     */
    public Map<Id, Account> partners(Set<Id> accountIds) {
        return new Map<Id, Account>(
            [
                SELECT Id, Name, PW_Matching_Rate__c, PW_Annual_Match_Cap__c
                FROM Account
                WHERE Id IN :accountIds
                WITH USER_MODE
            ]
        );
    }
}
