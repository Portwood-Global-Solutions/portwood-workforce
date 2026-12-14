/**
 * The Credentials part of the Training service: staff check uploaded credentials, volunteers upload
 * and list their own, and a nightly run expires lapsed ones. Staff operations read through
 * PW_TrainingCredentialsSelector and write in user mode. Portal and nightly operations check their
 * input here, then read and write through PW_TrainingCredentialsSystem.
 */
public with sharing class PW_TrainingCredentialsService implements PW_ITrainingCredentialsService {
    /** The most credentials one decision takes. */
    public static final Integer MAX_ITEMS = 200;
    /** The biggest proof file, in bytes (2 MB: the base64 text and the file must both fit in the 6 MB heap). */
    public static final Integer MAX_FILE_BYTES = 2 * 1024 * 1024;
    /** Label key for a decision over MAX_ITEMS. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    /** Label key for a proof file over MAX_FILE_BYTES. */
    public static final String LABEL_FILE_TOO_BIG = 'PW_Error_Trn_File_Too_Big';
    /** Sent when staff approve a credential. */
    public static final String TEMPLATE_APPROVED = 'PW_Proof_Approved';
    /** Sent, with the note, when staff decline a credential. */
    public static final String TEMPLATE_DECLINED = 'PW_Proof_Declined';

    private static final String VALID = 'Valid';
    private static final String PENDING = 'Pending';
    // Base64 holds 3 bytes in every 4 characters.
    private static final Integer MAX_BASE64_LENGTH = (MAX_FILE_BYTES + 2) / 3 * 4;
    private static final Set<String> UPLOAD_TYPES = new Set<String>{ 'Certification', 'License', 'Other' };
    private static final Set<String> DECISIONS = new Set<String>{ VALID, 'Failed' };
    // Why staff may not decide a credential: missing (null), or no edit access (false).
    private static final Map<Boolean, String> EDIT_FAILURE = new Map<Boolean, String>{
        true => null,
        false => PW_Exception.LABEL_NOT_AUTHORIZED,
        null => 'PW_Error_Not_Found'
    };

    private final PW_TrainingCredentialsSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_TrainingCredentialsService() {
        this.selector = new PW_TrainingCredentialsSelector();
    }

    /**
     * Uploaded credentials waiting for staff.
     * @return one view per Pending credential, with its proof file
     */
    public List<PW_CredentialViewDto> listCredentialsToVerify() {
        if (!Schema.SObjectType.PW_Qualification__c.isAccessible()) {
            return new List<PW_CredentialViewDto>();
        }
        List<PW_Qualification__c> credentials = selector.selectPending();
        Set<Id> fileIds = PW_TrainingCredentialsSystem.fileIdsOf(credentials);
        Map<Id, ContentVersion> files = fileIds.isEmpty()
            ? new Map<Id, ContentVersion>()
            : selector.selectFiles(fileIds);
        return PW_TrainingCredentialsSystem.views(credentials, files);
    }

    /**
     * Approves (Valid) or declines (Failed) Pending credentials, and tells each person.
     * @param decision the credentials, the status, and a note for a decline
     * @return one result per credential, in the order given
     */
    public List<PW_RecordResultDto> decideCredentials(PW_CredentialDecisionDto decision) {
        checkDecision(decision);
        Map<Id, PW_Qualification__c> found = new Map<Id, PW_Qualification__c>(
            selector.selectForDecision(new Set<Id>(decision.credentialIds))
        );
        Map<Id, String> failureOf = new Map<Id, String>();
        List<PW_Qualification__c> changes = new List<PW_Qualification__c>();
        Map<Id, PW_TemplatedSendDto> sendOf = new Map<Id, PW_TemplatedSendDto>();
        String link = decision.status == VALID ? '' : PW_TrainingCredentialsSystem.portalLink();
        for (Id credentialId : decision.credentialIds) {
            PW_Qualification__c credential = found.get(credentialId);
            String failure = failureFor(credential);
            failureOf.put(credentialId, failure);
            if (failure == null) {
                changes.add(decided(credential, decision));
                sendOf.put(credentialId, decisionEmail(credential, decision, link));
            }
        }
        Map<Id, String> saveFailures = PW_TrainingCredentialsSystem.failuresOf(
            Database.update(changes, false, AccessLevel.USER_MODE),
            changes
        );
        failureOf.putAll(saveFailures);
        sendOf.keySet().removeAll(saveFailures.keySet());
        if (!sendOf.isEmpty()) {
            PW_MessagingServices.sends().sendTemplated(sendOf.values());
        }
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        for (Id credentialId : decision.credentialIds) {
            PW_RecordResultDto result = new PW_RecordResultDto();
            result.recordId = credentialId;
            result.errorKey = failureOf.get(credentialId);
            result.success = result.errorKey == null;
            results.add(result);
        }
        return results;
    }

    /**
     * The signed-in volunteer uploads an outside certificate. The credential is always made for
     * them, Pending, for staff to check.
     * @param identity the resolved portal identity
     * @param upload the certificate and its proof file
     * @return the new credential
     */
    public PW_CredentialViewDto uploadCredential(PW_Identity identity, PW_CredentialUploadDto upload) {
        Id contactId = PW_TrainingCredentialsSystem.contactOf(identity);
        checkUpload(upload);
        Blob data = decoded(upload.file);
        upload.file.fileBase64 = null;
        refuseIf(data.size() > MAX_FILE_BYTES, PW_Exception.validation(LABEL_FILE_TOO_BIG, 'The file is over 2 MB'));
        return PW_TrainingCredentialsSystem.upload(contactId, upload, data);
    }

    /**
     * The signed-in volunteer's credentials and their status.
     * @param identity the resolved portal identity
     * @return their credentials, by name
     */
    public List<PW_CredentialViewDto> listMyCredentials(PW_Identity identity) {
        return PW_TrainingCredentialsSystem.myCredentials(PW_TrainingCredentialsSystem.contactOf(identity));
    }

    /**
     * Expires lapsed credentials and enrollments and sends reminders ahead of expiry: up to 200 of
     * each in one call. The nightly PW_CredentialExpiryJob covers any number.
     * @param asOf the day of the run, or null for today
     * @return the number of credentials and enrollments expired
     */
    public Integer expireCredentials(Date asOf) {
        Date day = asOf == null ? Date.today() : asOf;
        return PW_TrainingCredentialsSystem.expire(
            PW_TrainingCredentialsSystem.dueCredentials(day, MAX_ITEMS),
            PW_TrainingCredentialsSystem.lapsedEnrollments(day, MAX_ITEMS),
            day
        );
    }

    private static void checkDecision(PW_CredentialDecisionDto decision) {
        refuseIf(decision?.credentialIds == null, invalid());
        refuseIf(
            decision.credentialIds.size() > MAX_ITEMS,
            PW_Exception.validation(LABEL_TOO_MANY, 'More than 200 at once')
        );
        Boolean declined = decision.status != VALID;
        List<Boolean> problems = new List<Boolean>{
            !DECISIONS.contains(decision.status),
            declined && String.isBlank(decision.note),
            decision.note?.length() > 1000,
            new Set<Id>(decision.credentialIds).size() != decision.credentialIds.size(),
            decision.credentialIds.contains(null)
        };
        refuseIf(new Set<Boolean>(problems).contains(true), invalid());
        refuseIf(
            !Schema.SObjectType.PW_Qualification__c.isUpdateable(),
            PW_Exception.notAuthorized('The user may not change credentials')
        );
    }

    // Only Pending credentials the user may edit can be decided.
    private static String failureFor(PW_Qualification__c credential) {
        String failure = EDIT_FAILURE.get(credential?.UserRecordAccess.HasEditAccess);
        return failure == null && credential.PW_Status__c != PENDING ? PW_Exception.LABEL_VALIDATION : failure;
    }

    private static PW_Qualification__c decided(PW_Qualification__c credential, PW_CredentialDecisionDto decision) {
        PW_Qualification__c change = new PW_Qualification__c(
            Id = credential.Id,
            PW_Status__c = decision.status,
            PW_Verified_By__c = UserInfo.getUserId(),
            PW_Verified_On__c = Datetime.now()
        );
        if (decision.status == VALID && decision.expiresOn != null) {
            change.PW_Expires_On__c = decision.expiresOn;
        }
        return change;
    }

    // PW_Proof_Approved with the expiry, or PW_Proof_Declined with the note and a link to upload again.
    private static PW_TemplatedSendDto decisionEmail(
        PW_Qualification__c credential,
        PW_CredentialDecisionDto decision,
        String link
    ) {
        Boolean approved = decision.status == VALID;
        Date expiresOn = decision.expiresOn == null ? credential.PW_Expires_On__c : decision.expiresOn;
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.contactId = credential.PW_Contact__c;
        send.relatedRecordId = credential.Id;
        send.templateKey = approved ? TEMPLATE_APPROVED : TEMPLATE_DECLINED;
        send.mergeValues = approved
            ? new Map<String, String>{
                  'credentialName' => PW_TrainingCredentialsSystem.nameOf(credential),
                  'expiresOn' => expiresOn?.format()
              }
            : new Map<String, String>{
                  'credentialName' => PW_TrainingCredentialsSystem.nameOf(credential),
                  'note' => decision.note,
                  'uploadLink' => link
              };
        return send;
    }

    private static void checkUpload(PW_CredentialUploadDto upload) {
        refuseIf(upload?.file == null, invalid());
        String name = upload.name == null ? '' : upload.name.trim();
        String fileName = upload.file.fileName == null ? '' : upload.file.fileName.trim();
        List<Boolean> problems = new List<Boolean>{
            !UPLOAD_TYPES.contains(upload.credentialType),
            String.isBlank(name),
            name.length() > 80,
            upload.issuedOn == null,
            upload.expiresOn < upload.issuedOn,
            String.isBlank(fileName),
            fileName.length() > 255,
            String.isBlank(upload.file.fileBase64)
        };
        refuseIf(new Set<Boolean>(problems).contains(true), invalid());
        refuseIf(
            upload.file.fileBase64.length() > MAX_BASE64_LENGTH,
            PW_Exception.validation(LABEL_FILE_TOO_BIG, 'The file is over 2 MB')
        );
    }

    private static Blob decoded(PW_FileInputDto file) {
        try {
            return EncodingUtil.base64Decode(file.fileBase64);
        } catch (Exception error) {
            throw invalid();
        }
    }

    private static PW_Exception invalid() {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The input failed a check');
    }

    private static void refuseIf(Boolean refused, PW_Exception refusal) {
        if (refused) {
            throw refusal;
        }
    }
}
