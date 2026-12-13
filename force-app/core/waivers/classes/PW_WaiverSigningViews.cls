/**
 * The pure rules of waiver signatures, shared by the Signing part's staff, portal, and nightly
 * work: what a signature's status reads as, when it ends soon, who is a minor, the hash of a
 * waiver's text, views, and file links. Touches no data.
 */
public inherited sharing class PW_WaiverSigningViews {
    private static final String VALID = 'Valid';
    private static final String EXPIRED = 'Expired';
    private static final String GUARDIAN = 'Guardian';
    private static final Integer DEFAULT_REMINDER_DAYS = 30;
    private static final Integer DEFAULT_GUARDIAN_AGE = 18;
    private static final String SETTINGS_RECORD = 'Default';
    private static final String DOWNLOAD_PATH = '/sfc/servlet.shepherd/version/download/';
    private static final Pattern VERSION_ID = Pattern.compile('068[A-Za-z0-9]{12}([A-Za-z0-9]{3})?');

    /**
     * Days ahead of a signature's last day that the reminder goes out and it shows as expiring:
     * Expiry Reminder (Days Before) in Portwood Settings, or 30.
     * @return the number of days, at least 1
     */
    public static Integer reminderDays() {
        Decimal configured = PW_Settings__mdt.getInstance(SETTINGS_RECORD)?.PW_Expiry_Reminder_Days__c;
        return configured == null || configured < 1 ? DEFAULT_REMINDER_DAYS : configured.intValue();
    }

    /**
     * Says whether a person needs a guardian to sign: younger than Age Needing a Guardian in
     * Portwood Settings (18 when unset). A person with no Birthdate is an adult.
     * @param person the person, with Birthdate
     * @return true for a minor
     */
    public static Boolean isMinor(Contact person) {
        Decimal configured = PW_Settings__mdt.getInstance(SETTINGS_RECORD)?.PW_Guardian_Age__c;
        Integer age = configured == null || configured < 1 ? DEFAULT_GUARDIAN_AGE : configured.intValue();
        return person?.Birthdate != null && person.Birthdate.addYears(age) > Date.today();
    }

    /**
     * The SHA-256 hash of a version's text: its Text Hash, or the hash of its text when unset.
     * @param template the version, with its text and Text Hash
     * @return the lowercase hex hash
     */
    public static String digestOf(PW_Waiver_Template__c template) {
        return String.isBlank(template.PW_Body_Digest__c)
            ? PW_Digest.sha256Hex(template.PW_Body__c ?? '')
            : template.PW_Body_Digest__c.toLowerCase();
    }

    /**
     * The PDF file Ids of signatures, skipping values that are not ContentVersion Ids.
     * @param signatures the signatures
     * @return the ContentVersion Ids
     */
    public static Set<Id> pdfIdsOf(List<PW_Waiver_Acceptance__c> signatures) {
        Set<Id> fileIds = new Set<Id>();
        for (PW_Waiver_Acceptance__c signature : signatures) {
            fileIds.add(versionIdOf(signature.PW_Pdf_File_Id__c));
        }
        fileIds.remove(null);
        return fileIds;
    }

    /**
     * Signatures as views, with a PDF link when the file is among the files given.
     * @param signatures the signatures, with the waiver, the person, and the guardian names
     * @param files the PDF files the caller may see
     * @return one view per signature
     */
    public static List<PW_SignedWaiverViewDto> views(
        List<PW_Waiver_Acceptance__c> signatures,
        Map<Id, ContentVersion> files
    ) {
        List<PW_SignedWaiverViewDto> views = new List<PW_SignedWaiverViewDto>();
        for (PW_Waiver_Acceptance__c signature : signatures) {
            PW_SignedWaiverViewDto view = new PW_SignedWaiverViewDto();
            view.acceptanceId = signature.Id;
            view.templateName = signature.PW_Waiver_Template__r?.Name;
            Decimal version = signature.PW_Template_Version__c ?? signature.PW_Waiver_Template__r?.PW_Version__c;
            view.version = version?.intValue();
            view.signedOn = signature.PW_Accepted_On__c;
            view.forContactName = signature.PW_Contact__r?.Name;
            String signerName = signature.PW_Accepted_By__c == GUARDIAN
                ? signature.PW_Guardian__r?.Name
                : view.forContactName;
            view.signedByName = signerName ?? signature.PW_Typed_Name__c;
            view.status = statusOf(signature);
            view.expiresOn = signature.PW_Expires_On__c;
            view.expiresSoon = expiresSoon(signature);
            view.signedPdf = fileLink(files.get(versionIdOf(signature.PW_Pdf_File_Id__c)));
            views.add(view);
        }
        return views;
    }

    /**
     * The status a person reads: Expired for a Valid signature past its last day, else the stored
     * status.
     * @param signature the signature, with its status and last day
     * @return the status
     */
    public static String statusOf(PW_Waiver_Acceptance__c signature) {
        Boolean lapsed = signature.PW_Status__c == VALID && signature.PW_Expires_On__c < Date.today();
        return lapsed ? EXPIRED : signature.PW_Status__c;
    }

    /**
     * Says whether a signature counts today: Valid and not past its last day.
     * @param signature the signature
     * @return true when it counts
     */
    public static Boolean isCurrent(PW_Waiver_Acceptance__c signature) {
        return statusOf(signature) == VALID;
    }

    /**
     * Says whether a signature counts today and ends within Expiry Reminder (Days Before).
     * @param signature the signature
     * @return true when it ends soon
     */
    public static Boolean expiresSoon(PW_Waiver_Acceptance__c signature) {
        Date lastDay = signature.PW_Expires_On__c;
        return isCurrent(signature) && lastDay != null && lastDay <= Date.today().addDays(reminderDays());
    }

    /**
     * A person's name: Name on a queried Contact, or LastName on one built from a booking.
     * @param person the person
     * @return the name
     */
    public static String nameOf(Contact person) {
        return person.Name ?? person.LastName;
    }

    /**
     * A ContentVersion Id kept in a text field, or null when the value is not one.
     * @param value the text
     * @return the Id, or null
     */
    public static Id versionIdOf(String value) {
        return value != null && VERSION_ID.matcher(value).matches() ? Id.valueOf(value.left(15)) : null;
    }

    /**
     * A download link for a file, or null.
     * @param file the file, with its title and extension
     * @return the link
     */
    public static PW_FileLinkDto fileLink(ContentVersion file) {
        if (file == null) {
            return null;
        }
        return fileLink(
            file.Id,
            String.isBlank(file.FileExtension) ? file.Title : file.Title + '.' + file.FileExtension
        );
    }

    /**
     * A download link for a file.
     * @param versionId the ContentVersion
     * @param fileName the name to show
     * @return the link
     */
    public static PW_FileLinkDto fileLink(Id versionId, String fileName) {
        PW_FileLinkDto link = new PW_FileLinkDto();
        link.contentVersionId = versionId;
        link.fileName = fileName;
        link.downloadUrl = DOWNLOAD_PATH + versionId;
        return link;
    }

    /**
     * The start of today, in a time zone.
     * @param zone the time zone, or null for the running user's
     * @return the moment today began there
     */
    public static Datetime startOfToday(TimeZone zone) {
        TimeZone local = zone ?? UserInfo.getTimeZone();
        Datetime now = Datetime.now();
        Date localDay = now.addSeconds(local.getOffset(now) / 1000).dateGmt();
        Datetime asGmt = Datetime.newInstanceGmt(localDay, Time.newInstance(0, 0, 0, 0));
        return asGmt.addSeconds(-local.getOffset(asGmt) / 1000);
    }
}
