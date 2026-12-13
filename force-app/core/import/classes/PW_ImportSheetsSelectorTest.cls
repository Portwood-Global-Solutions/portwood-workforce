/**
 * Tests for PW_ImportSheetsSelector: batch, row, Contact, Program, and Role reads in user mode.
 */
@IsTest(testFor='ApexClass:PW_ImportSheetsSelector')
private class PW_ImportSheetsSelectorTest {
    private static User admin() {
        return PW_TestDataFactory.createUser('Standard User', new List<String>{ 'PW_Admin' });
    }

    @IsTest
    static void readsRowsInFileOrder() {
        User staff = admin();
        System.runAs(staff) {
            PW_Import_Batch__c batch = PW_TestDataFactoryOperations.importBatch().insertOne();
            List<PW_Import_Row__c> made = PW_TestDataFactoryOperations.importRow()
                .withImportBatch(batch.Id)
                .insertMany(200);
            PW_ImportSheetsSelector selector = new PW_ImportSheetsSelector();
            Set<String> pending = new Set<String>{ 'Pending' };

            Assert.areEqual(200, selector.selectRows(batch.Id, pending, 1000).size(), 'Every pending row is read');
            Assert.areEqual(10, selector.selectRows(batch.Id, pending, 10).size(), 'The row limit is kept');
            Assert.areEqual(
                1,
                selector.selectRowsById(batch.Id, new Set<Id>{ made[0].Id }, pending).size(),
                'A row is read by Id'
            );
            Assert.areEqual(
                200,
                (Integer) selector.countRowsByStatus(batch.Id)[0].get('total'),
                'Rows are counted by status'
            );
            Assert.areEqual(1, selector.selectById(new Set<Id>{ batch.Id }).size(), 'The batch is read');
            Assert.isNotNull(selector.pendingRowsLocator(batch.Id), 'The job gets a locator');
        }
    }

    @IsTest
    static void readsMatchesByEmailAndName() {
        User staff = admin();
        System.runAs(staff) {
            PW_TestDataFactory.contact().withEmail('ann@example.org').insertOne();
            PW_Program__c program = PW_TestDataFactoryPrograms.program().put('Name', 'Food Bank').insertOne();
            PW_TestDataFactoryPrograms.role().withProgram(program.Id).put('Name', 'Sorter').insertOne();
            PW_ImportSheetsSelector selector = new PW_ImportSheetsSelector();

            Map<String, Contact> people = selector.contactsByEmail(
                new Set<String>{ 'ann@example.org' },
                new Set<String>{ 'MobilePhone' }
            );
            Assert.isTrue(people.containsKey('ann@example.org'), 'The person is found by email');
            Assert.isTrue(
                selector.contactsByEmail(new Set<String>(), new Set<String>()).isEmpty(),
                'No emails, no query'
            );
            Map<String, Id> ids = selector.idsByName(new Set<String>{ 'Food Bank' }, new Set<String>{ 'Sorter' });
            Assert.areEqual(program.Id, ids.get('PW_Program__cfood bank'), 'The program is found by name');
            Assert.isTrue(ids.containsKey('PW_Role__csorter'), 'The role is found by name');
        }
    }
}
