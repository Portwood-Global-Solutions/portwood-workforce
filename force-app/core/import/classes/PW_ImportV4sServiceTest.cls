/**
 * Tests for PW_ImportV4sService. Volunteers for Salesforce is not installed in test orgs, so the
 * installed path points the service at Portwood objects that stand in for the V4S job, shift, and
 * hours objects (Program, Role, Contact) and at Email for the Volunteer Status field.
 */
@IsTest(testFor='ApexClass:PW_ImportV4sService')
private class PW_ImportV4sServiceTest {
    private static User admin() {
        return PW_TestDataFactory.createUser('Standard User', new List<String>{ 'PW_Admin' });
    }

    private static PW_ImportV4sService standIn() {
        PW_ImportV4sService service = new PW_ImportV4sService();
        service.objectNames = new List<String>{ 'PW_Program__c', 'PW_Role__c', 'Contact' };
        service.statusField = 'Email';
        PW_ImportV4sService.FIELDS_OF.put('PW_Program__c', new List<String>{ 'Name', 'PW_Not_A_Field__c' });
        PW_ImportV4sService.FIELDS_OF.put('Contact', new List<String>{ 'LastName', 'Email' });
        return service;
    }

    private static PW_ImportV4sService missing() {
        PW_ImportV4sService service = new PW_ImportV4sService();
        service.objectNames = new List<String>{ 'PW_Program__c', 'PW_No_Such_Object__c', 'Contact' };
        return service;
    }

    private static Integer batches() {
        return [SELECT COUNT() FROM PW_Import_Batch__c WHERE PW_Kind__c = 'Volunteers for Salesforce' WITH SYSTEM_MODE];
    }

    @IsTest
    static void detectFindsNothingWithoutV4s() {
        User staff = admin();
        System.runAs(staff) {
            PW_TestDataFactory.contact().insertMany(3);
            PW_V4sDetectionDto detection = missing().detectV4s();
            Assert.isFalse(detection.installed, 'V4S is not installed');
            Assert.areEqual(
                0,
                detection.jobs + detection.shifts + detection.hours + detection.volunteers,
                'Every count is 0'
            );

            PW_V4sDetectionDto real = PW_ImportServices.v4s().detectV4s();
            if (!real.installed) {
                Assert.areEqual(
                    0,
                    real.jobs + real.shifts + real.hours + real.volunteers,
                    'Without V4S every count is 0'
                );
            }
        }
    }

    @IsTest
    static void stageIsRefusedWithoutV4s() {
        User staff = admin();
        System.runAs(staff) {
            try {
                missing().stageV4sMigration();
                Assert.fail('Staging should be refused without V4S');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_ImportV4sService.LABEL_NO_V4S, error.getLabelKey(), 'The refusal names V4S');
            }
            Assert.areEqual(0, batches(), 'No Import Batch is saved');
        }
    }

    @IsTest
    static void detectCountsRecordsWithinBudget() {
        User staff = admin();
        System.runAs(staff) {
            PW_TestDataFactory.contact().insertMany(200);
            PW_TestDataFactoryPrograms.program().insertMany(4);
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            PW_V4sDetectionDto detection = standIn().detectV4s();
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.isTrue(detection.installed, 'The stand-in objects exist');
            Assert.areEqual([SELECT COUNT() FROM PW_Program__c WITH SYSTEM_MODE], detection.jobs, 'Jobs are counted');
            Assert.areEqual(0, detection.shifts, 'There are no shifts');
            Assert.areEqual(200, detection.hours, 'Hours are counted');
            Assert.areEqual(200, detection.volunteers, 'Volunteers with a status are counted');
            Assert.isTrue(queries <= 4, 'detectV4s should stay within 4 SOQL queries, used ' + queries);
            Assert.areEqual(0, dml, 'detectV4s changes nothing');
        }
    }

    @IsTest
    static void stageMakesOnePendingRowPerRecordWithinBudget() {
        User staff = admin();
        System.runAs(staff) {
            PW_TestDataFactory.contact().insertMany(200);
            PW_TestDataFactoryPrograms.program().insertMany(4);
            Integer programs = [SELECT COUNT() FROM PW_Program__c WITH SYSTEM_MODE];
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            PW_ImportPreviewDto preview = standIn().stageV4sMigration();
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Test.stopTest();

            Assert.areEqual('Volunteers for Salesforce', preview.kind, 'The batch is a V4S move');
            Assert.areEqual(programs + 200, preview.rowCount, 'One row per record');
            Assert.areEqual('Draft', preview.status, 'The batch is a draft');
            PW_Import_Batch__c batch = [SELECT PW_Source__c, PW_Kind__c FROM PW_Import_Batch__c WITH SYSTEM_MODE];
            Assert.areEqual('Volunteers for Salesforce', batch.PW_Source__c, 'The source is V4S');
            List<PW_Import_Row__c> rows = [
                SELECT PW_Row_Index__c, PW_Status__c, PW_Raw_Json__c
                FROM PW_Import_Row__c
                WHERE PW_Import_Batch__c = :batch.Id
                WITH SYSTEM_MODE
                ORDER BY PW_Row_Index__c
                LIMIT 1000
            ];
            Assert.areEqual(programs + 200, rows.size(), 'Every row is saved');
            Assert.areEqual(1, rows[0].PW_Row_Index__c, 'Rows are numbered from 1');
            Assert.areEqual('Pending', rows[rows.size() - 1].PW_Status__c, 'Rows are pending');
            Map<String, Object> first = (Map<String, Object>) JSON.deserializeUntyped(rows[0].PW_Raw_Json__c);
            Assert.areEqual('PW_Program__c', first.get('sourceObject'), 'The row names its V4S object');
            Assert.isTrue(first.containsKey('Name'), 'The row keeps the copied fields');
            Assert.isFalse(first.containsKey('PW_Not_A_Field__c'), 'A field missing from the org is left out');
            Assert.isTrue(queries <= 6, 'stageV4sMigration should stay within 6 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 2, 'stageV4sMigration should stay within 2 DML statements, used ' + dml);
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift__c WITH SYSTEM_MODE], 'No Shift is created yet');
        }
    }

    @IsTest
    static void runsInUserMode() {
        User staff = admin();
        System.runAs(staff) {
            PW_TestDataFactoryPrograms.program().insertMany(3);
        }
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            PW_V4sDetectionDto detection = standIn().detectV4s();
            Assert.areEqual(
                0,
                detection.jobs + detection.shifts + detection.hours + detection.volunteers,
                'A user with no access sees no records'
            );
            try {
                standIn().stageV4sMigration();
                Assert.fail('A user with no access cannot stage a batch');
            } catch (Exception error) {
                Assert.isNotNull(error.getMessage(), 'The call is refused');
            }
        }
        Assert.areEqual(0, batches(), 'Nothing is changed');
    }

    @IsTest
    static void namesOnlyV4sTypesAsStrings() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_ImportV4sService service = new PW_ImportV4sService();
            Assert.areEqual(3, service.objectNames.size(), 'Three V4S objects are looked for');
            for (String objectName : service.objectNames) {
                Assert.isTrue(objectName.startsWith('GW_Volunteers__'), 'Each is a V4S object named as text');
                Assert.isTrue(PW_ImportV4sService.FIELDS_OF.containsKey(objectName), 'Each has its copied fields');
            }
        }
    }
}
