/**
 * The Sheets part of the Import service: the spreadsheet importer. An admin stages a CSV file (one
 * Import Batch, one Import Row per line), matches its columns to Portwood fields, tries the first
 * 10 rows, runs the rest in PW_ImportJob, and can undo the whole batch for 7 days. Every read and
 * write runs in user mode. Each row records What It Did and, for an update, the fields' old
 * values, so undo removes what the batch made and puts back what it changed.
 */
public with sharing class PW_ImportSheetsService extends PW_ImportSheetsStandIns implements PW_IImportSheetsService {
    @TestVisible
    private static final Integer TRIAL_ROWS = 10;
    @TestVisible
    private static final Integer MAX_CHUNK = 200;
    @TestVisible
    private static final Integer UNDO_DAYS = 7;
    private static final Integer MAX_FILE_ROWS = PW_ImportSheetsCsv.MAX_ROWS;
    private static final Integer JOB_SCOPE = 200;
    private static final Integer TEXT_MAX = 255;
    private static final String PENDING = PW_ImportSheetsRun.PENDING;
    private static final String CREATED = PW_ImportSheetsRun.CREATED;
    private static final String LABEL_TRIAL_FIRST = 'PW_Error_Mig_Trial_First';
    private static final String LABEL_UNDO_EXPIRED = 'PW_Error_Mig_Undo_Expired';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';

    private final PW_ImportSheetsSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_ImportSheetsService() {
        this.selector = new PW_ImportSheetsSelector();
    }

    /**
     * Reads a CSV file, saves it and one Import Row per line, guesses the column matches, and
     * counts likely duplicates.
     * @param upload the kind and the file
     * @return the preview
     */
    public PW_ImportPreviewDto stageFile(PW_ImportFileDto upload) {
        Boolean bad =
            upload == null ||
            !PW_ImportSheetsMapping.FIELDS_OF.containsKey(upload.kind) ||
            String.isBlank(upload.file?.fileName) ||
            String.isBlank(upload.file?.fileBase64) ||
            upload.file.fileName.length() > TEXT_MAX;
        if (bad) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A kind, a file name, and a file are needed');
        }
        PW_ImportSheetsCsv sheet = new PW_ImportSheetsCsv().read(upload.file.fileBase64);
        ContentVersion file = new ContentVersion(
            Title = upload.file.fileName,
            PathOnClient = upload.file.fileName,
            VersionData = EncodingUtil.base64Decode(upload.file.fileBase64)
        );
        Database.insert(file, AccessLevel.USER_MODE);
        PW_ImportSheetsMapping mapping = new PW_ImportSheetsMapping().guess(upload.kind, sheet.header);
        PW_Import_Batch__c batch = new PW_Import_Batch__c(
            Name = upload.file.fileName.left(80),
            PW_Source__c = 'Spreadsheet',
            PW_Kind__c = upload.kind,
            PW_Target_Object__c = String.valueOf(PW_ImportSheetsRun.TARGET_OF.get(upload.kind)),
            PW_Status__c = 'Draft',
            PW_File_Id__c = file.Id
        );
        Database.insert(batch, AccessLevel.USER_MODE);
        List<PW_Import_Row__c> rows = new List<PW_Import_Row__c>();
        for (Integer i = 0; i < sheet.rows.size(); i++) {
            rows.add(
                new PW_Import_Row__c(
                    PW_Import_Batch__c = batch.Id,
                    PW_Row_Index__c = i + 1,
                    PW_Raw_Json__c = JSON.serialize(sheet.rows[i]),
                    PW_Status__c = PENDING
                )
            );
        }
        Database.insert(rows, AccessLevel.USER_MODE);
        return new PW_ImportSheetsResults(selector).preview(batch, mapping, sheet.rows);
    }

    /**
     * Saves the column matches and what to do with duplicates.
     * @param input the Match columns step's answers
     * @return the preview with the saved matches
     */
    public PW_ImportPreviewDto saveMapping(PW_MappingInputDto input) {
        PW_Import_Batch__c batch = requireBatch(input?.batchId);
        if (!new Set<String>{ 'Draft', 'Mapped', 'Checked' }.contains(batch.PW_Status__c)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The batch has already run');
        }
        PW_ImportSheetsMapping mapping = new PW_ImportSheetsMapping().fromInput(batch.PW_Kind__c, input);
        batch.PW_Status__c = 'Mapped';
        Database.update(batch, AccessLevel.USER_MODE);
        new PW_ImportJob.MappingStore().write(batch.Id, JSON.serialize(mapping));
        List<Map<String, String>> values = new List<Map<String, String>>();
        for (PW_Import_Row__c row : selector.selectRows(batch.Id, new Set<String>{ PENDING }, MAX_FILE_ROWS)) {
            values.add((Map<String, String>) JSON.deserialize(row.PW_Raw_Json__c ?? '{}', Map<String, String>.class));
        }
        return new PW_ImportSheetsResults(selector).preview(batch, mapping, values);
    }

    /**
     * Imports the first 10 pending rows so the admin can check them.
     * @param batchId the batch
     * @return what the trial did
     */
    public PW_ImportRunResultDto runTrial(Id batchId) {
        PW_Import_Batch__c batch = requireBatch(batchId);
        if (batch.PW_Status__c != 'Mapped' && batch.PW_Status__c != 'Checked') {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Match the columns before a trial');
        }
        List<PW_Import_Row__c> rows = selector.selectRows(batch.Id, new Set<String>{ PENDING }, TRIAL_ROWS);
        PW_ImportRunResultDto result = new PW_ImportSheetsRun(batch, selector).importRows(rows);
        batch.PW_Status__c = 'Checked';
        batch.PW_Started_At__c = batch.PW_Started_At__c ?? Datetime.now();
        Database.update(batch, AccessLevel.USER_MODE);
        result.status = batch.PW_Status__c;
        result.undoUntil = batch.PW_Started_At__c.addDays(UNDO_DAYS);
        return result;
    }

    /**
     * Starts PW_ImportJob for the rest of the rows, once a trial has run.
     * @param batchId the batch
     * @return the batch's counts so far, with status Importing
     */
    public PW_ImportRunResultDto runImport(Id batchId) {
        PW_Import_Batch__c batch = requireBatch(batchId);
        if (batch.PW_Status__c != 'Checked') {
            throw PW_Exception.validation(LABEL_TRIAL_FIRST, 'The batch has not had a trial');
        }
        batch.PW_Status__c = 'Importing';
        Database.update(batch, AccessLevel.USER_MODE);
        Database.executeBatch(new PW_ImportJob(batch.Id), JOB_SCOPE);
        return new PW_ImportSheetsResults(selector).counts(batch);
    }

    /**
     * Imports one chunk of pending rows: the import job's work. One bad row is marked Problem and
     * the rest go on.
     * @param batchId the batch
     * @param rowIds at most 200 rows of the batch
     * @return what the chunk did
     */
    public PW_ImportRunResultDto importChunk(Id batchId, List<Id> rowIds) {
        if (rowIds == null) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'No rows');
        }
        if (rowIds.size() > MAX_CHUNK) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'More than ' + MAX_CHUNK + ' rows');
        }
        PW_Import_Batch__c batch = requireBatch(batchId);
        List<PW_Import_Row__c> rows = selector.selectRowsById(
            batch.Id,
            new Set<Id>(rowIds),
            new Set<String>{ PENDING }
        );
        PW_ImportRunResultDto result = new PW_ImportSheetsRun(batch, selector).importRows(rows);
        result.status = batch.PW_Status__c;
        return result;
    }

    /**
     * Marks a running import Completed, or Failed when rows are still pending. Called by
     * PW_ImportJob when it finishes.
     * @param batchId the batch
     */
    public void completeImport(Id batchId) {
        PW_Import_Batch__c batch = requireBatch(batchId);
        batch.PW_Status__c = selector.selectRows(batch.Id, new Set<String>{ PENDING }, 1).isEmpty()
            ? 'Completed'
            : 'Failed';
        batch.PW_Completed_At__c = Datetime.now();
        Database.update(batch, AccessLevel.USER_MODE);
    }

    /**
     * Removes every record the batch made and puts back what it changed, within 7 days.
     * @param batchId the batch
     * @return what the undo did, with status Undone
     */
    public PW_ImportRunResultDto undoImport(Id batchId) {
        PW_Import_Batch__c batch = requireBatch(batchId);
        Datetime since = batch.PW_Completed_At__c ?? batch.PW_Started_At__c;
        if (since == null || batch.PW_Status__c == 'Undone' || since.addDays(UNDO_DAYS) < Datetime.now()) {
            throw PW_Exception.validation(LABEL_UNDO_EXPIRED, 'The undo window has passed');
        }
        List<PW_Import_Row__c> rows = selector.selectRows(
            batch.Id,
            new Set<String>{ PW_ImportSheetsRun.IMPORTED },
            MAX_FILE_ROWS
        );
        List<Id> made = new List<Id>();
        List<SObject> restored = new List<SObject>();
        for (PW_Import_Row__c row : rows) {
            addUndo(row, made, restored);
            row.PW_Status__c = PENDING;
            row.PW_Record_Id__c = null;
            row.PW_Change__c = null;
            row.PW_Before_Json__c = null;
        }
        Database.delete(made, true, AccessLevel.USER_MODE);
        Database.update(restored, AccessLevel.USER_MODE);
        Database.update(rows, AccessLevel.USER_MODE);
        batch.PW_Status__c = 'Undone';
        Database.update(batch, AccessLevel.USER_MODE);
        PW_ImportRunResultDto result = PW_ImportSheetsResults.result(batch.Id, batch.PW_Status__c);
        result.created = made.size();
        result.updated = restored.size();
        return result;
    }

    private static void addUndo(PW_Import_Row__c row, List<Id> made, List<SObject> restored) {
        if (row.PW_Change__c == CREATED) {
            made.add(row.PW_Record_Id__c);
        } else if (String.isNotBlank(row.PW_Before_Json__c)) {
            restored.add(PW_ImportSheetsValues.restored(row.PW_Record_Id__c, row.PW_Before_Json__c));
        }
    }

    private PW_Import_Batch__c requireBatch(Id batchId) {
        List<PW_Import_Batch__c> batches = batchId == null
            ? new List<PW_Import_Batch__c>()
            : (List<PW_Import_Batch__c>) selector.selectById(new Set<Id>{ batchId });
        if (batches.isEmpty()) {
            throw PW_Exception.validation(LABEL_NOT_FOUND, 'No such Import Batch');
        }
        return batches[0];
    }
}
