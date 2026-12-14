/**
 * Tests for PW_ImportJob: one batch of 200 pending rows goes through Import.importChunk, and the
 * finish marks the Import Batch Completed, or Failed when rows are left.
 */
@IsTest(testFor='ApexClass:PW_ImportJob')
private class PW_ImportJobTest {
    private static Id staged(Integer count) {
        return PW_ImportSheetsTestData.stagedAndMapped(count, null);
    }

    @IsTest
    static void oneBatchOf200ImportsAndCompletes() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            Id batchId = staged(200);
            Test.startTest();
            Database.executeBatch(new PW_ImportJob(batchId), 200);
            Test.stopTest();

            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM PW_Import_Row__c
                    WHERE PW_Import_Batch__c = :batchId AND PW_Status__c = 'Imported'
                    WITH SYSTEM_MODE
                ],
                '200 rows are imported'
            );
            PW_Import_Batch__c batch = [
                SELECT PW_Status__c, PW_Completed_At__c
                FROM PW_Import_Batch__c
                WHERE Id = :batchId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Completed', batch.PW_Status__c, 'The batch is completed');
            Assert.isNotNull(batch.PW_Completed_At__c, 'The batch has a Completed At');
        }
    }

    @IsTest
    static void aFailedChunkLeavesTheBatchFailed() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            Id batchId = staged(2);
            PW_ImportJob job = new PW_ImportJob(batchId);
            List<PW_Import_Row__c> scope = [
                SELECT Id
                FROM PW_Import_Row__c
                WHERE PW_Import_Batch__c = :batchId
                WITH SYSTEM_MODE
            ];
            PW_ServiceRegistry.setOverride('PW_ImportSheetsService', new PW_ImportSheetsServiceStub());
            Test.startTest();
            job.execute(null, scope);
            job.finish(null);
            Test.stopTest();

            Assert.areEqual(
                'Failed',
                [SELECT PW_Status__c FROM PW_Import_Batch__c WHERE Id = :batchId WITH SYSTEM_MODE].PW_Status__c,
                'Rows left pending fail the batch'
            );
        }
    }
}
