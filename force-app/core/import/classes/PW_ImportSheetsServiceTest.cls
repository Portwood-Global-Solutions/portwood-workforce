/**
 * Tests for PW_ImportSheetsService: staging a CSV file, saving its column matches, the 10-row
 * trial, starting the import job, and undo. Every call runs as a Portwood Admin.
 */
@IsTest(testFor='ApexClass:PW_ImportSheetsService')
private class PW_ImportSheetsServiceTest {
    @IsTest
    static void stageFileGuessesColumnsAndCountsDuplicates() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            for (Integer i = 1; i <= 3; i++) {
                PW_TestDataFactory.contact().withEmail('ann' + i + '@example.org').insertOne();
            }
            Test.startTest();
            PW_ImportPreviewDto preview = PW_ImportSheetsTestData.stage(
                'Volunteers',
                'people.csv',
                PW_ImportSheetsTestData.people(25)
            );
            Test.stopTest();

            Assert.areEqual(25, preview.rowCount, 'Every line should be a row');
            Assert.areEqual(3, preview.likelyDuplicates, 'Three rows match existing people');
            Assert.areEqual('Draft', preview.status, 'A staged batch is a draft');
            Assert.areEqual('Email', preview.columns[2].targetField, 'Email Address should match Email');
            Assert.areEqual(3, preview.columns[2].sampleValues.size(), 'Three sample values should be shown');
            Assert.isNull(preview.columns[4].targetField, 'Skills should match nothing');
            Assert.isTrue(preview.issues.isEmpty(), 'Every email is good');
            PW_Import_Batch__c batch = [
                SELECT PW_Source__c, PW_File_Id__c, PW_Target_Object__c
                FROM PW_Import_Batch__c
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Spreadsheet', batch.PW_Source__c, 'The batch comes from a spreadsheet');
            Assert.isNotNull(batch.PW_File_Id__c, 'The file should be saved');
            Assert.areEqual('Contact', batch.PW_Target_Object__c, 'Volunteers fill Contacts');
            Assert.areEqual(25, PW_ImportSheetsTestData.rows(batch.Id).size(), 'One row per line');
            Assert.areEqual('Pending', PW_ImportSheetsTestData.rows(batch.Id)[0].PW_Status__c, 'Rows start pending');
            Assert.areEqual(0, PW_ImportSheetsTestData.contactsNamed('Ann%'), 'No Contact is created yet');
        }
    }

    @IsTest
    static void stageFileRefusesBadFilesAndAnswers() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            PW_ImportFileDto binary = new PW_ImportFileDto();
            binary.kind = 'Volunteers';
            binary.file = new PW_FileInputDto();
            binary.file.fileName = 'people.xlsx';
            binary.file.fileBase64 = EncodingUtil.base64Encode(EncodingUtil.convertFromHex('504b0304ff00fe01'));
            try {
                PW_ImportSheetsTestData.service().stageFile(binary);
                Assert.fail('A file that is not text should be refused');
            } catch (PW_Exception error) {
                PW_ImportSheetsTestData.assertRefused('PW_Error_Mig_Bad_File', error);
            }
            List<List<String>> bad = new List<List<String>>{
                new List<String>{ 'Volunteers', 'people.csv', PW_ImportSheetsTestData.HEADER, 'PW_Error_Mig_Bad_File' },
                new List<String>{ 'Volunteers', '', PW_ImportSheetsTestData.people(2), 'PW_Error_Validation' },
                new List<String>{ 'Volunteers', 'people.csv', null, 'PW_Error_Validation' },
                new List<String>{
                    'Volunteers for Salesforce',
                    'people.csv',
                    PW_ImportSheetsTestData.people(2),
                    'PW_Error_Validation'
                }
            };
            for (List<String> each : bad) {
                try {
                    PW_ImportSheetsTestData.stage(each[0], each[1], each[2]);
                    Assert.fail('The file should be refused: ' + each);
                } catch (PW_Exception error) {
                    PW_ImportSheetsTestData.assertRefused(each[3], error);
                }
            }
            try {
                PW_ImportSheetsTestData.service().stageFile(null);
                Assert.fail('A missing upload should be refused');
            } catch (PW_Exception error) {
                PW_ImportSheetsTestData.assertRefused('PW_Error_Validation', error);
            }
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Import_Batch__c WITH SYSTEM_MODE], 'No batch should be saved');
        }
    }

    @IsTest
    static void stageFileRunsInUserMode() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            try {
                PW_ImportSheetsTestData.stage('Volunteers', 'people.csv', PW_ImportSheetsTestData.people(2));
                Assert.fail('A user with no Portwood access should be refused');
            } catch (Exception error) {
                Assert.isNotNull(error.getMessage(), 'The call should be refused');
            }
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Import_Batch__c WITH SYSTEM_MODE], 'No batch should be saved');
    }

    @IsTest
    static void saveMappingKeepsTheMatches() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            PW_ImportPreviewDto staged = PW_ImportSheetsTestData.stage(
                'Volunteers',
                'people.csv',
                PW_ImportSheetsTestData.people(5) + '\r\nBad,Row,not-an-email,1,x'
            );
            Test.startTest();
            PW_ImportPreviewDto preview = PW_ImportSheetsTestData.service()
                .saveMapping(PW_ImportSheetsTestData.mapping(staged, 'Skip'));
            Test.stopTest();

            Assert.areEqual('Mapped', preview.status, 'The batch should be mapped');
            Assert.areEqual(6, preview.rowCount, 'Every row should be counted');
            Assert.areEqual(1, preview.issues.size(), 'The bad email should be an issue');
            Assert.areEqual('PW_Error_Email_Format', preview.issues[0].messageKey, 'The issue names the email problem');
            Assert.areEqual(6, preview.issues[0].rowNumber, 'The issue names its row');
        }
    }

    @IsTest
    static void runTrialImportsTenRowsAndUndoPutsThemBack() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            Contact ava = PW_TestDataFactory.contact()
                .withEmail('ann1@example.org')
                .put('MobilePhone', '555-9999')
                .insertOne();
            Id batchId = PW_ImportSheetsTestData.stagedAndMapped(25, 'Update Existing');
            Test.startTest();
            PW_ImportRunResultDto trial = PW_ImportSheetsTestData.service().runTrial(batchId);
            Test.stopTest();

            Assert.areEqual(
                9,
                trial.created,
                'Nine new people; first problem: ' + PW_ImportSheetsTestData.firstProblem(batchId)
            );
            Assert.areEqual(1, trial.updated, 'One existing person updated');
            Assert.areEqual(0, trial.skipped + trial.failed, 'Nothing skipped or failed');
            Assert.areEqual('Checked', trial.status, 'The batch is checked');
            Assert.isNotNull(trial.undoUntil, 'The trial can be undone');
            List<PW_Import_Row__c> saved = PW_ImportSheetsTestData.rows(batchId);
            Assert.areEqual('Imported', saved[9].PW_Status__c, 'Row 10 is imported');
            Assert.isNotNull(saved[0].PW_Record_Id__c, 'An imported row has its record');
            Assert.areEqual('Updated', saved[0].PW_Change__c, 'Row 1 updated Ava');
            Assert.areEqual('Pending', saved[10].PW_Status__c, 'Row 11 is still pending');
            Assert.areEqual(
                '555-0101',
                [SELECT MobilePhone FROM Contact WHERE Id = :ava.Id WITH SYSTEM_MODE].MobilePhone,
                'Ava has the Mobile from the file'
            );

            PW_ImportRunResultDto undone = PW_ImportSheetsTestData.service().undoImport(batchId);
            Assert.areEqual('Undone', undone.status, 'The batch is undone');
            Assert.areEqual(9, undone.created, 'The nine new people are removed');
            Assert.areEqual(1, [SELECT COUNT() FROM Contact WITH SYSTEM_MODE], 'Only Ava is left');
            Assert.areEqual(
                '555-9999',
                [SELECT MobilePhone FROM Contact WHERE Id = :ava.Id WITH SYSTEM_MODE].MobilePhone,
                'Ava has her old Mobile back'
            );
            try {
                PW_ImportSheetsTestData.service().undoImport(batchId);
                Assert.fail('An undone batch cannot be undone again');
            } catch (PW_Exception error) {
                PW_ImportSheetsTestData.assertRefused('PW_Error_Mig_Undo_Expired', error);
            }
        }
    }

    @IsTest
    static void runTrialAndRunImportRefuseTheWrongBatch() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            Id draft = PW_ImportSheetsTestData.stage('Volunteers', 'people.csv', PW_ImportSheetsTestData.people(2))
                .batchId;
            Id mapped = PW_ImportSheetsTestData.stagedAndMapped(2, null);
            Map<String, String> refusals = new Map<String, String>();
            try {
                PW_ImportSheetsTestData.service().runTrial(draft);
            } catch (PW_Exception error) {
                refusals.put('trial draft', error.getLabelKey());
            }
            try {
                PW_ImportSheetsTestData.service().runTrial(null);
            } catch (PW_Exception error) {
                refusals.put('trial missing', error.getLabelKey());
            }
            try {
                PW_ImportSheetsTestData.service().runImport(mapped);
            } catch (PW_Exception error) {
                refusals.put('run untried', error.getLabelKey());
            }
            try {
                PW_ImportSheetsTestData.service().undoImport(mapped);
            } catch (PW_Exception error) {
                refusals.put('undo unrun', error.getLabelKey());
            }
            Assert.areEqual('PW_Error_Validation', refusals.get('trial draft'), 'A draft cannot be tried');
            Assert.areEqual('PW_Error_Not_Found', refusals.get('trial missing'), 'A missing batch is not found');
            Assert.areEqual('PW_Error_Mig_Trial_First', refusals.get('run untried'), 'A run needs a trial first');
            Assert.areEqual(
                'PW_Error_Mig_Undo_Expired',
                refusals.get('undo unrun'),
                'A batch that never ran cannot be undone'
            );
            Assert.areEqual(0, PW_ImportSheetsTestData.contactsNamed('Ann%'), 'No Contact was created');
        }
    }

    @IsTest
    static void runImportFinishesTheRestInTheJob() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            Id batchId = PW_ImportSheetsTestData.stagedAndMapped(25, 'Update Existing');
            PW_ImportSheetsTestData.service().runTrial(batchId);
            Test.startTest();
            PW_ImportRunResultDto started = PW_ImportSheetsTestData.service().runImport(batchId);
            Test.stopTest();

            Assert.areEqual('Importing', started.status, 'The import is running');
            Assert.areEqual(10, started.created, 'The trial rows are counted');
            PW_Import_Batch__c batch = [
                SELECT PW_Status__c, PW_Completed_At__c
                FROM PW_Import_Batch__c
                WHERE Id = :batchId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Completed', batch.PW_Status__c, 'The job completes the batch');
            Assert.isNotNull(batch.PW_Completed_At__c, 'The batch has a Completed At');
            Assert.areEqual(25, PW_ImportSheetsTestData.contactsNamed('Ann%'), 'Every person is imported');
            Assert.isFalse(
                PW_TriggerHandler.isBypassed(Contact.SObjectType),
                'The Contact trigger is no longer bypassed'
            );
        }
    }

    @IsTest
    static void importChunkRefusesTooManyOrNoRows() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            Id batchId = PW_ImportSheetsTestData.stagedAndMapped(1, null);
            List<Id> tooMany = new List<Id>();
            for (Integer i = 0; i <= PW_ImportSheetsService.MAX_CHUNK; i++) {
                tooMany.add(batchId);
            }
            try {
                PW_ImportSheetsTestData.service().importChunk(batchId, tooMany);
                Assert.fail('201 rows should be refused');
            } catch (PW_Exception error) {
                PW_ImportSheetsTestData.assertRefused('PW_Error_Too_Many', error);
            }
            try {
                PW_ImportSheetsTestData.service().importChunk(batchId, null);
                Assert.fail('No rows should be refused');
            } catch (PW_Exception error) {
                PW_ImportSheetsTestData.assertRefused('PW_Error_Validation', error);
            }
            Assert.areEqual(
                'Pending',
                PW_ImportSheetsTestData.rows(batchId)[0].PW_Status__c,
                'The row is still pending'
            );
        }
    }

    @IsTest
    static void undoIsRefusedAfterSevenDays() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            PW_Import_Batch__c old = PW_TestDataFactoryOperations.importBatch()
                .put('PW_Status__c', 'Completed')
                .put('PW_Completed_At__c', Datetime.now().addDays(-PW_ImportSheetsService.UNDO_DAYS - 1))
                .insertOne();
            try {
                PW_ImportSheetsTestData.service().undoImport(old.Id);
                Assert.fail('An old import cannot be undone');
            } catch (PW_Exception error) {
                PW_ImportSheetsTestData.assertRefused('PW_Error_Mig_Undo_Expired', error);
            }
        }
    }
}
