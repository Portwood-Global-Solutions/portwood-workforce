/**
 * Every query on Wizard Drafts (PW_Wizard_Draft__c) for the Setup Drafts service. Queries run in
 * user mode, so a user reads only the drafts their sharing and field access allow.
 */
public inherited sharing class PW_SetupDraftsSelector {
    /** The most drafts Home lists at once. */
    @TestVisible
    private static final Integer MAX_DRAFTS = 50;

    /**
     * Reads drafts by Id, with their owner's name.
     * @param draftIds the drafts to read
     * @return the drafts the running user can see
     */
    public List<PW_Wizard_Draft__c> selectByIds(Set<Id> draftIds) {
        return [
            SELECT Id, PW_Wizard_Name__c, PW_Title__c, PW_Step__c, PW_State_Json__c, LastModifiedDate, Owner.Name
            FROM PW_Wizard_Draft__c
            WHERE Id IN :draftIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads the unfinished staff wizards for Home, newest first. Drafts that belong to a portal
     * person, or whose clean-up date has passed, are left out.
     * @param today the day drafts expire on or after to still count
     * @return the drafts the running user can see
     */
    public List<PW_Wizard_Draft__c> selectOpenStaffDrafts(Date today) {
        return [
            SELECT Id, PW_Wizard_Name__c, PW_Title__c, PW_Step__c, PW_State_Json__c, LastModifiedDate, Owner.Name
            FROM PW_Wizard_Draft__c
            WHERE PW_Contact__c = NULL AND (PW_Expires_On__c = NULL OR PW_Expires_On__c >= :today)
            WITH USER_MODE
            ORDER BY LastModifiedDate DESC, CreatedDate DESC, Id DESC
            LIMIT :MAX_DRAFTS
        ];
    }
}
