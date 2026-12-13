/**
 * System-mode reads for the Settings part of the Setup service.
 *
 * Why system mode and without sharing: the portal branding is public, so the site guest user asks
 * for it with no object access of its own; and the admin check reads the running user's own
 * permission set assignments, which most staff cannot query. Each method answers about one user or
 * one file named by Portwood Settings, and returns no records to a client: the service turns the
 * answers into the allow-listed PortalBranding fields.
 *
 * The settings save status reads Portwood Error Log entries, which are private and written by the
 * Automated Process user when the deployment's callback logs, so even an admin does not own them.
 * The service checks for a Portwood admin first, and only the entry's severity leaves this class.
 */
public without sharing class PW_SetupSettingsSystem {
    /** The permission set group that makes someone a Portwood admin. */
    public static final String ADMIN_GROUP = 'PW_Admin';
    private static final String SETTINGS_RECORD = 'Default';
    private static final String DONATION_SLOT = 'Donation';
    private static final String MANUAL_KIND = 'Manual';
    private static final String FILE_PATH = '/sfc/servlet.shepherd/version/download/';

    /**
     * Says whether a user may change Portwood setup: they hold the PW_Admin permission set group,
     * or Customize Application (they could change Portwood Settings in Setup anyway).
     * @param userId the user to check
     * @return true for a Portwood admin
     */
    public static Boolean isPortwoodAdmin(Id userId) {
        return ![
                SELECT Id
                FROM PermissionSetAssignment
                WHERE
                    AssigneeId = :userId
                    AND (PermissionSetGroup.DeveloperName = :ADMIN_GROUP
                    OR PermissionSet.PermissionsCustomizeApplication = TRUE)
                WITH SYSTEM_MODE
                LIMIT 1
            ]
            .isEmpty();
    }

    /**
     * Reads the Default Portwood Settings record.
     * @return the record, or null when it is missing
     */
    public static PW_Settings__mdt defaultSettings() {
        return PW_Settings__mdt.getInstance(SETTINGS_RECORD);
    }

    /**
     * Says whether a Donation provider other than the Manual one is switched on, so the portal
     * shows Give.
     * @return true when an active, non-manual Donation adapter exists
     */
    public static Boolean giveEnabled() {
        for (PW_Provider_Adapter__mdt adapter : PW_Provider_Adapter__mdt.getAll().values()) {
            if (adapter.PW_Slot__c == DONATION_SLOT && adapter.PW_Active__c && adapter.PW_Kind__c != MANUAL_KIND) {
                return true;
            }
        }
        return false;
    }

    /**
     * The download path of the newest version of the logo file. The portal puts its own address in
     * front, so the path names no host.
     * @param logoFileId the Id in Logo File: a file (ContentDocument) or one of its versions
     * @return the path, or null when there is no such file
     */
    public static String logoPath(String logoFileId) {
        if (String.isBlank(logoFileId) || !(logoFileId instanceof Id)) {
            return null;
        }
        Id fileId = Id.valueOf(logoFileId);
        Id versionId = fileId.getSobjectType() == ContentDocument.SObjectType ? latestVersionOf(fileId) : fileId;
        List<ContentVersion> versions = [
            SELECT Id
            FROM ContentVersion
            WHERE Id = :versionId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return versions.isEmpty() ? null : FILE_PATH + versions[0].Id;
    }

    private static Id latestVersionOf(Id documentId) {
        List<ContentDocument> documents = [
            SELECT LatestPublishedVersionId
            FROM ContentDocument
            WHERE Id = :documentId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return documents.isEmpty() ? null : documents[0].LatestPublishedVersionId;
    }

    /**
     * Reads the newest log entry a settings deployment's callback wrote. The caller has already
     * checked that the running user is a Portwood admin.
     * @param deploymentIds the deployment Id in its 15 and 18 character forms
     * @return the entry with its severity, or null while the deployment is still running
     */
    public static PW_Error_Log__c saveLogFor(Set<String> deploymentIds) {
        List<PW_Error_Log__c> found = [
            SELECT Id, PW_Severity__c
            FROM PW_Error_Log__c
            WHERE PW_Context_Id__c IN :deploymentIds
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }
}
