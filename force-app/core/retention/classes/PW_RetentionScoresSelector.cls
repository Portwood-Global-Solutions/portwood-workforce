/**
 * Queries for the Scores part of the Retention service: at-risk volunteers, the assignments, time
 * entries, and gifts that the scores come from, and the volunteers each job pass works on. Every
 * query runs in user mode with bind variables.
 */
public inherited sharing class PW_RetentionScoresSelector {
    /** The most volunteers one scoring or donor pass reads. */
    public static final Integer PAGE = 200;
    /** The most volunteers one lifecycle pass moves each way. */
    public static final Integer LIFECYCLE_PAGE = 2000;
    /** Assignment statuses that count toward reliability. */
    public static final Set<String> COUNTED = new Set<String>{ 'Completed', 'No Show', 'Cancelled' };

    private static final String COMPLETED = 'Completed';
    private static final String CANCELLED = 'Cancelled';
    private static final String RECEIVED = 'Received';
    private static final Integer MAX_ASSIGNMENTS = 40000;

    /**
     * Volunteers at some lapse risks, optionally only those in some programs or a chapter.
     * @param risks the lapse risks to list
     * @param filter its programs (when not empty, only people with an assignment in one), its
     *     chapter (when not null, only people in it), and how many, already checked
     * @return the volunteers, highest risk first, then longest since they served
     */
    public List<Contact> atRisk(Set<String> risks, PW_RiskFilterDto filter) {
        Set<Id> programIds = new Set<Id>(filter.programIds ?? new List<Id>());
        programIds.remove(null);
        Id chapterId = filter.chapterId;
        Integer limitCount = filter.limitCount;
        String soql =
            'SELECT Id, Name, PW_Reliability_Score__c, PW_Lapse_Risk__c, PW_Last_Shift_Date__c, ' +
            'PW_Last_Nudged_On__c, PW_No_Show_Count__c FROM Contact WHERE PW_Lapse_Risk__c IN :risks';
        if (!programIds.isEmpty()) {
            soql += ' AND Id IN (SELECT PW_Contact__c FROM PW_Assignment__c WHERE PW_Shift__r.PW_Role__r.PW_Program__c IN :programIds)';
        }
        if (chapterId != null) {
            soql += ' AND PW_Chapter__c = :chapterId';
        }
        soql += ' ORDER BY PW_Lapse_Risk__c DESC, PW_Last_Shift_Date__c ASC NULLS LAST, Name ASC LIMIT :limitCount';
        return (List<Contact>) Database.queryWithBinds(
            soql,
            new Map<String, Object>{
                'risks' => risks,
                'programIds' => programIds,
                'chapterId' => chapterId,
                'limitCount' => limitCount
            },
            AccessLevel.USER_MODE
        );
    }

    /**
     * How many late cancellations each person has on shifts since a moment.
     * @param contactIds the people
     * @param since the start of the reliability window
     * @return late cancellations by Contact Id
     */
    public Map<Id, Integer> cancellationsSince(Set<Id> contactIds, Datetime since) {
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT PW_Contact__c person, COUNT(Id) total
            FROM PW_Assignment__c
            WHERE PW_Contact__c IN :contactIds AND PW_Status__c = :CANCELLED AND PW_Shift__r.PW_Start__c >= :since
            WITH USER_MODE
            GROUP BY PW_Contact__c
        ]) {
            counts.put((Id) row.get('person'), (Integer) row.get('total'));
        }
        return counts;
    }

    /**
     * The counted assignments of some people on shifts since a moment.
     * @param contactIds the people
     * @param since the start of the reliability window
     * @return the assignments, with their shift's start
     */
    public List<PW_Assignment__c> countedSince(Set<Id> contactIds, Datetime since) {
        return [
            SELECT PW_Contact__c, PW_Status__c, PW_Cancelled_On__c, PW_Shift__r.PW_Start__c
            FROM PW_Assignment__c
            WHERE PW_Contact__c IN :contactIds AND PW_Status__c IN :COUNTED AND PW_Shift__r.PW_Start__c >= :since
            WITH USER_MODE
            LIMIT :MAX_ASSIGNMENTS
        ];
    }

    /**
     * When each person last served: their latest Completed shift.
     * @param contactIds the people
     * @return the latest shift start by Contact Id
     */
    public Map<Id, Datetime> lastCompletedShift(Set<Id> contactIds) {
        Map<Id, Datetime> latest = new Map<Id, Datetime>();
        for (AggregateResult row : [
            SELECT PW_Contact__c person, MAX(PW_Shift__r.PW_Start__c) lastStart
            FROM PW_Assignment__c
            WHERE PW_Contact__c IN :contactIds AND PW_Status__c = :COMPLETED
            WITH USER_MODE
            GROUP BY PW_Contact__c
        ]) {
            latest.put((Id) row.get('person'), (Datetime) row.get('lastStart'));
        }
        return latest;
    }

    /**
     * When each person last logged time.
     * @param contactIds the people
     * @return the latest time entry date by Contact Id
     */
    public Map<Id, Date> lastTimeEntry(Set<Id> contactIds) {
        Map<Id, Date> latest = new Map<Id, Date>();
        for (AggregateResult row : [
            SELECT PW_Contact__c person, MAX(PW_Date__c) lastDate
            FROM PW_Time_Entry__c
            WHERE PW_Contact__c IN :contactIds
            WITH USER_MODE
            GROUP BY PW_Contact__c
        ]) {
            latest.put((Id) row.get('person'), (Date) row.get('lastDate'));
        }
        return latest;
    }

    /**
     * Active volunteers whose last shift is before a day.
     * @param cutoff the day
     * @return up to 2,000 volunteers
     */
    public List<Contact> lapsedActive(Date cutoff) {
        return [
            SELECT Id
            FROM Contact
            WHERE PW_Volunteer_Status__c = 'Active' AND PW_Last_Shift_Date__c < :cutoff
            WITH USER_MODE
            LIMIT :LIFECYCLE_PAGE
        ];
    }

    /**
     * Inactive volunteers whose last shift is on or after a day.
     * @param cutoff the day
     * @return up to 2,000 volunteers
     */
    public List<Contact> returnedInactive(Date cutoff) {
        return [
            SELECT Id
            FROM Contact
            WHERE PW_Volunteer_Status__c = 'Inactive' AND PW_Last_Shift_Date__c >= :cutoff
            WITH USER_MODE
            LIMIT :LIFECYCLE_PAGE
        ];
    }

    /**
     * People to nudge, with what decides whether they can be reached.
     * @param contactIds the people
     * @return the people by Id
     */
    public Map<Id, Contact> nudgeTargets(Set<Id> contactIds) {
        return new Map<Id, Contact>(
            [
                SELECT Id, Email, PW_Email_Opt_In__c, HasOptedOutOfEmail
                FROM Contact
                WHERE Id IN :contactIds
                WITH USER_MODE
                LIMIT :PAGE
            ]
        );
    }

    /**
     * Each person's latest gift from every source that is installed: received Portwood gifts, won
     * NPSP donations, and paid Nonprofit Cloud gifts. NPSP and Nonprofit Cloud are read dynamically,
     * and only when their objects exist.
     * @param contactIds the people
     * @return the latest gift date by Contact Id, by source, in the order Portwood, NPSP, Nonprofit Cloud
     */
    public Map<String, Map<Id, Date>> lastGiftBySource(Set<Id> contactIds) {
        Map<String, Map<Id, Date>> bySource = new Map<String, Map<Id, Date>>{
            'Portwood' => lastPortwoodGift(contactIds),
            'NPSP' => new Map<Id, Date>(),
            'Nonprofit Cloud' => new Map<Id, Date>()
        };
        if (hasNpsp()) {
            bySource.put('NPSP', lastNpspGift(contactIds));
        }
        if (hasNonprofitCloud()) {
            bySource.put('Nonprofit Cloud', lastNonprofitCloudGiftOf(contactIds));
        }
        return bySource;
    }

    private Map<Id, Date> lastNonprofitCloudGiftOf(Set<Id> contactIds) {
        List<Contact> people = accountsOf(contactIds);
        Set<Id> accountIds = new Set<Id>();
        for (Contact person : people) {
            accountIds.add(person.AccountId);
        }
        accountIds.remove(null);
        Map<Id, Date> byAccount = accountIds.isEmpty() ? new Map<Id, Date>() : lastNonprofitCloudGift(accountIds);
        Map<Id, Date> byContact = new Map<Id, Date>();
        for (Contact person : people) {
            if (byAccount.containsKey(person.AccountId)) {
                byContact.put(person.Id, byAccount.get(person.AccountId));
            }
        }
        return byContact;
    }

    private static Boolean hasNpsp() {
        return Opportunity.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
            .fields.getMap()
            .containsKey('npsp__primary_contact__c');
    }

    private static Boolean hasNonprofitCloud() {
        return Type.forName('Schema', 'GiftTransaction') != null;
    }

    /**
     * Each person's latest received Portwood gift.
     * @param contactIds the people
     * @return the latest gift date by Contact Id
     */
    public Map<Id, Date> lastPortwoodGift(Set<Id> contactIds) {
        Map<Id, Date> latest = new Map<Id, Date>();
        for (AggregateResult row : [
            SELECT PW_Contact__c person, MAX(PW_Gift_Date__c) lastDate
            FROM PW_Gift__c
            WHERE PW_Contact__c IN :contactIds AND PW_Status__c = :RECEIVED
            WITH USER_MODE
            GROUP BY PW_Contact__c
        ]) {
            latest.put((Id) row.get('person'), (Date) row.get('lastDate'));
        }
        return latest;
    }

    /**
     * Each person's latest won NPSP donation, read dynamically because NPSP may not be installed.
     * The caller checks that npsp__Primary_Contact__c exists first.
     * @param contactIds the people
     * @return the latest close date by Contact Id
     */
    public Map<Id, Date> lastNpspGift(Set<Id> contactIds) {
        return latestByKey(
            'SELECT npsp__Primary_Contact__c person, MAX(CloseDate) lastDate FROM Opportunity ' +
            'WHERE npsp__Primary_Contact__c IN :keys AND IsWon = TRUE GROUP BY npsp__Primary_Contact__c',
            contactIds
        );
    }

    /**
     * Each donor account's latest paid Nonprofit Cloud gift, read dynamically because Nonprofit Cloud
     * may not be installed. The caller checks that GiftTransaction exists first.
     * @param accountIds the people's accounts
     * @return the latest transaction date by Account Id
     */
    public Map<Id, Date> lastNonprofitCloudGift(Set<Id> accountIds) {
        return latestByKey(
            'SELECT DonorId person, MAX(TransactionDate) lastDate FROM GiftTransaction ' +
            'WHERE DonorId IN :keys AND Status = \'Paid\' GROUP BY DonorId',
            accountIds
        );
    }

    /**
     * The people's accounts.
     * @param contactIds the people
     * @return the people with their AccountId
     */
    public List<Contact> accountsOf(Set<Id> contactIds) {
        return [SELECT Id, AccountId FROM Contact WHERE Id IN :contactIds WITH USER_MODE LIMIT :PAGE];
    }

    /**
     * The next volunteers for a job pass, by Id.
     * @param afterId the last Id of the previous pass, or null
     * @return up to 200 Active or Inactive volunteers
     */
    public List<Contact> volunteersAfter(Id afterId) {
        Set<String> statuses = new Set<String>{ 'Active', 'Inactive' };
        if (afterId == null) {
            return [
                SELECT Id
                FROM Contact
                WHERE PW_Volunteer_Status__c IN :statuses
                WITH USER_MODE
                ORDER BY Id
                LIMIT :PAGE
            ];
        }
        return [
            SELECT Id
            FROM Contact
            WHERE PW_Volunteer_Status__c IN :statuses AND Id > :afterId
            WITH USER_MODE
            ORDER BY Id
            LIMIT :PAGE
        ];
    }

    private static Map<Id, Date> latestByKey(String soql, Set<Id> keys) {
        Map<Id, Date> latest = new Map<Id, Date>();
        for (
            AggregateResult row : (List<AggregateResult>) Database.queryWithBinds(
                soql,
                new Map<String, Object>{ 'keys' => keys },
                AccessLevel.USER_MODE
            )
        ) {
            latest.put((Id) row.get('person'), (Date) row.get('lastDate'));
        }
        return latest;
    }
}
