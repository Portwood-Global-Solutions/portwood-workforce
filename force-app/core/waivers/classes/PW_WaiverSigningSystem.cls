/**
 * The portal, Flow, and nightly work of the Signing part of the Waiver service, and the pure helpers
 * its staff operations share (views, who must sign which waiver).
 *
 * Why without sharing: listWaiversToSign, signWaiver, and listMySignedWaivers run as the portal site
 * guest user, who has no object or field access by design. PW_WaiverSigningService resolves the
 * identity first and passes only its Contact or its kiosk device; every read here is limited to that
 * Contact and the minors whose Guardian it is, or to the one person a kiosk names who is booked today
 * at the kiosk's place, and the only portal write is one signature (with its image and PDF) for such a
 * person. Background Checks (A38) are read only for those same people, and only their Id and package. recordExternalAcceptances is a system Flow action and expireAcceptances a nightly system
 * job; both must reach every person's signatures, whoever owns them. The pure helpers at the end
 * touch no data.
 */
public without sharing class PW_WaiverSigningSystem {
    /** A signature that counts. */
    private static final String VALID = 'Valid';
    /** A signature past its last day. */
    private static final String EXPIRED = 'Expired';
    /** The waiver version people sign now. */
    private static final String ACTIVE = 'Active';
    /** Signed by the person covered. */
    private static final String SELF = 'Self';
    /** Sent Expiry Reminder (Days Before) ahead of a signature's last day. */
    private static final String TEMPLATE_EXPIRING = 'PW_Waiver_Expiring';
    /** Label key for a record outside the caller's scope. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** Label key for a person a kiosk may not act for. */
    public static final String LABEL_KSK_NOT_HERE = 'PW_Error_Ksk_Not_Here';
    /** Assignment statuses that put someone on a shift. */
    private static final Set<String> BOOKED = new Set<String>{ 'Confirmed', 'Checked In', 'Completed' };
    /** A Background Check still waiting for its signed form. */
    private static final String CONSENT_NEEDED = 'Consent Needed';

    private static final String WAIVER = 'Waiver';
    @TestVisible
    private static List<PW_Waiver_Accepted__e> published = new List<PW_Waiver_Accepted__e>();
    private static final Integer MAX_ROWS = 2000;
    private static final Integer MAX_PEOPLE = 200;

    // Portal reads ----------------------------------------------------------------------------

    /**
     * The signed-in volunteer and the people whose Guardian they are, each with their Background
     * Checks that wait for a signed form (A38: at Consent Needed with no Authorization Form; only the
     * check Id and package are read).
     * @param contactId the signed-in volunteer
     * @return the people by Id
     */
    public static Map<Id, Contact> selfAndMinors(Id contactId) {
        return new Map<Id, Contact>(
            [
                SELECT
                    Id,
                    Name,
                    Birthdate,
                    PW_Guardian__c,
                    (
                        SELECT Id, PW_Package_Name__c
                        FROM PW_Background_Checks__r
                        WHERE PW_Status__c = :CONSENT_NEEDED AND PW_Consent_Waiver__c = NULL
                        ORDER BY CreatedDate, Id
                        LIMIT :MAX_PEOPLE
                    )
                FROM Contact
                WHERE Id = :contactId OR PW_Guardian__c = :contactId
                WITH SYSTEM_MODE
                ORDER BY Name
                LIMIT :MAX_PEOPLE
            ]
        );
    }

    /**
     * An Active kiosk device, with its place and time zone.
     * @param deviceId the kiosk the session was issued for
     * @return the device, or null when it is gone or retired
     */
    public static PW_Kiosk_Device__c activeKiosk(Id deviceId) {
        List<PW_Kiosk_Device__c> devices = [
            SELECT Id, PW_Location__c, PW_Event__c, PW_Location__r.PW_Time_Zone__c
            FROM PW_Kiosk_Device__c
            WHERE Id = :deviceId AND PW_Active__c = TRUE
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return devices.isEmpty() ? null : devices[0];
    }

    /**
     * The shifts people are booked on that start in a window, with each person and each shift's
     * place and role.
     * @param contactIds the people
     * @param fromTime the earliest start
     * @param toTime the latest start (exclusive)
     * @return the bookings, soonest first
     */
    public static List<PW_Assignment__c> bookings(Set<Id> contactIds, Datetime fromTime, Datetime toTime) {
        return [
            SELECT
                PW_Contact__c,
                PW_Contact__r.Name,
                PW_Contact__r.Birthdate,
                PW_Shift__r.PW_Start__c,
                PW_Shift__r.PW_Role__c,
                PW_Shift__r.PW_Location__c,
                PW_Shift__r.PW_Event__c
            FROM PW_Assignment__c
            WHERE
                PW_Contact__c IN :contactIds
                AND PW_Status__c IN :BOOKED
                AND PW_Shift__r.PW_Start__c >= :fromTime
                AND PW_Shift__r.PW_Start__c < :toTime
            WITH SYSTEM_MODE
            ORDER BY PW_Shift__r.PW_Start__c
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The active Waiver requirements on roles.
     * @param roleIds the roles
     * @return the role requirements, with each waiver's series
     */
    public static List<PW_Role_Requirement__c> waiverRequirements(Set<Id> roleIds) {
        return [
            SELECT PW_Role__c, PW_Requirement__r.PW_Waiver_Template__r.PW_Series__c
            FROM PW_Role_Requirement__c
            WHERE
                PW_Role__c IN :roleIds
                AND PW_Requirement__r.PW_Requirement_Type__c = :WAIVER
                AND PW_Requirement__r.PW_Active__c = TRUE
                AND PW_Requirement__r.PW_Waiver_Template__c != NULL
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The Active version of each waiver series, with its full text.
     * @param series the series codes
     * @return the versions
     */
    public static List<PW_Waiver_Template__c> activeTemplates(Set<String> series) {
        return [
            SELECT Id, Name, PW_Series__c, PW_Version__c, PW_Body__c, PW_Body_Digest__c, PW_Requires_Guardian__c
            FROM PW_Waiver_Template__c
            WHERE PW_Series__c IN :series AND PW_Status__c = :ACTIVE
            WITH SYSTEM_MODE
            ORDER BY Name
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The signatures that count today for people in waiver series.
     * @param contactIds the people
     * @param series the series codes
     * @param onDay the day they must still count on
     * @return the signatures
     */
    public static List<PW_Waiver_Acceptance__c> currentSignatures(Set<Id> contactIds, Set<String> series, Date onDay) {
        return [
            SELECT PW_Contact__c, PW_Waiver_Template__r.PW_Series__c, PW_Status__c, PW_Expires_On__c
            FROM PW_Waiver_Acceptance__c
            WHERE
                PW_Contact__c IN :contactIds
                AND PW_Waiver_Template__r.PW_Series__c IN :series
                AND PW_Status__c = :VALID
                AND (PW_Expires_On__c = NULL
                OR PW_Expires_On__c >= :onDay)
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * One check of one person, if it still waits for its signed form.
     * @param checkId the check
     * @param contactId the person it must be for
     * @return the check, or null
     */
    public static PW_Background_Check__c waitingCheck(Id checkId, Id contactId) {
        List<PW_Background_Check__c> found = [
            SELECT Id, PW_Contact__c
            FROM PW_Background_Check__c
            WHERE
                Id = :checkId
                AND PW_Contact__c = :contactId
                AND PW_Status__c = :CONSENT_NEEDED
                AND PW_Consent_Waiver__c = NULL
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * One waiver version, with its text.
     * @param templateId the version
     * @return the version, or null
     */
    public static PW_Waiver_Template__c template(Id templateId) {
        List<PW_Waiver_Template__c> found = [
            SELECT
                Id,
                Name,
                PW_Status__c,
                PW_Version__c,
                PW_Body__c,
                PW_Body_Digest__c,
                PW_Requires_Guardian__c,
                PW_Validity_Months__c,
                PW_Series__c
            FROM PW_Waiver_Template__c
            WHERE Id = :templateId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * The signatures that cover a person or that they signed as Guardian, newest first.
     * @param contactId the signed-in volunteer
     * @return the signatures
     */
    public static List<PW_Waiver_Acceptance__c> signedBy(Id contactId) {
        return [
            SELECT
                Id,
                PW_Waiver_Template__r.Name,
                PW_Waiver_Template__r.PW_Version__c,
                PW_Template_Version__c,
                PW_Accepted_On__c,
                PW_Accepted_By__c,
                PW_Typed_Name__c,
                PW_Contact__r.Name,
                PW_Guardian__r.Name,
                PW_Status__c,
                PW_Expires_On__c,
                PW_Pdf_File_Id__c
            FROM PW_Waiver_Acceptance__c
            WHERE PW_Contact__c = :contactId OR PW_Guardian__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY PW_Accepted_On__c DESC NULLS LAST, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Signed PDF files.
     * @param versionIds ContentVersion Ids
     * @return the files by Id
     */
    public static Map<Id, ContentVersion> files(Set<Id> versionIds) {
        return new Map<Id, ContentVersion>(
            [SELECT Id, Title, FileExtension FROM ContentVersion WHERE Id IN :versionIds WITH SYSTEM_MODE]
        );
    }

    // Portal write ----------------------------------------------------------------------------

    /**
     * Stores one signature with its drawn mark and signed PDF, both linked to the person covered, and
     * publishes Waiver Signed.
     * @param signing the checked signing
     * @return the stored signature
     */
    public static PW_SignWaiverResultDto sign(PW_WaiverSigningEvidence signing) {
        PW_Waiver_Acceptance__c signature = signing.record();
        Map<String, ContentVersion> files = signing.files(signature);
        Database.insert(files.values(), AccessLevel.SYSTEM_MODE);
        signature.PW_Ink_Image_File_Id__c = files.get(PW_WaiverSigningEvidence.INK_FILE)?.Id;
        signature.PW_Pdf_File_Id__c = files.get(PW_WaiverSigningEvidence.PDF_FILE)?.Id;
        Database.insert(signature, AccessLevel.SYSTEM_MODE);
        publish(new List<PW_Waiver_Accepted__e>{ accepted(signature) });
        PW_SignWaiverResultDto result = new PW_SignWaiverResultDto();
        result.acceptanceId = signature.Id;
        result.expiresOn = signature.PW_Expires_On__c;
        ContentVersion pdf = files.get(PW_WaiverSigningEvidence.PDF_FILE);
        result.signedPdf = pdf == null ? null : PW_WaiverSigningViews.fileLink(pdf.Id, pdf.PathOnClient);
        return result;
    }

    // Flow ------------------------------------------------------------------------------------

    /**
     * Records signatures made outside the portal. A row with an unknown person, a waiver that is not
     * Active, or a bad value fails alone.
     * @param rows the outside acceptances, at most 200
     * @return one result per row, in order
     */
    public static List<PW_RecordResultDto> recordExternal(List<PW_ExternalAcceptanceDto> rows) {
        return new Outside(rows).save();
    }

    // Nightly ---------------------------------------------------------------------------------

    /**
     * Valid signatures whose last day has passed, or that end Expiry Reminder (Days Before) from the
     * day of the run.
     * @param asOf the day of the run
     * @param maxRows how many to take
     * @return the signatures, soonest first
     */
    public static List<PW_Waiver_Acceptance__c> due(Date asOf, Integer maxRows) {
        Date remindOn = asOf.addDays(PW_WaiverSigningViews.reminderDays());
        return [
            SELECT Id, PW_Contact__c, PW_Expires_On__c, PW_Waiver_Template__r.Name
            FROM PW_Waiver_Acceptance__c
            WHERE PW_Status__c = :VALID AND (PW_Expires_On__c < :asOf OR PW_Expires_On__c = :remindOn)
            WITH SYSTEM_MODE
            ORDER BY PW_Expires_On__c, Id
            LIMIT :maxRows
        ];
    }

    /**
     * Marks lapsed signatures Expired and emails PW_Waiver_Expiring for each one that ends soon.
     * @param signatures due signatures, from due or the nightly job
     * @param asOf the day of the run
     * @return the number of signatures marked Expired
     */
    public static Integer expire(List<PW_Waiver_Acceptance__c> signatures, Date asOf) {
        List<PW_Waiver_Acceptance__c> lapsed = new List<PW_Waiver_Acceptance__c>();
        List<PW_Waiver_Acceptance__c> endingSoon = new List<PW_Waiver_Acceptance__c>();
        for (PW_Waiver_Acceptance__c signature : signatures) {
            if (signature.PW_Expires_On__c < asOf) {
                lapsed.add(new PW_Waiver_Acceptance__c(Id = signature.Id, PW_Status__c = EXPIRED));
            } else {
                endingSoon.add(signature);
            }
        }
        Integer count = 0;
        for (Database.SaveResult saved : Database.update(lapsed, false, AccessLevel.SYSTEM_MODE)) {
            count += saved.isSuccess() ? 1 : 0;
        }
        if (!endingSoon.isEmpty()) {
            PW_MessagingServices.sends().sendTemplated(reminders(endingSoon));
        }
        return count;
    }

    private static List<PW_TemplatedSendDto> reminders(List<PW_Waiver_Acceptance__c> signatures) {
        String link = signLink();
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (PW_Waiver_Acceptance__c signature : signatures) {
            PW_TemplatedSendDto send = new PW_TemplatedSendDto();
            send.contactId = signature.PW_Contact__c;
            send.relatedRecordId = signature.Id;
            send.templateKey = TEMPLATE_EXPIRING;
            send.mergeValues = new Map<String, String>{
                'waiverName' => signature.PW_Waiver_Template__r?.Name,
                'expiresOn' => signature.PW_Expires_On__c?.format(),
                'signLink' => link
            };
            sends.add(send);
        }
        return sends;
    }

    private static void publish(List<PW_Waiver_Accepted__e> events) {
        EventBus.publish(events);
        published.addAll(events);
    }

    private static PW_Waiver_Accepted__e accepted(PW_Waiver_Acceptance__c signature) {
        return new PW_Waiver_Accepted__e(
            PW_Record_Id__c = signature.Id,
            PW_Contact_Id__c = signature.PW_Contact__c,
            PW_Waiver_Template_Id__c = signature.PW_Waiver_Template__c
        );
    }

    /**
     * The portal's waivers page, for links in emails.
     * @return the address, or blank when the portal has none
     */
    public static String signLink() {
        String base = PW_PortalAddress.baseUrl();
        return base == null ? '' : base.removeEnd('/') + '/#/waivers';
    }

    private inherited sharing class Outside {
        private final List<PW_ExternalAcceptanceDto> rows;
        private final Set<String> channels = new Set<String>{ 'Portal', 'Kiosk', 'Console', 'Paper' };
        private final Set<String> providers = new Set<String>{ 'Native', 'DocGen' };
        private Map<Id, Contact> people = new Map<Id, Contact>();
        private Map<Id, PW_Waiver_Template__c> templates = new Map<Id, PW_Waiver_Template__c>();

        Outside(List<PW_ExternalAcceptanceDto> rows) {
            this.rows = rows;
        }

        List<PW_RecordResultDto> save() {
            load();
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            List<PW_Waiver_Acceptance__c> records = new List<PW_Waiver_Acceptance__c>();
            List<PW_RecordResultDto> pending = new List<PW_RecordResultDto>();
            for (PW_ExternalAcceptanceDto row : rows) {
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.success = false;
                result.errorKey = PW_Exception.LABEL_VALIDATION;
                results.add(result);
                if (isGood(row)) {
                    records.add(record(row));
                    pending.add(result);
                }
            }
            List<PW_Waiver_Accepted__e> events = new List<PW_Waiver_Accepted__e>();
            List<Database.SaveResult> saved = Database.insert(records, false, AccessLevel.SYSTEM_MODE);
            for (Integer index = 0; index < saved.size(); index++) {
                if (saved[index].isSuccess()) {
                    pending[index].recordId = saved[index].getId();
                    pending[index].success = true;
                    pending[index].errorKey = null;
                    events.add(accepted(records[index]));
                }
            }
            if (!events.isEmpty()) {
                publish(events);
            }
            return results;
        }

        private void load() {
            Set<Id> contactIds = new Set<Id>();
            Set<Id> templateIds = new Set<Id>();
            for (PW_ExternalAcceptanceDto row : rows) {
                contactIds.add(row?.contactId);
                templateIds.add(row?.templateId);
            }
            people = new Map<Id, Contact>(
                [SELECT Id FROM Contact WHERE Id IN :contactIds WITH SYSTEM_MODE LIMIT :MAX_PEOPLE]
            );
            templates = new Map<Id, PW_Waiver_Template__c>(
                [
                    SELECT Id, PW_Version__c, PW_Validity_Months__c, PW_Body__c, PW_Body_Digest__c
                    FROM PW_Waiver_Template__c
                    WHERE Id IN :templateIds AND PW_Status__c = :ACTIVE
                    WITH SYSTEM_MODE
                    LIMIT :MAX_PEOPLE
                ]
            );
        }

        private Boolean isGood(PW_ExternalAcceptanceDto row) {
            List<Boolean> problems = new List<Boolean>{
                row == null ||
                !people.containsKey(row.contactId) ||
                !templates.containsKey(row.templateId),
                row?.signedOn == null ||
                row.signedOn > Datetime.now(),
                !channels.contains(row?.channel) || !providers.contains(row?.provider),
                row?.providerReference?.length() > 255,
                row?.signedPdfId != null &&
                PW_WaiverSigningViews.versionIdOf(row.signedPdfId) == null
            };
            return !new Set<Boolean>(problems).contains(true);
        }

        private PW_Waiver_Acceptance__c record(PW_ExternalAcceptanceDto row) {
            PW_Waiver_Template__c template = templates.get(row.templateId);
            Decimal months = template.PW_Validity_Months__c;
            return new PW_Waiver_Acceptance__c(
                PW_Contact__c = row.contactId,
                PW_Waiver_Template__c = template.Id,
                PW_Template_Version__c = template.PW_Version__c,
                PW_Status__c = VALID,
                PW_Accepted_By__c = SELF,
                PW_Accepted_On__c = row.signedOn,
                PW_Expires_On__c = months == null ? null : row.signedOn.date().addMonths(months.intValue()),
                PW_Electronic_Consent__c = row.channel == 'Portal' || row.channel == 'Kiosk',
                PW_Text_Digest__c = PW_WaiverSigningViews.digestOf(template),
                PW_Pdf_File_Id__c = row.signedPdfId,
                PW_Channel__c = row.channel,
                PW_Provider__c = row.provider,
                PW_Provider_Ref__c = row.providerReference
            );
        }
    }
}
