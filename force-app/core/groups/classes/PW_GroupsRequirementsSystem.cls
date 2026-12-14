/**
 * Record access for the portal's service requirement operations: the signed-in volunteer's own
 * requirements, the Approved hours tied to them, and the verification letter file.
 *
 * Why system mode and without sharing: portal requests run as the site guest user (small org mode)
 * or a portal user, who hold no access to Service Requirements, Time Entries, or files by design
 * (see the guest-safe endpoint standards), yet a volunteer must see their own progress and save
 * their letter. Only PW_GroupsRequirementsService calls this class, after PW_IdentityResolver has
 * resolved the session. Every read is filtered by the resolved Contact, or by a requirement Id the
 * service then checks belongs to that Contact, and nothing here returns records to a client.
 */
public without sharing class PW_GroupsRequirementsSystem {
    private static final String APPROVED = 'Approved';

    /**
     * Reads a volunteer's own requirements, soonest due first.
     * @param contactId the signed-in volunteer's Contact
     * @return their requirements
     */
    public static List<PW_Service_Requirement__c> requirementsForContact(Id contactId) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Requirement_Type__c,
                PW_Target_Hours__c,
                PW_Due_Date__c,
                PW_Status__c,
                PW_Letter_File_Id__c,
                PW_Supervisor_Name__c,
                CreatedDate
            FROM PW_Service_Requirement__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY PW_Due_Date__c ASC NULLS LAST, Id ASC
        ];
    }

    /**
     * Reads one requirement by Id, whoever it belongs to, so the service can tell a removed
     * requirement from someone else's.
     * @param requirementId the requirement Id the browser sent
     * @return the requirement, or null when it does not exist
     */
    public static PW_Service_Requirement__c requirementById(Id requirementId) {
        List<PW_Service_Requirement__c> found = [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Requirement_Type__c,
                PW_Target_Hours__c,
                PW_Due_Date__c,
                PW_Status__c,
                PW_Letter_File_Id__c,
                PW_Supervisor_Name__c,
                CreatedDate
            FROM PW_Service_Requirement__c
            WHERE Id = :requirementId
            WITH SYSTEM_MODE
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Adds up the Approved Time Entry hours tied to each of the volunteer's requirements.
     * @param requirementIds requirement Ids already checked to belong to the volunteer
     * @return the hours by requirement; a requirement with none is missing
     */
    public static Map<Id, Decimal> approvedHours(Set<Id> requirementIds) {
        Map<Id, Decimal> hours = new Map<Id, Decimal>();
        for (AggregateResult row : [
            SELECT PW_Service_Requirement__c requirementId, SUM(PW_Hours__c) total
            FROM PW_Time_Entry__c
            WHERE PW_Service_Requirement__c IN :requirementIds AND PW_Status__c = :APPROVED
            WITH SYSTEM_MODE
            GROUP BY PW_Service_Requirement__c
        ]) {
            hours.put((Id) row.get('requirementId'), (Decimal) row.get('total'));
        }
        return hours;
    }

    /**
     * Reads a letter file with its content.
     * @param versionId the requirement's Letter File ID
     * @return the file, or null when it is gone
     */
    public static ContentVersion letterVersion(Id versionId) {
        List<ContentVersion> found = [
            SELECT Id, Title, PathOnClient, VersionData
            FROM ContentVersion
            WHERE Id = :versionId
            WITH SYSTEM_MODE
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Saves a new letter on its requirement and marks the requirement Met.
     * @param requirement the requirement, already checked to belong to the volunteer
     * @param letter the unsaved file, with FirstPublishLocationId set to the requirement
     */
    public static void saveLetter(PW_Service_Requirement__c requirement, ContentVersion letter) {
        Database.insert(letter, AccessLevel.SYSTEM_MODE);
        Database.update(
            new PW_Service_Requirement__c(
                Id = requirement.Id,
                PW_Letter_File_Id__c = letter.Id,
                PW_Status__c = requirement.PW_Status__c
            ),
            AccessLevel.SYSTEM_MODE
        );
    }
}
