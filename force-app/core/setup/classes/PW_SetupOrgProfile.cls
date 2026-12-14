/**
 * The organization profile Set up Portwood saves (Setup.saveOrgProfile): checks the answers, makes
 * the logo file, and builds the Portwood Settings record for a background deployment. Portwood
 * Settings are custom metadata, so they change only through a deployment, never through DML.
 */
public inherited sharing class PW_SetupOrgProfile {
    /** The largest logo, in bytes. */
    public static final Integer MAX_LOGO_BYTES = 1048576;
    private static final Integer MAX_NAME = 80;
    private static final Integer MAX_FILE_NAME = 255;
    private static final Set<String> IDENTITY_MODES = new Set<String>{ 'Small', 'Large', 'Both' };
    private static final Set<String> LOGO_TYPES = new Set<String>{ 'png', 'jpg', 'jpeg', 'gif', 'webp' };

    /** Sends Portwood Settings to a background deployment; tests swap it for a double. */
    @TestVisible
    private static Deployer deployer = new MetadataDeployer();

    private final Map<String, Object> changes = new Map<String, Object>();
    private final PW_FileInputDto logo;
    private final Blob logoBytes;

    /**
     * Checks the answers. Throws PW_Error_Validation for a blank or long name, a time zone that does
     * not exist, an unknown sign-in mode, or a logo that is not a small picture.
     * @param input the organization profile
     */
    public PW_SetupOrgProfile(PW_OrgProfileInputDto input) {
        if (input == null) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'No organization profile');
        }
        changes.put('PW_Org_Display_Name__c', requireName(input.organizationName));
        changes.put('PW_Default_Time_Zone__c', requireTimeZone(input.timeZone));
        if (String.isNotBlank(input.identityMode)) {
            changes.put('PW_Identity_Mode__c', requireIdentityMode(input.identityMode));
        }
        logo = input.logo;
        logoBytes = logo == null ? null : decodeLogo(logo);
    }

    /**
     * Sends a Portwood Settings record to a background deployment.
     */
    public interface Deployer {
        /**
         * Starts the deployment.
         * @param container the records to deploy
         * @return the deployment Id
         */
        Id deploy(Metadata.DeployContainer container);
    }

    /**
     * Sets the sender address. Throws PW_Error_Validation when the address could not be found.
     * @param sender the org-wide email address, or null when it could not be found
     */
    public void setSender(OrgWideEmailAddress sender) {
        if (sender == null) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'No such org-wide email address');
        }
        changes.put('PW_Sender_Email__c', sender.Address);
    }

    /**
     * Builds the logo file to save, titled by the file's name without its extension.
     * @return the file, or null when there is no logo
     */
    public ContentVersion logoFile() {
        if (logoBytes == null) {
            return null;
        }
        return new ContentVersion(
            Title = logo.fileName.trim().substringBeforeLast('.'),
            PathOnClient = logo.fileName.trim(),
            VersionData = logoBytes
        );
    }

    /**
     * Sets the saved logo file.
     * @param fileId the ContentVersion Id
     */
    public void setLogoFile(Id fileId) {
        changes.put('PW_Logo_File__c', String.valueOf(fileId));
    }

    /**
     * Deploys Portwood Settings with the new values, keeping every other value as it is.
     * @param current the Default record as saved now, every field read in full, or null
     * @param fieldNames the API names of Portwood Settings' fields
     * @return the deployment Id
     */
    public Id deploy(PW_Settings__mdt current, List<String> fieldNames) {
        Metadata.CustomMetadata record = new Metadata.CustomMetadata();
        record.fullName = 'PW_Settings__mdt.' + PW_SetupWizardSelector.SETTINGS_RECORD;
        record.label = current?.MasterLabel ?? PW_SetupWizardSelector.SETTINGS_RECORD;
        for (String fieldName : fieldNames) {
            Metadata.CustomMetadataValue value = new Metadata.CustomMetadataValue();
            value.field = fieldName;
            value.value = valueOf(fieldName, current);
            record.values.add(value);
        }
        Metadata.DeployContainer container = new Metadata.DeployContainer();
        container.addMetadata(record);
        return deployer.deploy(container);
    }

    private Object valueOf(String fieldName, PW_Settings__mdt current) {
        return changes.containsKey(fieldName) ? changes.get(fieldName) : current?.get(fieldName);
    }

    private static String requireName(String name) {
        if (String.isBlank(name) || name.trim().length() > MAX_NAME) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Organization name is blank or too long');
        }
        return name.trim();
    }

    private static String requireTimeZone(String zone) {
        String trimmed = String.isBlank(zone) ? 'blank' : zone.trim();
        if (TimeZone.getTimeZone(trimmed).getID() != trimmed) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Unknown time zone ' + zone);
        }
        return trimmed;
    }

    private static String requireIdentityMode(String mode) {
        if (!IDENTITY_MODES.contains(mode)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Unknown sign-in mode ' + mode);
        }
        return mode;
    }

    private static Blob decodeLogo(PW_FileInputDto file) {
        requirePictureName(file.fileName);
        if (String.isBlank(file.fileBase64)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The logo is empty');
        }
        Blob bytes;
        try {
            bytes = EncodingUtil.base64Decode(file.fileBase64);
        } catch (StringException badFile) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The logo is not base64');
        }
        if (bytes.size() == 0 || bytes.size() > MAX_LOGO_BYTES) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The logo is empty or too big');
        }
        return bytes;
    }

    private static void requirePictureName(String fileName) {
        String extension = String.isBlank(fileName) ? '' : fileName.trim().substringAfterLast('.').toLowerCase();
        if (!LOGO_TYPES.contains(extension) || fileName.trim().length() > MAX_FILE_NAME) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'The logo must be a picture file: ' + fileName
            );
        }
    }

    /**
     * Starts the real background deployment of Portwood Settings.
     */
    private class MetadataDeployer implements Deployer {
        /**
         * Queues the deployment, with a callback that logs a failure.
         * @param container the records to deploy
         * @return the deployment Id
         */
        public Id deploy(Metadata.DeployContainer container) {
            return Metadata.Operations.enqueueDeployment(container, new DeployLogger());
        }
    }

    /**
     * Logs a Portwood Settings deployment that did not succeed, so an admin can find out why.
     */
    @TestVisible
    private class DeployLogger implements Metadata.DeployCallback {
        /**
         * Logs the result when the deployment did not succeed.
         * @param result the deployment result
         * @param context the callback context
         */
        public void handleResult(Metadata.DeployResult result, Metadata.DeployCallbackContext context) {
            if (result.status != Metadata.DeployStatus.SUCCEEDED) {
                PW_ErrorLog.log(
                    'PW_SetupOrgProfile.deploy',
                    'Portwood Settings deployment ' +
                        result.id +
                        ' ended ' +
                        result.status +
                        ': ' +
                        result.errorMessage,
                    PW_ErrorLog.SEVERITY_ERROR
                );
            }
        }
    }
}
