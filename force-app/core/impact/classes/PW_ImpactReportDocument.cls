/**
 * Adds up and prints the funder impact report for PW_ImpactReportService: totals the hours and
 * people, hides outcome rows whose program had too few volunteers, and writes the report as CSV,
 * as a native PDF, or through the document provider named in Portwood Settings. Saves each file as
 * a ContentVersion in user mode.
 */
public inherited sharing class PW_ImpactReportDocument {
    /** The action a document provider answers with the printed impact report. */
    @TestVisible
    private static final String PROVIDER_ACTION = 'impactReport';
    private static final String DOWNLOAD_PATH = '/sfc/servlet.shepherd/version/download/';
    private static final String LABEL_NO_PROVIDER = 'PW_Error_Rec_No_Document_Provider';
    @TestVisible
    private static String providerOverride;
    @TestVisible
    private static PW_Settings__mdt settingsOverride;

    private final PW_ImpactReportDto report;
    private final String grantName;

    /**
     * Builds the printed form of a report.
     * @param report the report
     * @param grantName the grant it is for, or blank
     */
    public PW_ImpactReportDocument(PW_ImpactReportDto report, String grantName) {
        this.report = report;
        this.grantName = grantName;
    }

    /**
     * The dollar value of one volunteer hour from Portwood Settings.
     * @return the rate, 0 when not set
     */
    public static Decimal hourlyRate() {
        return settings()?.PW_Volunteer_Hour_Value__c ?? 0;
    }

    /**
     * Rounds to cents.
     * @param amount an amount
     * @return the amount with 2 decimals
     */
    public static Decimal money(Decimal amount) {
        return (amount ?? 0).setScale(2, RoundingMode.HALF_UP);
    }

    /**
     * One CSV cell: quoted when it holds a comma, quote, or line break, and with a leading quote
     * mark when it starts like a spreadsheet formula.
     * @param value the text
     * @return the cell
     */
    public static String csvCell(String value) {
        String text = value ?? '';
        if (text.length() > 0 && '=+-@'.contains(text.left(1))) {
            text = '\'' + text;
        }
        Boolean quote = text.contains(',') || text.contains('"') || text.contains('\n') || text.contains('\r');
        return quote ? '"' + text.replace('"', '""') + '"' : text;
    }

    /**
     * Saves a file the user can download.
     * @param fileName the file name
     * @param body the file
     * @return the link
     */
    public static PW_FileLinkDto save(String fileName, Blob body) {
        ContentVersion file = new ContentVersion(
            Title = fileName.substringBeforeLast('.'),
            PathOnClient = fileName,
            VersionData = body
        );
        Database.insert(file, AccessLevel.USER_MODE);
        PW_FileLinkDto link = new PW_FileLinkDto();
        link.contentVersionId = file.Id;
        link.fileName = fileName;
        link.downloadUrl = DOWNLOAD_PATH + file.Id;
        return link;
    }

    /**
     * The document provider named in Portwood Settings.
     * @return the provider, or null when none is set or it cannot be made
     */
    public static System.Callable provider() {
        String className = providerOverride ?? settings()?.PW_Document_Provider__c;
        Type providerType = String.isBlank(className) ? null : Type.forName(className.trim());
        Object instance = providerType?.newInstance();
        return instance instanceof System.Callable ? (System.Callable) instance : null;
    }

    /**
     * The outcome rows as CSV, with hidden rows left blank.
     * @return the file body
     */
    public Blob toCsv() {
        List<String> lines = new List<String>{
            String.join(
                new List<String>{
                    System.Label.PW_Doc_Impact_Outcome,
                    System.Label.PW_Doc_Impact_Program,
                    System.Label.PW_Doc_Impact_Amount
                },
                ','
            )
        };
        for (PW_ImpactRowDto row : report.rows) {
            lines.add(csvCell(row.metricName) + ',' + csvCell(row.programName) + ',' + amountOf(row));
        }
        return Blob.valueOf(String.join(lines, '\r\n') + '\r\n');
    }

    /**
     * The report as a PDF made in Salesforce.
     * @return the file body
     */
    public Blob toPdf() {
        return Blob.toPdf(toHtml());
    }

    /**
     * The report made by the document provider.
     * @param provider the provider
     * @param format Pdf or Word
     * @return the file body
     */
    public Blob fromProvider(System.Callable provider, String format) {
        Object made = provider.call(
            PROVIDER_ACTION,
            new Map<String, Object>{
                'format' => format,
                'report' => report,
                'grantName' => grantName,
                'html' => toHtml()
            }
        );
        if (!(made instanceof Blob)) {
            throw PW_Exception.validation(LABEL_NO_PROVIDER, 'The document provider made no file');
        }
        return (Blob) made;
    }

    /**
     * The report as HTML: the organization name and logo, the dates, the totals, and the outcome
     * rows. Every value is escaped.
     * @return the HTML
     */
    @TestVisible
    private String toHtml() {
        PW_Settings__mdt config = settings();
        String logoFile = config?.PW_Logo_File__c;
        Id logo = String.isBlank(logoFile) ? null : PW_ImpactReportSelector.selectLogoVersionId(logoFile);
        List<String> html = new List<String>{ '<html><body style="font-family: sans-serif;">' };
        html.add(logo == null ? '' : '<img src="' + DOWNLOAD_PATH + logo + '" style="max-height: 60px;"/>');
        html.add(
            '<h1>' +
                escape(config?.PW_Org_Display_Name__c) +
                '</h1><h2>' +
                escape(System.Label.PW_Doc_Impact_Title) +
                '</h2>'
        );
        html.add(
            '<p>' +
                escape(
                    System.Label.PW_Doc_Impact_Range.replace('{startDate}', String.valueOf(report.range.startDate))
                        .replace('{endDate}', String.valueOf(report.range.endDate))
                ) +
                '</p>'
        );
        html.add(
            String.isBlank(grantName)
                ? ''
                : '<p>' + escape(System.Label.PW_Doc_Impact_Grant.replace('{grantName}', grantName)) + '</p>'
        );
        html.add(
            '<table>' +
                line(System.Label.PW_Doc_Impact_Hours, report.hours) +
                line(System.Label.PW_Doc_Impact_Rate, report.hourlyRate)
        );
        html.add(
            line(System.Label.PW_Doc_Impact_Value, report.valueOfTime) +
                line(System.Label.PW_Doc_Impact_People, report.unduplicatedVolunteers) +
                '</table>'
        );
        html.add(
            '<table><tr><th>' +
                escape(System.Label.PW_Doc_Impact_Outcome) +
                '</th><th>' +
                escape(System.Label.PW_Doc_Impact_Program) +
                '</th><th>'
        );
        html.add(escape(System.Label.PW_Doc_Impact_Amount) + '</th></tr>');
        for (PW_ImpactRowDto row : report.rows) {
            html.add(
                '<tr><td>' +
                    escape(row.metricName) +
                    '</td><td>' +
                    escape(row.programName) +
                    '</td><td>' +
                    escape(amountOf(row)) +
                    '</td></tr>'
            );
        }
        html.add('</table>');
        String note = System.Label.PW_Doc_Impact_Hidden_Note.replace(
            '{count}',
            String.valueOf(report.suppressedGroups)
        );
        html.add(report.suppressedGroups > 0 ? '<p>' + escape(note) + '</p>' : '');
        html.add('</body></html>');
        return String.join(html, '');
    }

    private static String line(String label, Object value) {
        return '<tr><td>' + escape(label) + '</td><td>' + escape(String.valueOf(value)) + '</td></tr>';
    }

    private static String amountOf(PW_ImpactRowDto row) {
        return row.suppressed ? System.Label.PW_Doc_Impact_Hidden : String.valueOf(row.value) + ' ' + (row.unit ?? '');
    }

    private static String escape(String text) {
        return (text ?? '').escapeHtml4();
    }

    private static PW_Settings__mdt settings() {
        return settingsOverride ?? PW_Settings__mdt.getInstance('Default');
    }

    /**
     * Adds up approved hours by program and person, then builds the report's totals and rows.
     */
    public class Tally {
        private Decimal hours = 0;
        private final Set<Id> people = new Set<Id>();
        private final Map<Id, Set<Id>> peopleByProgram = new Map<Id, Set<Id>>();

        /**
         * Adds up the hours rows.
         * @param rows rows with program, contact, and hours
         */
        public Tally(List<AggregateResult> rows) {
            for (AggregateResult row : rows) {
                Id program = (Id) row.get('program');
                Id contact = (Id) row.get('contact');
                hours += ((Decimal) row.get('hours')) ?? 0;
                people.add(contact);
                if (!peopleByProgram.containsKey(program)) {
                    peopleByProgram.put(program, new Set<Id>());
                }
                peopleByProgram.get(program).add(contact);
            }
            people.remove(null);
        }

        /**
         * The report, with each outcome row hidden when its program had fewer volunteers than
         * the Small Group Size setting.
         * @param range the period
         * @param outcomes rows with metricName, unit, program, programName, and amount
         * @return the report
         */
        public PW_ImpactReportDto toReport(PW_DateRangeDto range, List<AggregateResult> outcomes) {
            Integer smallGroup = Integer.valueOf(settings()?.PW_Small_Group_Threshold__c ?? 0);
            PW_ImpactReportDto report = new PW_ImpactReportDto();
            report.range = range;
            report.hours = hours;
            report.hourlyRate = hourlyRate();
            report.valueOfTime = money(hours * report.hourlyRate);
            report.unduplicatedVolunteers = people.size();
            report.rows = new List<PW_ImpactRowDto>();
            report.suppressedGroups = 0;
            for (AggregateResult outcome : outcomes) {
                Id program = (Id) outcome.get('program');
                Integer groupSize = program == null ? people.size() : (peopleByProgram.get(program)?.size() ?? 0);
                PW_ImpactRowDto row = new PW_ImpactRowDto();
                row.metricName = (String) outcome.get('metricName');
                row.unit = (String) outcome.get('unit');
                row.programName = (String) outcome.get('programName');
                row.suppressed = groupSize < smallGroup;
                row.value = row.suppressed ? null : (Decimal) outcome.get('amount');
                report.rows.add(row);
                report.suppressedGroups += row.suppressed ? 1 : 0;
            }
            return report;
        }
    }
}
