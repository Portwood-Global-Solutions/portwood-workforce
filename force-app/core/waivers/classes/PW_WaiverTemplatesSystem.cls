/**
 * Without sharing, in system mode, because Text Hash (PW_Body_Digest__c) and Activated On
 * (PW_Activated_On__c) are system-managed: every permission set reads them and none edits them. The
 * only caller, PW_WaiverTemplatesPublish, first checks in user mode that the user may edit Waiver
 * Templates and can see the version. This class then stamps the published version and retires the
 * version it replaces, and nothing else.
 */
public without sharing class PW_WaiverTemplatesSystem {
    private PW_WaiverTemplatesSystem() {
        return;
    }

    /**
     * Saves the published version's status, Activated On, and Text Hash, and the retired versions'
     * status, in one DML statement. Each record carries only Id and the fields to change.
     * @param versions the published version first, then the versions it retires
     */
    public static void saveActivation(List<PW_Waiver_Template__c> versions) {
        Database.update(versions, AccessLevel.SYSTEM_MODE);
    }
}
