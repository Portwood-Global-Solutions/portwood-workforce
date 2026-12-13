/**
 * The Report part of the Impact service: the funder impact report, the grant hours export, and the
 * printed report. Hours count only Approved Time Entries; an outcome row is hidden when its program
 * had fewer volunteers than the Small Group Size setting, so a small group's people cannot be told
 * apart. Every read and write runs in user mode, so a user sees only the hours and outcomes they
 * may see.
 */
public with sharing class PW_ImpactReportService implements PW_IImpactReportService {
    private static final String LABEL_NO_PROVIDER = 'PW_Error_Rec_No_Document_Provider';
    private static final Integer MAX_PROGRAMS = 200;
    private static final Integer MAX_GRANT_NAME = 120;
    private static final Integer MAX_DAYS = 3660;
    private static final Set<String> FORMATS = new Set<String>{ 'Csv', 'Pdf', 'Word' };

    /** Builds the service. Touches no data. */
    public PW_ImpactReportService() {
        return;
    }

    /**
     * The funder impact report for a period, programs, a chapter, or a grant.
     * @param query the period and scope
     * @return the report
     */
    public PW_ImpactReportDto getImpactReport(PW_ImpactReportQueryDto query) {
        return build(query, selectorFor(query));
    }

    /**
     * The grant hours export: one line per approved Time Entry with the volunteer, date, program,
     * hours, and value, saved as a CSV file.
     * @param query the period and scope
     * @return the file
     */
    public PW_FileLinkDto exportHoursCsv(PW_ImpactReportQueryDto query) {
        PW_ImpactReportSelector selector = selectorFor(query);
        Decimal rate = PW_ImpactReportDocument.hourlyRate();
        List<String> lines = new List<String>{ System.Label.PW_Doc_Hours_Csv_Header };
        for (PW_Time_Entry__c entry : read(selector)) {
            Decimal hours = entry.PW_Hours__c ?? 0;
            lines.add(
                String.join(
                    new List<String>{
                        PW_ImpactReportDocument.csvCell(entry.PW_Contact__r?.Name),
                        String.valueOf(entry.PW_Date__c),
                        PW_ImpactReportDocument.csvCell(entry.PW_Program__r?.Name),
                        hours.stripTrailingZeros().toPlainString(),
                        String.valueOf(PW_ImpactReportDocument.money(hours * rate))
                    },
                    ','
                )
            );
        }
        return PW_ImpactReportDocument.save(fileName(query, 'csv'), Blob.valueOf(String.join(lines, '\r\n') + '\r\n'));
    }

    /**
     * Prints the impact report: as a PDF made natively (or by the document provider when one is
     * set), as Word through the document provider, or as a CSV of its outcome rows.
     * @param query the period and scope
     * @param format Csv, Pdf, or Word
     * @return the file
     */
    public PW_FileLinkDto generateFunderDocument(PW_ImpactReportQueryDto query, String format) {
        if (!FORMATS.contains(format)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The format must be Csv, Pdf, or Word');
        }
        PW_ImpactReportDto report = build(query, selectorFor(query));
        PW_ImpactReportDocument document = new PW_ImpactReportDocument(report, query.grantName);
        System.Callable provider = PW_ImpactReportDocument.provider();
        Blob body;
        if (format == 'Csv') {
            body = document.toCsv();
        } else if (provider != null) {
            body = document.fromProvider(provider, format);
        } else if (format == 'Pdf') {
            body = document.toPdf();
        } else {
            throw PW_Exception.validation(LABEL_NO_PROVIDER, 'No document provider is set');
        }
        return PW_ImpactReportDocument.save(fileName(query, format.toLowerCase().replace('word', 'docx')), body);
    }

    private static PW_ImpactReportSelector selectorFor(PW_ImpactReportQueryDto query) {
        Date startDate = query?.range?.startDate;
        Date endDate = query?.range?.endDate;
        List<Id> programIds = query?.programIds ?? new List<Id>();
        Boolean bad =
            startDate == null ||
            endDate == null ||
            endDate < startDate ||
            startDate.daysBetween(endDate) > MAX_DAYS ||
            programIds.size() > MAX_PROGRAMS ||
            (query.grantName ?? '').length() > MAX_GRANT_NAME;
        if (bad) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'A start date on or before the end date is needed'
            );
        }
        Set<Id> programs = new Set<Id>(programIds);
        programs.remove(null);
        return new PW_ImpactReportSelector(query.range, programs, query.chapterId);
    }

    private static PW_ImpactReportDto build(PW_ImpactReportQueryDto query, PW_ImpactReportSelector selector) {
        List<AggregateResult> hours;
        List<AggregateResult> outcomes;
        try {
            hours = selector.selectHoursByProgramAndPerson();
            outcomes = selector.selectOutcomesByMetricAndProgram();
        } catch (QueryException error) {
            throw PW_Exception.notAuthorized(error.getMessage());
        }
        return new PW_ImpactReportDocument.Tally(hours).toReport(query.range, outcomes);
    }

    private static List<PW_Time_Entry__c> read(PW_ImpactReportSelector selector) {
        try {
            return selector.selectApprovedEntries();
        } catch (QueryException error) {
            throw PW_Exception.notAuthorized(error.getMessage());
        }
    }

    private static String fileName(PW_ImpactReportQueryDto query, String extension) {
        String grant = String.isBlank(query.grantName) ? '' : ' ' + query.grantName.replaceAll('[^A-Za-z0-9 _-]', '');
        return System.Label.PW_Doc_Impact_Title +
            ' ' +
            query.range.startDate +
            ' to ' +
            query.range.endDate +
            grant +
            '.' +
            extension;
    }
}
