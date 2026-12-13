/**
 * The portal and nightly work of the Credentials part of the Training service.
 *
 * Why without sharing: the portal calls uploadCredential and listMyCredentials as the site guest
 * user, who has no object or field access by design. PW_TrainingCredentialsService checks the
 * resolved identity first and passes only its Contact; every read here is filtered to that
 * Contact, and the only write makes a Pending credential and its proof file for that Contact.
 * expireCredentials runs nightly as a system job and must reach every person's credentials and
 * enrollments, whoever owns them. The pure helpers at the end (views, links, save failures) serve
 * the service and the job too and touch no data.
 */
public without sharing class PW_TrainingCredentialsSystem {
    /** Templates of the nightly notices. */
    public static final String TEMPLATE_EXPIRED = 'PW_Proof_Expired';
    /** Sent Expiry Reminder (Days Before) ahead of a credential's last day. */
    public static final String TEMPLATE_EXPIRING = 'PW_Proof_Expiring';
    /** The status a lapsed credential or enrollment gets. */
    public static final String EXPIRED = 'Expired';

    private static final Integer MAX_ROWS = 2000;
    private static final Integer DEFAULT_REMINDER_DAYS = 30;
    private static final String DOWNLOAD_PATH = '/sfc/servlet.shepherd/version/download/';
    private static final Pattern VERSION_ID = Pattern.compile('068[A-Za-z0-9]{12}([A-Za-z0-9]{3})?');
    private static final Map<StatusCode, String> KEY_OF_CODE = new Map<StatusCode, String>{
        StatusCode.INSUFFICIENT_ACCESS_OR_READONLY => PW_Exception.LABEL_NOT_AUTHORIZED,
        StatusCode.INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY => PW_Exception.LABEL_NOT_AUTHORIZED,
        StatusCode.ENTITY_IS_DELETED => 'PW_Error_Not_Found',
        StatusCode.INVALID_CROSS_REFERENCE_KEY => 'PW_Error_Not_Found'
    };

    /**
     * The signed-in volunteer's credentials, by name.
     * @param contactId the signed-in volunteer
     * @return their credentials
     */
    public static List<PW_CredentialViewDto> myCredentials(Id contactId) {
        List<PW_Qualification__c> credentials = [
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
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY PW_Qualification_Name__c NULLS LAST, Id
            LIMIT :MAX_ROWS
        ];
        Set<Id> fileIds = fileIdsOf(credentials);
        return views(
            credentials,
            new Map<Id, ContentVersion>(
                [SELECT Id, Title, FileExtension FROM ContentVersion WHERE Id IN :fileIds WITH SYSTEM_MODE]
            )
        );
    }

    /**
     * Saves a Pending credential for the signed-in volunteer, with its proof file.
     * @param contactId the signed-in volunteer
     * @param upload the checked upload
     * @param data the decoded file, at most 3 MB
     * @return the new credential
     */
    public static PW_CredentialViewDto upload(Id contactId, PW_CredentialUploadDto upload, Blob data) {
        PW_Qualification__c credential = new PW_Qualification__c(
            PW_Contact__c = contactId,
            PW_Qualification_Type__c = upload.credentialType,
            PW_Qualification_Name__c = upload.name.trim(),
            PW_Status__c = 'Pending',
            PW_Issued_On__c = upload.issuedOn,
            PW_Expires_On__c = upload.expiresOn
        );
        Database.insert(credential, AccessLevel.SYSTEM_MODE);
        String fileName = upload.file.fileName.trim();
        ContentVersion file = new ContentVersion(
            Title = fileName.contains('.') ? fileName.substringBeforeLast('.') : fileName,
            PathOnClient = fileName,
            VersionData = data,
            FirstPublishLocationId = credential.Id
        );
        Database.insert(file, AccessLevel.SYSTEM_MODE);
        credential.PW_Proof_File_Id__c = file.Id;
        Database.update(credential, AccessLevel.SYSTEM_MODE);
        credential.PW_Contact__r = [SELECT Name FROM Contact WHERE Id = :contactId WITH SYSTEM_MODE LIMIT 1];
        PW_CredentialViewDto view = views(
            new List<PW_Qualification__c>{ credential },
            new Map<Id, ContentVersion>()
        )[0];
        view.file = fileLink(file.Id, fileName);
        return view;
    }

    /**
     * Valid credentials whose last day has passed, or that run out Expiry Reminder (Days Before)
     * from now.
     * @param asOf the day of the run
     * @param maxRows how many to take
     * @return the credentials, soonest first
     */
    public static List<PW_Qualification__c> dueCredentials(Date asOf, Integer maxRows) {
        Date remindOn = asOf.addDays(reminderDays());
        return [
            SELECT Id, PW_Contact__c, PW_Qualification_Type__c, PW_Qualification_Name__c, PW_Expires_On__c
            FROM PW_Qualification__c
            WHERE PW_Status__c = 'Valid' AND (PW_Expires_On__c < :asOf OR PW_Expires_On__c = :remindOn)
            WITH SYSTEM_MODE
            ORDER BY PW_Expires_On__c, Id
            LIMIT :maxRows
        ];
    }

    /**
     * Passed course enrollments whose last day has passed.
     * @param asOf the day of the run
     * @param maxRows how many to take
     * @return the enrollments
     */
    public static List<PW_Course_Enrollment__c> lapsedEnrollments(Date asOf, Integer maxRows) {
        return [
            SELECT Id
            FROM PW_Course_Enrollment__c
            WHERE PW_Status__c = 'Passed' AND PW_Expires_On__c < :asOf
            WITH SYSTEM_MODE
            ORDER BY PW_Expires_On__c, Id
            LIMIT :maxRows
        ];
    }

    /**
     * Expires lapsed credentials and enrollments, and queues PW_Proof_Expired for each expired
     * credential and PW_Proof_Expiring for each credential that runs out soon.
     * @param credentials due credentials, from dueCredentials or the nightly job
     * @param enrollments lapsed enrollments, from lapsedEnrollments or the nightly job
     * @param asOf the day of the run
     * @return the number of credentials and enrollments expired
     */
    public static Integer expire(
        List<PW_Qualification__c> credentials,
        List<PW_Course_Enrollment__c> enrollments,
        Date asOf
    ) {
        return new Expiry(asOf).run(credentials, enrollments);
    }

    /**
     * Days ahead of a credential's last day that the reminder goes out: Expiry Reminder (Days
     * Before) in Portwood Settings, or 30.
     * @return the number of days, at least 1
     */
    public static Integer reminderDays() {
        Decimal configured = PW_Settings__mdt.getInstance('Default')?.PW_Expiry_Reminder_Days__c;
        return configured == null || configured < 1 ? DEFAULT_REMINDER_DAYS : configured.intValue();
    }

    /**
     * The signed-in volunteer, or a Not Authorized refusal when the identity cannot act for itself.
     * @param identity the resolved portal identity
     * @return the volunteer's Contact
     */
    public static Id contactOf(PW_Identity identity) {
        if (identity?.hasScope(PW_Identity.SCOPE_SELF) != true) {
            throw PW_Exception.notAuthorized('No signed-in volunteer');
        }
        return identity.contactId;
    }

    /**
     * The portal's training page, for links in emails.
     * @return the address, or blank when the portal has none
     */
    public static String portalLink() {
        String base = PW_PortalAddress.baseUrl();
        return base == null ? '' : base.removeEnd('/') + '/#/training';
    }

    /**
     * The proof file Ids of credentials, skipping values that are not ContentVersion Ids.
     * @param credentials the credentials
     * @return the ContentVersion Ids
     */
    public static Set<Id> fileIdsOf(List<PW_Qualification__c> credentials) {
        Set<Id> fileIds = new Set<Id>();
        for (PW_Qualification__c credential : credentials) {
            fileIds.add(versionIdOf(credential.PW_Proof_File_Id__c));
        }
        fileIds.remove(null);
        return fileIds;
    }

    /**
     * Credentials as views, with a file link when the proof file is among the files given.
     * @param credentials the credentials, with the person's name
     * @param files the proof files the caller may see
     * @return one view per credential
     */
    public static List<PW_CredentialViewDto> views(
        List<PW_Qualification__c> credentials,
        Map<Id, ContentVersion> files
    ) {
        List<PW_CredentialViewDto> views = new List<PW_CredentialViewDto>();
        for (PW_Qualification__c credential : credentials) {
            PW_CredentialViewDto view = new PW_CredentialViewDto();
            view.credentialId = credential.Id;
            view.contactId = credential.PW_Contact__c;
            view.contactName = credential.PW_Contact__r?.Name;
            view.credentialType = credential.PW_Qualification_Type__c;
            view.name = credential.PW_Qualification_Name__c;
            view.status = credential.PW_Status__c;
            view.issuedOn = credential.PW_Issued_On__c;
            view.expiresOn = credential.PW_Expires_On__c;
            view.file = fileLink(files.get(versionIdOf(credential.PW_Proof_File_Id__c)));
            views.add(view);
        }
        return views;
    }

    /**
     * The label key of each failed update.
     * @param saved the save results
     * @param records the records updated, in the same order
     * @return the label key of each failure by record Id: Not Authorized, Not Found, or Validation
     */
    public static Map<Id, String> failuresOf(List<Database.SaveResult> saved, List<SObject> records) {
        Map<Id, String> failureOf = new Map<Id, String>();
        for (Integer index = 0; index < saved.size(); index++) {
            if (!saved[index].isSuccess()) {
                failureOf.put(records[index].Id, labelOf(saved[index].getErrors()[0].getStatusCode()));
            }
        }
        return failureOf;
    }

    /**
     * The name a person reads for a credential: its Credential Name, else its Type.
     * @param credential the credential
     * @return the name
     */
    public static String nameOf(PW_Qualification__c credential) {
        return String.isBlank(credential.PW_Qualification_Name__c)
            ? credential.PW_Qualification_Type__c
            : credential.PW_Qualification_Name__c;
    }

    private static String labelOf(StatusCode code) {
        return KEY_OF_CODE.containsKey(code) ? KEY_OF_CODE.get(code) : PW_Exception.LABEL_VALIDATION;
    }

    private static Id versionIdOf(String value) {
        return value != null && VERSION_ID.matcher(value).matches() ? Id.valueOf(value.left(15)) : null;
    }

    private static PW_FileLinkDto fileLink(ContentVersion file) {
        if (file == null) {
            return null;
        }
        return fileLink(
            file.Id,
            String.isBlank(file.FileExtension) ? file.Title : file.Title + '.' + file.FileExtension
        );
    }

    private static PW_FileLinkDto fileLink(Id versionId, String fileName) {
        PW_FileLinkDto link = new PW_FileLinkDto();
        link.contentVersionId = versionId;
        link.fileName = fileName;
        link.downloadUrl = DOWNLOAD_PATH + versionId;
        return link;
    }

    /** One nightly expiry run: saves the changes, then queues the notices. */
    private without sharing class Expiry {
        private final Date asOf;
        private final String link = portalLink();

        Expiry(Date asOf) {
            this.asOf = asOf;
        }

        Integer run(List<PW_Qualification__c> credentials, List<PW_Course_Enrollment__c> enrollments) {
            List<SObject> changes = new List<SObject>();
            List<PW_TemplatedSendDto> afterSave = new List<PW_TemplatedSendDto>();
            List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
            for (PW_Qualification__c credential : credentials) {
                Boolean lapsed = credential.PW_Expires_On__c < asOf;
                if (lapsed) {
                    changes.add(expired(credential.Id));
                    afterSave.add(notice(credential, true));
                } else {
                    sends.add(notice(credential, false));
                }
            }
            for (PW_Course_Enrollment__c enrollment : enrollments) {
                changes.add(expired(enrollment.Id));
                afterSave.add(null);
            }
            Integer count = 0;
            List<Database.SaveResult> saved = Database.update(changes, false, AccessLevel.SYSTEM_MODE);
            for (Integer index = 0; index < saved.size(); index++) {
                if (saved[index].isSuccess()) {
                    count++;
                    sends.addAll(
                        afterSave[index] == null
                            ? new List<PW_TemplatedSendDto>()
                            : new List<PW_TemplatedSendDto>{ afterSave[index] }
                    );
                }
            }
            if (!sends.isEmpty()) {
                PW_MessagingServices.sends().sendTemplated(sends);
            }
            return count;
        }

        private PW_TemplatedSendDto notice(PW_Qualification__c credential, Boolean lapsed) {
            PW_TemplatedSendDto send = new PW_TemplatedSendDto();
            send.contactId = credential.PW_Contact__c;
            send.relatedRecordId = credential.Id;
            send.templateKey = lapsed ? TEMPLATE_EXPIRED : TEMPLATE_EXPIRING;
            send.mergeValues = new Map<String, String>{
                'credentialName' => nameOf(credential),
                'expiresOn' => credential.PW_Expires_On__c?.format(),
                'renewLink' => link
            };
            return send;
        }

        private SObject expired(Id recordId) {
            SObject change = recordId.getSobjectType().newSObject(recordId);
            change.put('PW_Status__c', EXPIRED);
            return change;
        }
    }
}
