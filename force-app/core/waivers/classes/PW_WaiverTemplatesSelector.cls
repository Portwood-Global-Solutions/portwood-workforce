/**
 * Every query of the Templates part of the Waiver service. Runs in user mode, so a user sees only
 * the waivers, requirements, roles, and signatures their permission sets and sharing allow.
 */
public inherited sharing class PW_WaiverTemplatesSelector {
    private static final String WAIVER = 'Waiver';
    private static final String CLOSED = 'Closed';
    private static final Integer MAX_TEMPLATES = 2000;

    /**
     * One waiver version, with everything the editor shows and publishing needs.
     * @param templateId the version
     * @return the version, or null when it does not exist or the user cannot see it
     */
    public PW_Waiver_Template__c selectTemplate(Id templateId) {
        List<PW_Waiver_Template__c> found = [
            SELECT
                Id,
                Name,
                PW_Series__c,
                PW_Version__c,
                PW_Status__c,
                PW_Body__c,
                PW_Validity_Months__c,
                PW_Requires_Guardian__c,
                PW_Activated_On__c,
                PW_Scope_Json__c
            FROM PW_Waiver_Template__c
            WHERE Id = :templateId
            WITH USER_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Every version of a waiver, newest first.
     * @param series the waiver's Series Code
     * @return the versions, with their status and number
     */
    public List<PW_Waiver_Template__c> selectSeries(String series) {
        return [
            SELECT Id, PW_Status__c, PW_Version__c
            FROM PW_Waiver_Template__c
            WHERE PW_Series__c = :series
            WITH USER_MODE
            ORDER BY PW_Version__c DESC
            LIMIT :MAX_TEMPLATES
        ];
    }

    /**
     * The Waiver requirements of any version of a waiver, with their roles.
     * @param series the waiver's Series Code
     * @return the requirements, oldest first, each with its Role Requirements
     */
    public List<PW_Requirement__c> selectWaiverRequirements(String series) {
        return [
            SELECT Id, PW_Waiver_Template__c, (SELECT Id, PW_Role__c FROM PW_Role_Requirements__r)
            FROM PW_Requirement__c
            WHERE PW_Requirement_Type__c = :WAIVER AND PW_Waiver_Template__r.PW_Series__c = :series
            WITH USER_MODE
            ORDER BY CreatedDate, Id
        ];
    }

    /**
     * The current (not Closed) roles of programs.
     * @param programIds the programs
     * @return the roles
     */
    public List<PW_Role__c> selectCurrentRoles(Set<Id> programIds) {
        return [
            SELECT Id
            FROM PW_Role__c
            WHERE PW_Program__c IN :programIds AND PW_Status__c != :CLOSED
            WITH USER_MODE
        ];
    }

    /**
     * Every waiver version, by name and then version.
     * @return the versions, at most 2000
     */
    public List<PW_Waiver_Template__c> selectAllTemplates() {
        return [
            SELECT
                Id,
                Name,
                PW_Version__c,
                PW_Status__c,
                PW_Body__c,
                PW_Validity_Months__c,
                PW_Requires_Guardian__c,
                PW_Activated_On__c,
                PW_Series__c
            FROM PW_Waiver_Template__c
            WITH USER_MODE
            ORDER BY Name, PW_Series__c, PW_Version__c
            LIMIT :MAX_TEMPLATES
        ];
    }

    /**
     * How many signatures each version has.
     * @param templateIds the versions
     * @return the count per version; a version with none is absent
     */
    public Map<Id, Integer> countSignatures(Set<Id> templateIds) {
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT PW_Waiver_Template__c templateId, COUNT(Id) total
            FROM PW_Waiver_Acceptance__c
            WHERE PW_Waiver_Template__c IN :templateIds
            WITH USER_MODE
            GROUP BY PW_Waiver_Template__c
        ]) {
            counts.put((Id) row.get('templateId'), (Integer) row.get('total'));
        }
        return counts;
    }

    /**
     * The roles each version is required for, through its Waiver requirements.
     * @param templateIds the versions
     * @return the Role Requirements, with the version on the requirement
     */
    public List<PW_Role_Requirement__c> selectRolesRequiring(Set<Id> templateIds) {
        return [
            SELECT PW_Role__c, PW_Requirement__r.PW_Waiver_Template__c
            FROM PW_Role_Requirement__c
            WHERE
                PW_Requirement__r.PW_Waiver_Template__c IN :templateIds
                AND PW_Requirement__r.PW_Requirement_Type__c = :WAIVER
            WITH USER_MODE
        ];
    }

    /**
     * A waiver version's name and status, for sending requests.
     * @param templateId the version
     * @return the version, or null
     */
    public PW_Waiver_Template__c selectForSending(Id templateId) {
        List<PW_Waiver_Template__c> found = [
            SELECT Name, PW_Status__c
            FROM PW_Waiver_Template__c
            WHERE Id = :templateId
            WITH USER_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }
}
