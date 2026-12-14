/**
 * Staff queries for service requirements: the requirements themselves, the Contacts they belong
 * to, the Approved hours tied to each, and their verification letter files. Every query runs in user
 * mode with bind variables, so object, field, and sharing access are those of the running user.
 */
public inherited sharing class PW_GroupsRequirementsSelector {
    private static final String APPROVED = 'Approved';

    /**
     * Reads the Contacts staff name.
     * @param contactIds the Contact Ids
     * @return the Contacts the running user can see, by Id
     */
    public Map<Id, Contact> contactsById(Set<Id> contactIds) {
        return new Map<Id, Contact>([SELECT Id, Name FROM Contact WHERE Id IN :contactIds WITH USER_MODE]);
    }

    /**
     * Reads requirements by Id.
     * @param requirementIds the requirement Ids
     * @return the requirements the running user can see
     */
    public List<PW_Service_Requirement__c> requirementsById(Set<Id> requirementIds) {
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
                CreatedDate
            FROM PW_Service_Requirement__c
            WHERE Id IN :requirementIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads the requirements of some people, soonest due first.
     * @param contactIds the people
     * @return their requirements the running user can see
     */
    public List<PW_Service_Requirement__c> requirementsForContacts(Set<Id> contactIds) {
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
                CreatedDate
            FROM PW_Service_Requirement__c
            WHERE PW_Contact__c IN :contactIds
            WITH USER_MODE
            ORDER BY PW_Due_Date__c ASC NULLS LAST, Id ASC
        ];
    }

    /**
     * Adds up the Approved Time Entry hours tied to each requirement.
     * @param requirementIds the requirement Ids
     * @return the hours by requirement; a requirement with none is missing
     */
    public Map<Id, Decimal> approvedHours(Set<Id> requirementIds) {
        Map<Id, Decimal> hours = new Map<Id, Decimal>();
        for (AggregateResult row : [
            SELECT PW_Service_Requirement__c requirementId, SUM(PW_Hours__c) total
            FROM PW_Time_Entry__c
            WHERE PW_Service_Requirement__c IN :requirementIds AND PW_Status__c = :APPROVED
            WITH USER_MODE
            GROUP BY PW_Service_Requirement__c
        ]) {
            hours.put((Id) row.get('requirementId'), (Decimal) row.get('total'));
        }
        return hours;
    }

    /**
     * Reads the letter files staff may download.
     * @param versionIds ContentVersion Ids from Letter File ID
     * @return the files the running user can see, by Id
     */
    public Map<Id, ContentVersion> lettersById(Set<Id> versionIds) {
        return new Map<Id, ContentVersion>(
            [SELECT Id, Title, FileExtension FROM ContentVersion WHERE Id IN :versionIds WITH USER_MODE]
        );
    }
}
