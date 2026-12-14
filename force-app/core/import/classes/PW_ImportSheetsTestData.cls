/**
 * Shared setup for the spreadsheet importer tests: an admin, a CSV file of people, and the staging
 * and column-matching calls every test starts from.
 */
@IsTest(testFor='ApexClass:PW_ImportSheetsService')
public class PW_ImportSheetsTestData {
    /** The columns of the people file. */
    public static final String HEADER = 'First Name,Last Name,Email Address,Mobile,Skills';

    /**
     * A Standard User with the Portwood Admin permission set.
     * @return the user
     */
    public static User admin() {
        return PW_TestDataFactory.createUser('Standard User', new List<String>{ 'PW_Admin' });
    }

    /**
     * The Sheets part of the Import service, as callers get it.
     * @return the service
     */
    public static PW_IImportSheetsService service() {
        return PW_ImportServices.sheets();
    }

    /**
     * A CSV file of people, ann1@example.org onward.
     * @param count how many rows
     * @return the file text
     */
    public static String people(Integer count) {
        List<String> lines = new List<String>{ HEADER };
        for (Integer i = 1; i <= count; i++) {
            lines.add('Ann' + i + ',Lee' + i + ',ann' + i + '@example.org,555-010' + i + ',sorting');
        }
        return String.join(lines, '\r\n');
    }

    /**
     * Stages a file through the service.
     * @param kind the import kind
     * @param fileName the file name
     * @param text the file text, or null for no file
     * @return the preview
     */
    public static PW_ImportPreviewDto stage(String kind, String fileName, String text) {
        PW_ImportFileDto upload = new PW_ImportFileDto();
        upload.kind = kind;
        upload.file = new PW_FileInputDto();
        upload.file.fileName = fileName;
        upload.file.fileBase64 = text == null ? null : EncodingUtil.base64Encode(Blob.valueOf(text));
        return service().stageFile(upload);
    }

    /**
     * The Match columns answers that keep the guessed matches.
     * @param preview the staged preview
     * @param duplicateAction what to do with people already in the org, or null
     * @return the answers
     */
    public static PW_MappingInputDto mapping(PW_ImportPreviewDto preview, String duplicateAction) {
        PW_MappingInputDto input = new PW_MappingInputDto();
        input.batchId = preview.batchId;
        input.columns = preview.columns;
        input.duplicateAction = duplicateAction;
        return input;
    }

    /**
     * Stages a people file and saves its guessed matches.
     * @param count how many rows
     * @param duplicateAction what to do with people already in the org, or null
     * @return the batch
     */
    public static Id stagedAndMapped(Integer count, String duplicateAction) {
        PW_ImportPreviewDto preview = stage('Volunteers', 'people.csv', people(count));
        service().saveMapping(mapping(preview, duplicateAction));
        return preview.batchId;
    }

    /**
     * A batch's rows in file order.
     * @param batchId the batch
     * @return the rows
     */
    public static List<PW_Import_Row__c> rows(Id batchId) {
        return [
            SELECT PW_Row_Index__c, PW_Status__c, PW_Record_Id__c, PW_Change__c, PW_Problem__c
            FROM PW_Import_Row__c
            WHERE PW_Import_Batch__c = :batchId
            WITH SYSTEM_MODE
            ORDER BY PW_Row_Index__c
            LIMIT 10000
        ];
    }

    /**
     * The Ids of a batch's pending rows.
     * @param batchId the batch
     * @return the Ids
     */
    public static List<Id> pendingRowIds(Id batchId) {
        List<Id> rowIds = new List<Id>();
        for (PW_Import_Row__c row : rows(batchId)) {
            if (row.PW_Status__c == 'Pending') {
                rowIds.add(row.Id);
            }
        }
        return rowIds;
    }

    /**
     * The first row's problem, to explain a failed count.
     * @param batchId the batch
     * @return the problem, or none
     */
    public static String firstProblem(Id batchId) {
        for (PW_Import_Row__c row : rows(batchId)) {
            if (row.PW_Problem__c != null) {
                return row.PW_Problem__c;
            }
        }
        return 'none';
    }

    /**
     * Counts Contacts by first name.
     * @param pattern a LIKE pattern
     * @return the count
     */
    public static Integer contactsNamed(String pattern) {
        return [SELECT COUNT() FROM Contact WHERE FirstName LIKE :pattern WITH SYSTEM_MODE];
    }

    /**
     * Asserts a refusal's label key.
     * @param key the expected key
     * @param error the refusal
     */
    public static void assertRefused(String key, PW_Exception error) {
        Assert.areEqual(key, error.getLabelKey(), 'The call should be refused with ' + key);
    }
}
