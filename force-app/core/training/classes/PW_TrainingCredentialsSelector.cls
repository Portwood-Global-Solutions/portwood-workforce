/**
 * Staff queries of the Credentials part of the Training service. Every query runs in user mode, so
 * a user without Portwood access reads nothing.
 */
public inherited sharing class PW_TrainingCredentialsSelector {
    private static final Integer MAX_ROWS = 2000;

    /**
     * Uploaded credentials waiting for staff: every Pending credential, oldest first.
     * @return the credentials, with the person's name
     */
    public List<PW_Qualification__c> selectPending() {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Qualification_Type__c,
                PW_Qualification_Name__c,
                PW_Status__c,
                PW_Issued_On__c,
                PW_Expires_On__c,
                PW_Proof_File_Id__c
            FROM PW_Qualification__c
            WHERE PW_Status__c = 'Pending'
            WITH USER_MODE
            ORDER BY CreatedDate, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Credentials by Id, with whether the running user may edit each.
     * @param credentialIds the credentials
     * @return the ones the user can see
     */
    public List<PW_Qualification__c> selectForDecision(Set<Id> credentialIds) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Qualification_Type__c,
                PW_Qualification_Name__c,
                PW_Status__c,
                PW_Expires_On__c,
                UserRecordAccess.HasEditAccess
            FROM PW_Qualification__c
            WHERE Id IN :credentialIds
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The proof files the running user may see.
     * @param versionIds ContentVersion Ids
     * @return the files by Id
     */
    public Map<Id, ContentVersion> selectFiles(Set<Id> versionIds) {
        return new Map<Id, ContentVersion>(
            [SELECT Id, Title, FileExtension FROM ContentVersion WHERE Id IN :versionIds WITH USER_MODE LIMIT :MAX_ROWS]
        );
    }
}
