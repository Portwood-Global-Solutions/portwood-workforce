/**
 * Tests for PW_ImportSheetsRun through Import.importChunk and Import.runTrial: matching people,
 * duplicates, bad rows, hours and shifts, and the 200-row budget.
 */
@IsTest(testFor='ApexClass:PW_ImportSheetsRun')
private class PW_ImportSheetsRunTest {
    @IsTest
    static void duplicatesCanBeSkippedOrAddedAgain() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            PW_TestDataFactory.contact().withEmail('ann1@example.org').insertOne();
            PW_ImportRunResultDto skipped = PW_ImportSheetsTestData.service()
                .runTrial(PW_ImportSheetsTestData.stagedAndMapped(2, 'Skip'));
            Assert.areEqual(1, skipped.skipped, 'The duplicate is skipped');
            Assert.areEqual(1, skipped.created, 'The new person is created');
            PW_ImportRunResultDto added = PW_ImportSheetsTestData.service()
                .runTrial(PW_ImportSheetsTestData.stagedAndMapped(1, 'Create New'));
            Assert.areEqual(1, added.created, 'The duplicate is added again');
            Assert.areEqual(
                2,
                [SELECT COUNT() FROM Contact WHERE Email = 'ann1@example.org' WITH SYSTEM_MODE],
                'There are now two'
            );
        }
    }

    @IsTest
    static void importChunkMarksABadRowAndGoesOn() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            PW_ImportPreviewDto preview = PW_ImportSheetsTestData.stage(
                'Volunteers',
                'people.csv',
                PW_ImportSheetsTestData.people(2) + '\nBad,Row,not-an-email,1,x\n,NoFirst,ok@example.org,,\nNo,Last,,,'
            );
            PW_ImportSheetsTestData.service().saveMapping(PW_ImportSheetsTestData.mapping(preview, null));
            List<Id> rowIds = new List<Id>(
                new Map<Id, PW_Import_Row__c>(PW_ImportSheetsTestData.rows(preview.batchId)).keySet()
            );
            PW_ImportRunResultDto result = PW_ImportSheetsTestData.service().importChunk(preview.batchId, rowIds);

            Assert.areEqual(
                3,
                result.created,
                'The good rows are created; first problem: ' + PW_ImportSheetsTestData.firstProblem(preview.batchId)
            );
            Assert.areEqual(2, result.failed, 'The rows with no good email fail');
            List<PW_Import_Row__c> saved = PW_ImportSheetsTestData.rows(preview.batchId);
            Assert.areEqual('Problem', saved[2].PW_Status__c, 'The bad email row is a problem');
            Assert.isNotNull(saved[2].PW_Problem__c, 'The problem is said in plain words');
            Assert.areEqual('Imported', saved[3].PW_Status__c, 'A row with no first name is still imported');
        }
    }

    @IsTest
    static void importChunkSaves200RowsWithinBudget() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            Id batchId = PW_ImportSheetsTestData.stagedAndMapped(210, 'Update Existing');
            PW_ImportSheetsTestData.service().runTrial(batchId);
            List<Id> rowIds = PW_ImportSheetsTestData.pendingRowIds(batchId);
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            PW_ImportRunResultDto result = PW_ImportSheetsTestData.service().importChunk(batchId, rowIds);
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Test.stopTest();

            Assert.areEqual(
                200,
                result.created,
                '200 people are created; first problem: ' + PW_ImportSheetsTestData.firstProblem(batchId)
            );
            Assert.isTrue(queries <= 10, 'importChunk should stay within 10 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 8, 'importChunk should stay within 8 DML statements, used ' + dml);
        }
    }

    @IsTest
    static void importsHoursAndShifts() {
        User staff = PW_ImportSheetsTestData.admin();
        System.runAs(staff) {
            Contact ann = PW_TestDataFactory.contact().withEmail('ann@example.org').insertOne();
            PW_Program__c program = PW_TestDataFactoryPrograms.program().put('Name', 'Food Bank').insertOne();
            PW_TestDataFactoryPrograms.role().withProgram(program.Id).put('Name', 'Sorter').insertOne();
            PW_ImportPreviewDto hours = PW_ImportSheetsTestData.stage(
                'Hours',
                'hours.csv',
                'Email,Date,Hours,Program\nann@example.org,2026-03-01,4.5,Food Bank\nnobody@example.org,3/2/2026,2,'
            );
            Assert.areEqual('PW_Date__c', hours.columns[1].targetField, 'Date should match the hours date');
            PW_ImportSheetsTestData.service().saveMapping(PW_ImportSheetsTestData.mapping(hours, null));
            PW_ImportRunResultDto hoursResult = PW_ImportSheetsTestData.service().runTrial(hours.batchId);
            Assert.areEqual(1, hoursResult.created, 'One time entry is created');
            Assert.areEqual(1, hoursResult.failed, 'An unknown person fails');
            PW_Time_Entry__c entry = [
                SELECT PW_Contact__c, PW_Hours__c, PW_Program__c, PW_Status__c
                FROM PW_Time_Entry__c
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(ann.Id, entry.PW_Contact__c, 'The hours belong to Ann');
            Assert.areEqual(4.5, entry.PW_Hours__c, 'The hours are saved');
            Assert.areEqual(program.Id, entry.PW_Program__c, 'The program is found by name');
            Assert.areEqual('Approved', entry.PW_Status__c, 'Imported hours are approved');

            PW_ImportPreviewDto shifts = PW_ImportSheetsTestData.stage(
                'Shifts',
                'shifts.csv',
                'Role,Start,End,Capacity\nSorter,2027-01-02 09:00:00,2027-01-02 12:00:00,4'
            );
            PW_ImportSheetsTestData.service().saveMapping(PW_ImportSheetsTestData.mapping(shifts, null));
            Assert.areEqual(
                1,
                PW_ImportSheetsTestData.service().runTrial(shifts.batchId).created,
                'One shift is created'
            );
            PW_MappingInputDto noRole = PW_ImportSheetsTestData.mapping(shifts, null);
            noRole.columns[0].targetField = null;
            try {
                PW_ImportSheetsTestData.service().saveMapping(noRole);
                Assert.fail('A shift import needs a role column');
            } catch (PW_Exception error) {
                PW_ImportSheetsTestData.assertRefused('PW_Error_Validation', error);
            }
        }
    }
}
