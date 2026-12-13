/**
 * Builds what the spreadsheet importer (PW_ImportSheetsService) returns: the preview of a staged
 * file, with its column matches, email problems, and likely duplicates, and a batch's counts.
 */
public inherited sharing class PW_ImportSheetsResults {
    private static final Integer MAX_ISSUES = 50;
    private static final String EMAIL = PW_ImportSheetsMapping.EMAIL;
    private static final String LABEL_EMAIL_FORMAT = 'PW_Error_Email_Format';

    private final PW_ImportSheetsSelector selector;

    /**
     * Builds the results with the importer's selector.
     * @param selector the selector
     */
    public PW_ImportSheetsResults(PW_ImportSheetsSelector selector) {
        this.selector = selector;
    }

    /**
     * An empty result for a batch.
     * @param batchId the batch
     * @param status the batch's status
     * @return the result with every count 0
     */
    public static PW_ImportRunResultDto result(Id batchId, String status) {
        PW_ImportRunResultDto result = new PW_ImportRunResultDto();
        result.batchId = batchId;
        result.status = status;
        result.created = 0;
        result.updated = 0;
        result.skipped = 0;
        result.failed = 0;
        return result;
    }

    /**
     * The batch's counts from its rows.
     * @param batch the batch
     * @return what the batch has done so far
     */
    public PW_ImportRunResultDto counts(PW_Import_Batch__c batch) {
        PW_ImportRunResultDto result = result(batch.Id, batch.PW_Status__c);
        for (AggregateResult row : selector.countRowsByStatus(batch.Id)) {
            Integer total = (Integer) row.get('total');
            String status = (String) row.get('status');
            String change = (String) row.get('change');
            result.created += change == PW_ImportSheetsRun.CREATED ? total : 0;
            result.updated += change == PW_ImportSheetsRun.UPDATED ? total : 0;
            result.skipped += status == 'Skipped' ? total : 0;
            result.failed += status == 'Problem' ? total : 0;
        }
        return result;
    }

    /**
     * The preview of a staged or mapped batch.
     * @param batch the batch
     * @param mapping its column matches
     * @param rows its rows' values
     * @return the preview
     */
    public PW_ImportPreviewDto preview(
        PW_Import_Batch__c batch,
        PW_ImportSheetsMapping mapping,
        List<Map<String, String>> rows
    ) {
        PW_ImportPreviewDto preview = new PW_ImportPreviewDto();
        preview.batchId = batch.Id;
        preview.kind = batch.PW_Kind__c;
        preview.status = batch.PW_Status__c;
        preview.rowCount = rows.size();
        preview.columns = mapping.toColumns(rows);
        preview.issues = new List<PW_ImportRowIssueDto>();
        String emailColumn = mapping.columnFor(EMAIL);
        for (Integer i = 0; i < rows.size() && emailColumn != null && preview.issues.size() < MAX_ISSUES; i++) {
            if (!PW_ImportSheetsValues.isEmail(rows[i].get(emailColumn)?.trim().toLowerCase())) {
                preview.issues.add(issue(i + 1, emailColumn));
            }
        }
        preview.likelyDuplicates = batch.PW_Kind__c == PW_ImportSheetsMapping.KIND_VOLUNTEERS
            ? duplicates(mapping, rows)
            : 0;
        return preview;
    }

    private Integer duplicates(PW_ImportSheetsMapping mapping, List<Map<String, String>> rows) {
        Map<String, Contact> found = selector.contactsByEmail(mapping.valuesOf(rows, EMAIL), new Set<String>());
        String emailColumn = mapping.columnFor(EMAIL);
        Integer count = 0;
        for (Map<String, String> row : rows) {
            count += found.containsKey(row.get(emailColumn)?.trim().toLowerCase()) ? 1 : 0;
        }
        return count;
    }

    private static PW_ImportRowIssueDto issue(Integer rowNumber, String column) {
        PW_ImportRowIssueDto issue = new PW_ImportRowIssueDto();
        issue.rowNumber = rowNumber;
        issue.column = column;
        issue.messageKey = LABEL_EMAIL_FORMAT;
        return issue;
    }
}
