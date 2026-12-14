/**
 * The on-demand job that imports a spreadsheet batch after its trial: one chunk of up to 200
 * pending Import Rows per execute, through Import.importChunk, then marks the batch Completed (or
 * Failed when rows are still pending). Started by Import.runImport. Runs in user mode as the admin
 * who started it, so it can do nothing that admin could not. MappingStore is the importer's one
 * system-mode piece.
 */
public with sharing class PW_ImportJob implements Database.Batchable<SObject> {
    private static final String SOURCE = 'PW_ImportJob';
    private final Id batchId;

    /**
     * Builds the job for one batch.
     * @param batchId the Import Batch
     */
    public PW_ImportJob(Id batchId) {
        this.batchId = batchId;
    }

    /**
     * The batch's pending rows.
     * @param context the batch context
     * @return the query locator
     */
    public Database.QueryLocator start(Database.BatchableContext context) {
        return new PW_ImportSheetsSelector().pendingRowsLocator(batchId);
    }

    /**
     * Imports one chunk. An unexpected error is logged and the chunk's rows stay pending, so the
     * batch finishes as Failed.
     * @param context the batch context
     * @param scope the rows
     */
    public void execute(Database.BatchableContext context, List<PW_Import_Row__c> scope) {
        try {
            PW_ImportServices.sheets()
                .importChunk(batchId, new List<Id>(new Map<Id, PW_Import_Row__c>(scope).keySet()));
        } catch (Exception error) {
            PW_ErrorLog.log(SOURCE, error, batchId);
        }
    }

    /**
     * Marks the batch Completed or Failed.
     * @param context the batch context
     */
    public void finish(Database.BatchableContext context) {
        new PW_ImportSheetsService().completeImport(batchId);
    }

    /**
     * Reads and writes an Import Batch's saved column matches (Field Mapping).
     *
     * Why system mode and without sharing: Field Mapping is an Apex-only field in the score, so no
     * permission set grants it, not even Portwood Admin's. The importer reads and writes only this
     * one field, only for a batch the caller has already read in user mode (and, for a write,
     * updated in user mode), and the value is JSON the importer builds from its own field
     * allow-list, never text from the file.
     */
    public without sharing class MappingStore {
        /**
         * The batch's saved column matches.
         * @param batchId the batch
         * @return the JSON, or null when none is saved
         */
        public String read(Id batchId) {
            List<PW_Import_Batch__c> batches = [
                SELECT PW_Mapping_Json__c
                FROM PW_Import_Batch__c
                WHERE Id = :batchId
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            return batches.isEmpty() ? null : batches[0].PW_Mapping_Json__c;
        }

        /**
         * Saves the batch's column matches.
         * @param batchId the batch
         * @param mappingJson the JSON the importer built
         */
        public void write(Id batchId, String mappingJson) {
            Database.update(
                new PW_Import_Batch__c(Id = batchId, PW_Mapping_Json__c = mappingJson),
                AccessLevel.SYSTEM_MODE
            );
        }
    }
}
