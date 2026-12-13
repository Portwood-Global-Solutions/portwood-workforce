/**
 * Every query the eligibility checks run. Each query is named by a `Query` value and takes its
 * values through binds. The selector runs them in user mode; `PW_EligibilityChecksSystem` runs the
 * same named queries in system mode for the portal, so the query text lives only here. `load` fills
 * `PW_EligibilityFacts` with at most eight queries, skipping those no requirement or check needs.
 */
public inherited sharing class PW_EligibilityChecksSelector implements Reader {
    /** The queries the checks run. */
    public enum Query {
        SHIFTS,
        ROLES,
        REQUIREMENTS,
        CONTACTS,
        WAIVERS,
        CREDENTIALS,
        SKILLS,
        BACKGROUND_CHECKS,
        BOOKINGS,
        SCREENINGS,
        INVITES
    }

    private static final List<String> PROOF_TYPES = new List<String>{
        'Training',
        'Certification',
        'License',
        'Other',
        'Background Check'
    };
    private static final List<String> BOOKED_STATUSES = new List<String>{ 'Requested', 'Confirmed', 'Checked In' };
    private static final List<String> OPEN_SCREENING_STATUSES = new List<String>{
        'Not Started',
        'In Progress',
        'Failed'
    };
    private static final String OVERLAP_CHECK = 'PW_OverlapEligibilityCheck';
    private static final String STATUS_CHECK = 'PW_StatusEligibilityCheck';
    private static final List<Query> NO_QUERIES = new List<Query>();
    private static final Map<String, List<Query>> QUERIES_BY_REQUIREMENT_TYPE = new Map<String, List<Query>>{
        'Waiver' => new List<Query>{ Query.WAIVERS },
        'Skill' => new List<Query>{ Query.SKILLS },
        'Training' => new List<Query>{ Query.CREDENTIALS },
        'Certification' => new List<Query>{ Query.CREDENTIALS },
        'Background Check' => new List<Query>{ Query.CREDENTIALS, Query.BACKGROUND_CHECKS }
    };

    private static final Map<Query, String> SOQL = new Map<Query, String>{
        Query.SHIFTS => 'SELECT Id, PW_Role__c, PW_Start__c, PW_End__c, PW_Status__c, PW_Open_Spots__c, PW_Open_Ended__c,' +
        ' PW_Visibility__c, PW_Role__r.PW_Minimum_Age__c, PW_Role__r.PW_Worker_Type__c, PW_Role__r.PW_Visibility__c,' +
        ' PW_Role__r.PW_Program__c, PW_Role__r.PW_Program__r.PW_Visibility__c' +
        ' FROM PW_Shift__c WHERE Id IN :shiftIds ORDER BY PW_Start__c ASC, Id ASC',
        Query.ROLES => 'SELECT Id, PW_Minimum_Age__c, PW_Worker_Type__c FROM PW_Role__c WHERE Id IN :roleIds ORDER BY Id ASC',
        Query.REQUIREMENTS => 'SELECT Id, PW_Role__c, PW_Requirement__c, PW_Requirement__r.Id, PW_Requirement__r.PW_Requirement_Type__c,' +
        ' PW_Requirement__r.PW_Waiver_Template__c, PW_Requirement__r.PW_Waiver_Template__r.PW_Requires_Guardian__c,' +
        ' PW_Requirement__r.PW_Course__c, PW_Requirement__r.PW_Skill__c, PW_Requirement__r.PW_Minimum_Age__c,' +
        ' PW_Requirement__r.PW_Qualification_Name__c, PW_Requirement__r.PW_Blocking__c' +
        ' FROM PW_Role_Requirement__c WHERE PW_Role__c IN :roleIds AND PW_Requirement__r.PW_Active__c = TRUE' +
        ' ORDER BY PW_Role__c ASC, Id ASC',
        Query.CONTACTS => 'SELECT Id, Birthdate, PW_Volunteer_Status__c FROM Contact WHERE Id IN :contactIds ORDER BY Id ASC',
        Query.WAIVERS => 'SELECT Id, PW_Contact__c, PW_Waiver_Template__c, PW_Status__c, PW_Expires_On__c, PW_Accepted_By__c,' +
        ' PW_Guardian__c FROM PW_Waiver_Acceptance__c' +
        ' WHERE PW_Contact__c IN :contactIds AND PW_Waiver_Template__c IN :templateIds ORDER BY Id ASC',
        Query.CREDENTIALS => 'SELECT Id, PW_Contact__c, PW_Qualification_Type__c, PW_Qualification_Name__c, PW_Course__c,' +
        ' PW_Status__c, PW_Expires_On__c FROM PW_Qualification__c' +
        ' WHERE PW_Contact__c IN :contactIds AND PW_Qualification_Type__c IN :credentialTypes ORDER BY Id ASC',
        Query.SKILLS => 'SELECT Id, PW_Contact__c, PW_Skill__c FROM PW_Volunteer_Skill__c' +
        ' WHERE PW_Contact__c IN :contactIds AND PW_Skill__c IN :skillIds ORDER BY Id ASC',
        Query.BACKGROUND_CHECKS => 'SELECT Id, PW_Contact__c, PW_Status__c, PW_Expires_On__c FROM PW_Background_Check__c' +
        ' WHERE PW_Contact__c IN :contactIds ORDER BY Id ASC',
        Query.BOOKINGS => 'SELECT Id, PW_Contact__c, PW_Shift__c, PW_Shift__r.PW_Start__c, PW_Shift__r.PW_End__c' +
        ' FROM PW_Assignment__c WHERE PW_Contact__c IN :contactIds AND PW_Status__c IN :bookedStatuses' +
        ' AND PW_Shift__r.PW_Start__c < :latestEnd AND PW_Shift__r.PW_End__c > :earliestStart ORDER BY Id ASC',
        Query.SCREENINGS => 'SELECT Id, PW_Contact__c, PW_Status__c FROM PW_Volunteer_Screening__c' +
        ' WHERE PW_Contact__c IN :contactIds AND PW_Status__c IN :openStatuses' +
        ' AND PW_Contact__r.PW_Volunteer_Status__c IN :newcomerStatuses ORDER BY Id ASC',
        Query.INVITES => 'SELECT Id, PW_Contact__c, PW_Program__c, PW_Role__c, PW_Shift__c FROM PW_Invite__c' +
        ' WHERE PW_Contact__c IN :contactIds' +
        ' AND (PW_Shift__c IN :shiftIds OR PW_Role__c IN :roleIds OR PW_Program__c IN :programIds) ORDER BY Id ASC'
    };

    /**
     * Runs one named query.
     */
    public interface Reader {
        /**
         * Runs a named query with its binds.
         * @param name the query
         * @param binds the values the query binds, by name
         * @return the records
         */
        List<SObject> read(Query name, Map<String, Object> binds);
    }

    /**
     * The text of a named query. Every value comes in through binds.
     * @param name the query
     * @return the SOQL
     */
    public static String soql(Query name) {
        return SOQL.get(name);
    }

    /**
     * Runs a named query as the running user: object, field, and sharing rules all apply. Only
     * safety officers may open Background Check records, so for anyone else that one query reads
     * just each check's status and expiry through `PW_EligibilityChecksSystem`, for people the user
     * can already see, so a coordinator can tell whether someone is cleared without seeing why.
     * @param name the query
     * @param binds the values the query binds, by name
     * @return the records the user may see
     */
    public List<SObject> read(Query name, Map<String, Object> binds) {
        if (
            name == Query.BACKGROUND_CHECKS &&
            !PW_Background_Check__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible()
        ) {
            return new PW_EligibilityChecksSystem().read(name, binds);
        }
        return Database.queryWithBinds(soql(name), binds, AccessLevel.USER_MODE);
    }

    /**
     * Reads everything the checks need for the facts' targets, skipping the queries no requirement
     * or check calls for.
     * @param facts the targets to load for; filled in place
     * @param reader user mode (the selector) or system mode (the portal)
     * @param checkClasses the class names of the checks that will run
     */
    public static void load(PW_EligibilityFacts facts, Reader reader, Set<String> checkClasses) {
        Set<Id> contactIds = new Set<Id>();
        Set<Id> roleIds = new Set<Id>();
        for (PW_EligibilityFacts.Target target : facts.targets) {
            contactIds.add(target.contactId);
            roleIds.add(target.roleId);
        }
        Set<Id> templateIds = new Set<Id>();
        Set<Id> skillIds = new Set<Id>();
        Map<String, Object> binds = new Map<String, Object>{
            'contactIds' => contactIds,
            'roleIds' => roleIds,
            'templateIds' => templateIds,
            'skillIds' => skillIds,
            'credentialTypes' => PROOF_TYPES,
            'openStatuses' => OPEN_SCREENING_STATUSES,
            'newcomerStatuses' => PW_StatusEligibilityCheck.NEWCOMER_STATUSES,
            'bookedStatuses' => BOOKED_STATUSES
        };
        Set<Query> needed = new Set<Query>();
        for (SObject row : reader.read(Query.REQUIREMENTS, binds)) {
            PW_Requirement__c requirement = ((PW_Role_Requirement__c) row).PW_Requirement__r;
            facts.addRequirement((Id) row.get('PW_Role__c'), requirement);
            needed.addAll(QUERIES_BY_REQUIREMENT_TYPE.get(requirement.PW_Requirement_Type__c) ?? NO_QUERIES);
            templateIds.add(requirement.PW_Waiver_Template__c);
            skillIds.add(requirement.PW_Skill__c);
        }
        for (SObject row : reader.read(Query.CONTACTS, binds)) {
            facts.contacts.put(row.Id, (Contact) row);
        }
        binds.put('contactIds', facts.contacts.keySet());
        if (checkClasses.contains(STATUS_CHECK)) {
            needed.add(Query.SCREENINGS);
        }
        List<Datetime> window = facts.shiftWindow();
        if (checkClasses.contains(OVERLAP_CHECK) && !window.isEmpty()) {
            binds.put('earliestStart', window[0]);
            binds.put('latestEnd', window[1]);
            needed.add(Query.BOOKINGS);
        }
        for (Query name : needed) {
            facts.addRows(name, reader.read(name, binds));
        }
    }
}
