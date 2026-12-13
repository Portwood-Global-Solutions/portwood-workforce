/**
 * Staff reads for the compliance summary, in user mode: the people asked about, the active
 * requirements, and each person's waiver signatures, credentials, and background checks. Object,
 * field, and sharing access are enforced for the running user. A record type the user may not read
 * at all (a coordinator cannot see background checks) is left out of the summary rather than
 * failing the call.
 *
 * The query text lives here as constants so the portal's system-mode reads in
 * PW_EligibilityComplianceSystem run exactly the same queries. Every value is a bind.
 */
public inherited sharing class PW_EligibilityComplianceSelector {
    /** Most rows read from one source in one call. */
    public static final Integer MAX_ROWS = 10000;

    /** The requirement types a person meets on their own record. */
    public static final Set<String> SUMMARY_TYPES = new Set<String>{
        PW_EligibilityComplianceService.TYPE_WAIVER,
        PW_EligibilityComplianceService.TYPE_TRAINING,
        PW_EligibilityComplianceService.TYPE_OUTSIDE_CARD,
        PW_EligibilityComplianceService.TYPE_BACKGROUND_CHECK
    };

    /**
     * Statuses that say something about a person: Valid, Pending, and Expired signatures and
     * credentials, and every background check status but Cancelled. Revoked signatures, Failed
     * credentials, and Cancelled checks do not count.
     */
    public static final Set<String> COUNTED_STATUSES = new Set<String>{
        'Valid',
        'Pending',
        'Expired',
        'Clear',
        'Consent Needed',
        'Requested',
        'In Progress',
        'Needs Review'
    };

    /** The active requirements the summary covers, by name. */
    public static final String REQUIREMENT_QUERY =
        'SELECT Id, Name, PW_Requirement_Type__c, PW_Blocking__c, PW_Waiver_Template__c, ' +
        'PW_Waiver_Template__r.PW_Series__c, PW_Course__c, PW_Qualification_Name__c ' +
        'FROM PW_Requirement__c WHERE PW_Active__c = TRUE AND PW_Requirement_Type__c IN :types ' +
        'ORDER BY Name ASC, Id ASC LIMIT 200';

    /** Waiver signatures for some people. */
    public static final String WAIVER_QUERY =
        'SELECT Id, PW_Contact__c, PW_Waiver_Template__c, PW_Waiver_Template__r.PW_Series__c, ' +
        'PW_Status__c, PW_Expires_On__c FROM PW_Waiver_Acceptance__c ' +
        'WHERE PW_Contact__c IN :contactIds AND PW_Status__c IN :statuses ORDER BY Id ASC LIMIT :maxRows';

    /** Credentials (qualifications) for some people. */
    public static final String QUALIFICATION_QUERY =
        'SELECT Id, PW_Contact__c, PW_Qualification_Type__c, PW_Qualification_Name__c, PW_Course__c, ' +
        'PW_Status__c, PW_Expires_On__c FROM PW_Qualification__c ' +
        'WHERE PW_Contact__c IN :contactIds AND PW_Status__c IN :statuses ORDER BY Id ASC LIMIT :maxRows';

    /** Background checks for some people. */
    public static final String CHECK_QUERY =
        'SELECT Id, PW_Contact__c, PW_Status__c, PW_Expires_On__c FROM PW_Background_Check__c ' +
        'WHERE PW_Contact__c IN :contactIds AND PW_Status__c IN :statuses ORDER BY Id ASC LIMIT :maxRows';

    /**
     * Reads everything a summary needs for some people, as the running user sees it.
     * @param contactIds the people
     * @return the records; people the user cannot see are left out
     * @throws PW_Exception.NotAuthorizedException when the user cannot read Contacts or Requirements
     */
    public PW_EligibilityComplianceService.ComplianceRecords selectForPeople(Set<Id> contactIds) {
        if (!Schema.SObjectType.Contact.isAccessible() || !Schema.SObjectType.PW_Requirement__c.isAccessible()) {
            throw PW_Exception.notAuthorized('The user cannot read people or requirements');
        }
        PW_EligibilityComplianceService.ComplianceRecords records = new PW_EligibilityComplianceService.ComplianceRecords();
        records.contactIds = new Map<Id, Contact>(
                [SELECT Id FROM Contact WHERE Id IN :contactIds WITH USER_MODE ORDER BY Id ASC LIMIT 200]
            )
            .keySet();
        if (!records.contactIds.isEmpty()) {
            records.requirements = (List<PW_Requirement__c>) query(REQUIREMENT_QUERY, requirementBinds());
        }
        if (!records.requirements.isEmpty()) {
            records.evidence.addAll(
                readIfAllowed(PW_Waiver_Acceptance__c.SObjectType, WAIVER_QUERY, records.contactIds)
            );
            records.evidence.addAll(
                readIfAllowed(PW_Qualification__c.SObjectType, QUALIFICATION_QUERY, records.contactIds)
            );
            records.evidence.addAll(readIfAllowed(PW_Background_Check__c.SObjectType, CHECK_QUERY, records.contactIds));
        }
        return records;
    }

    // A record type the user may not read at all is left out of the summary.
    private static List<SObject> readIfAllowed(Schema.SObjectType objectType, String soql, Set<Id> contactIds) {
        if (!objectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible()) {
            return new List<SObject>();
        }
        return query(soql, personBinds(contactIds));
    }

    /**
     * Binds for the requirement query.
     * @return the binds
     */
    public static Map<String, Object> requirementBinds() {
        return new Map<String, Object>{ 'types' => SUMMARY_TYPES };
    }

    /**
     * Binds for a per-person query.
     * @param contactIds the people
     * @return the binds
     */
    public static Map<String, Object> personBinds(Set<Id> contactIds) {
        return new Map<String, Object>{
            'contactIds' => contactIds,
            'statuses' => COUNTED_STATUSES,
            'maxRows' => MAX_ROWS
        };
    }

    private static List<SObject> query(String soql, Map<String, Object> binds) {
        return Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
    }
}
