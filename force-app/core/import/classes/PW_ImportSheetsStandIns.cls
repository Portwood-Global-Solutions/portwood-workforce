/**
 * Stand-ins for the contract operations PW_ImportSheetsService does not have yet (PLT-017, A41/A51), so a fresh
 * build compiles. PW_ImportSheetsService extends this class; each throws PW_Error_Not_Implemented as the generated
 * stub does. MIG-006 builds them in PW_ImportSheetsService and deletes this class.
 */
public abstract inherited sharing class PW_ImportSheetsStandIns {
    /**
     * Stand-in: how far one import batch has got (A26).
     * @param batchId the batch
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public virtual PW_ImportProgressDto getImportBatch(Id batchId) {
        throw PW_ContractSupport.notImplemented('Import.getImportBatch');
    }

    /**
     * Stand-in: open a staged batch in the import wizard (A26).
     * @param batchId the batch
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public virtual PW_ImportPreviewDto openStagedBatch(Id batchId) {
        throw PW_ContractSupport.notImplemented('Import.openStagedBatch');
    }
}
