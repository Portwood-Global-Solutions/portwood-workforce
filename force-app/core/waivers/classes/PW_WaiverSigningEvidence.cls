/**
 * One checked waiver signing: the waiver, the person covered, who signed, and the evidence. Builds
 * the signature record, the drawn mark's file, and the signed PDF; PW_WaiverSigningSystem saves
 * them. Touches no data.
 */
public inherited sharing class PW_WaiverSigningEvidence {
    /** The drawn mark's file. */
    public static final String INK_FILE = 'ink';
    /** The signed PDF's file. */
    public static final String PDF_FILE = 'pdf';

    private static final String VALID = 'Valid';
    private static final String BY_SELF = 'Self';
    private static final String BY_GUARDIAN = 'Guardian';

    private final PW_Waiver_Template__c template;
    private final Contact covered;
    private final Contact guardian;
    private final PW_SignWaiverRequestDto request;
    private String channel = 'Portal';
    private Blob ink;
    private final Datetime signedOn = Datetime.now();

    /**
     * Builds a signing from the Portal, with no drawn mark.
     * @param template the Active version signed, with its text
     * @param signer the person covered, then the guardian who signs for them, if any
     * @param request the checked request
     */
    public PW_WaiverSigningEvidence(
        PW_Waiver_Template__c template,
        List<Contact> signer,
        PW_SignWaiverRequestDto request
    ) {
        this.template = template;
        this.covered = signer[0];
        this.guardian = signer.size() > 1 ? signer[1] : null;
        this.request = request;
    }

    /**
     * Sets where the waiver was signed.
     * @param channel Portal or Kiosk
     * @return this signing
     */
    public PW_WaiverSigningEvidence at(String channel) {
        this.channel = channel;
        return this;
    }

    /**
     * Sets the decoded drawn mark.
     * @param ink the mark, or null
     * @return this signing
     */
    public PW_WaiverSigningEvidence withInk(Blob ink) {
        this.ink = ink;
        return this;
    }

    /**
     * The signature record, with its audit fields, not yet saved.
     * @return the signature
     */
    public PW_Waiver_Acceptance__c record() {
        Decimal months = template.PW_Validity_Months__c;
        RestRequest call = RestContext.request;
        String agent = call?.headers?.get('User-Agent') ?? call?.headers?.get('user-agent');
        return new PW_Waiver_Acceptance__c(
            PW_Contact__c = covered.Id,
            PW_Waiver_Template__c = template.Id,
            PW_Template_Version__c = template.PW_Version__c,
            PW_Status__c = VALID,
            PW_Accepted_By__c = guardian == null ? BY_SELF : BY_GUARDIAN,
            PW_Guardian__c = guardian?.Id,
            PW_Accepted_On__c = signedOn,
            PW_Expires_On__c = months == null ? null : Date.today().addMonths(months.intValue()),
            PW_Electronic_Consent__c = true,
            PW_Typed_Name__c = request.typedName.trim(),
            PW_Text_Digest__c = PW_WaiverSigningViews.digestOf(template),
            PW_IP_Address__c = call?.remoteAddress?.left(45),
            PW_User_Agent__c = agent?.left(255),
            PW_Channel__c = channel,
            PW_Provider__c = 'Native'
        );
    }

    /**
     * The drawn mark and the signed PDF, linked to the person covered, not yet saved.
     * @param signature the signature the PDF shows
     * @return the files, by INK and PDF
     */
    public Map<String, ContentVersion> files(PW_Waiver_Acceptance__c signature) {
        String baseName = (template.Name +
            ' v' +
            template.PW_Version__c +
            ' - ' +
            PW_WaiverSigningViews.nameOf(covered))
            .left(200);
        Map<String, ContentVersion> files = new Map<String, ContentVersion>();
        if (ink != null) {
            files.put(INK_FILE, file(baseName + ' - mark.png', ink));
        }
        Blob pdf = new SignedPdf(this, signature).render();
        if (pdf != null) {
            files.put(PDF_FILE, file(baseName + '.pdf', pdf));
        }
        return files;
    }

    private ContentVersion file(String name, Blob data) {
        return new ContentVersion(
            Title = name.substringBeforeLast('.'),
            PathOnClient = name,
            VersionData = data,
            FirstPublishLocationId = covered.Id
        );
    }

    /** The signed copy: the waiver text, then the signature's evidence and the drawn mark. */

    private inherited sharing class SignedPdf {
        private final PW_Waiver_Template__c template;
        private final PW_Waiver_Acceptance__c signature;
        private final Contact covered;
        private final Contact guardian;
        private final String inkImage;

        SignedPdf(PW_WaiverSigningEvidence signing, PW_Waiver_Acceptance__c signature) {
            this.template = signing.template;
            this.signature = signature;
            this.covered = signing.covered;
            this.guardian = signing.guardian;
            this.inkImage = signing.request.inkImage;
        }

        Blob render() {
            try {
                return Blob.toPdf(html());
            } catch (Exception error) {
                PW_ErrorLog.log('PW_WaiverSigningEvidence.SignedPdf', error, String.valueOf(template.Id));
                return null;
            }
        }

        private String html() {
            Map<String, Schema.SObjectField> fields = Schema.SObjectType.PW_Waiver_Acceptance__c.fields.getMap();
            List<String> rows = new List<String>{
                row(fields.get('PW_Contact__c'), PW_WaiverSigningViews.nameOf(covered)),
                row(fields.get('PW_Accepted_By__c'), signature.PW_Accepted_By__c),
                row(fields.get('PW_Guardian__c'), guardian == null ? null : PW_WaiverSigningViews.nameOf(guardian)),
                row(fields.get('PW_Typed_Name__c'), signature.PW_Typed_Name__c),
                row(
                    fields.get('PW_Accepted_On__c'),
                    signature.PW_Accepted_On__c.formatGmt('yyyy-MM-dd HH:mm:ss') + ' UTC'
                ),
                row(fields.get('PW_Electronic_Consent__c'), String.valueOf(signature.PW_Electronic_Consent__c)),
                row(fields.get('PW_Template_Version__c'), String.valueOf(signature.PW_Template_Version__c)),
                row(fields.get('PW_Text_Digest__c'), signature.PW_Text_Digest__c),
                row(fields.get('PW_IP_Address__c'), signature.PW_IP_Address__c),
                row(fields.get('PW_User_Agent__c'), signature.PW_User_Agent__c)
            };
            String mark = String.isBlank(inkImage)
                ? ''
                : '<p><img style="max-width:320px" src="data:image/png;base64,' + inkImage + '"/></p>';
            return '<html><head><meta charset="utf-8"/></head><body><h1>' +
                template.Name.escapeHtml4() +
                '</h1>' +
                (template.PW_Body__c ?? '') +
                '<hr/><table>' +
                String.join(rows, '') +
                '</table>' +
                mark +
                '</body></html>';
        }

        private String row(Schema.SObjectField field, String value) {
            String caption = field.getDescribe().getLabel().escapeHtml4();
            return '<tr><th align="left">' + caption + '</th><td>' + (value ?? '').escapeHtml4() + '</td></tr>';
        }
    }

    /** One call of recordExternalAcceptances: checks each row, then saves the good ones at once. */
}
