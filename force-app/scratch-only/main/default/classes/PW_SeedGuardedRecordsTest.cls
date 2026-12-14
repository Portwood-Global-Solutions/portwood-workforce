/**
 * Tests for the scratch-only seed endpoint PW_SeedGuardedRecords (SET-017). Records come from
 * PW_TestDataFactory; the guarded records are only built here and saved by the class under test.
 */
@IsTest(testFor='ApexClass:PW_SeedGuardedRecords')
private class PW_SeedGuardedRecordsTest {
    private static final String KEY_FIELD = 'PW_Seed_Ref__c';

    /**
     * The test's own user.
     * @return an admin with Modify All Data
     */
    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Integer post(List<SObject> records, String keyField, Boolean allOrNone) {
        Map<String, Object> body = new Map<String, Object>{ 'allOrNone' => allOrNone, 'records' => records };
        RestRequest request = new RestRequest();
        request.requestURI = '/services/apexrest/portwood/seed/guarded';
        request.httpMethod = 'POST';
        request.requestBody = Blob.valueOf(JSON.serialize(body));
        if (keyField != null) {
            request.params.put('keyField', keyField);
        }
        RestContext.request = request;
        RestContext.response = new RestResponse();
        PW_SeedGuardedRecords.save();
        return RestContext.response.statusCode;
    }

    private static List<Object> answer() {
        return (List<Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
    }

    private static List<PW_Background_Check__c> checks(Integer count, String status) {
        List<Contact> people = PW_TestDataFactory.contact().insertMany(count);
        List<PW_Background_Check__c> records = PW_TestDataFactoryProviderSlots.backgroundCheck().buildMany(count);
        for (Integer index = 0; index < count; index++) {
            records[index].PW_Contact__c = people[index].Id;
            records[index].PW_Status__c = status;
            records[index].PW_Seed_Ref__c = 'sd-test-check-' + index;
        }
        return records;
    }

    private static Integer countChecks(String status) {
        return [SELECT COUNT() FROM PW_Background_Check__c WHERE PW_Status__c = :status WITH SYSTEM_MODE];
    }

    @IsTest
    static void savesTwoHundredChecksWithTheirSampledStatusPastTheGuard() {
        System.runAs(admin()) {
            List<PW_Background_Check__c> records = checks(200, 'Clear');
            Test.startTest();
            Integer status = post(records, null, true);
            Test.stopTest();
            Assert.areEqual(200, status, RestContext.response.responseBody.toString());
            List<Object> results = answer();
            Assert.areEqual(200, results.size(), 'one result per record, in the sObject Collections shape');
            Map<String, Object> first = (Map<String, Object>) results[0];
            Assert.isTrue((Boolean) first.get('success'), 'the record saved');
            Assert.isTrue((Boolean) first.get('created'), 'an insert makes the record');
            Assert.isNotNull(first.get('id'), 'the answer carries the Id for the manifest');
            Assert.areEqual(200, countChecks('Clear'), 'every check keeps its sampled status');
            Assert.isFalse(PW_ProviderSlotsGuard.isOn(), 'the guard is off again after the save');
        }
    }

    @IsTest
    static void upsertOnTheSampleKeyMakesNoCopies() {
        System.runAs(admin()) {
            List<PW_Background_Check__c> records = checks(3, 'In Progress');
            Assert.areEqual(200, post(records, KEY_FIELD, true), 'the first seed saves');
            for (PW_Background_Check__c record : records) {
                record.PW_Status__c = 'Clear';
            }
            Test.startTest();
            Integer status = post(records, KEY_FIELD, true);
            Test.stopTest();
            Assert.areEqual(200, status, 'the second seed saves');
            Assert.isFalse((Boolean) ((Map<String, Object>) answer()[0]).get('created'), 'the second seed updates');
            Assert.areEqual(3, [SELECT COUNT() FROM PW_Background_Check__c WITH SYSTEM_MODE], 'no copies');
            Assert.areEqual(3, countChecks('Clear'), 'the second seed sets the statuses');
        }
    }

    @IsTest
    static void savesExpenseClaimsWithTheirSampledStatus() {
        System.runAs(admin()) {
            List<Contact> people = PW_TestDataFactory.contact().insertMany(2);
            List<PW_Expense_Claim__c> claims = PW_TestDataFactoryProviderSlots.expenseClaim().buildMany(2);
            for (Integer index = 0; index < 2; index++) {
                claims[index].PW_Contact__c = people[index].Id;
                claims[index].PW_Status__c = 'Approved';
            }
            Test.startTest();
            Integer status = post(claims, null, true);
            Test.stopTest();
            Assert.areEqual(200, status, RestContext.response.responseBody.toString());
            Assert.areEqual(
                2,
                [SELECT COUNT() FROM PW_Expense_Claim__c WHERE PW_Status__c = 'Approved' WITH SYSTEM_MODE],
                'claims keep their sampled status'
            );
        }
    }

    @IsTest
    static void allOrNoneRollsBackEveryRecordWhenOneFails() {
        System.runAs(admin()) {
            List<PW_Background_Check__c> records = checks(2, 'Clear');
            records[1].PW_Contact__c = null;
            Test.startTest();
            Integer status = post(records, KEY_FIELD, true);
            Test.stopTest();
            Assert.areEqual(200, status, 'per-record failures still answer 200');
            List<Object> results = answer();
            Map<String, Object> rolledBack = (Map<String, Object>) results[0];
            Map<String, Object> failed = (Map<String, Object>) results[1];
            Assert.isFalse((Boolean) rolledBack.get('success'), 'the good record is rolled back');
            Assert.isNull(rolledBack.get('id'), 'and has no Id');
            Assert.areEqual(
                'ALL_OR_NONE_OPERATION_ROLLED_BACK',
                ((Map<String, Object>) ((List<Object>) rolledBack.get('errors'))[0]).get('statusCode'),
                'it says why'
            );
            Assert.isFalse((Boolean) failed.get('success'), 'the bad record fails');
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Background_Check__c WITH SYSTEM_MODE], 'nothing is saved');
        }
    }

    @IsTest
    static void someMayFailWhenAllOrNoneIsOff() {
        System.runAs(admin()) {
            List<PW_Background_Check__c> records = checks(2, 'Clear');
            records[1].PW_Contact__c = null;
            Assert.areEqual(200, post(records, null, false), 'the request answers');
            Assert.areEqual(1, countChecks('Clear'), 'the good record stays');
        }
    }

    @IsTest
    static void aUserWithoutModifyAllDataGets403AndNothingIsSaved() {
        List<PW_Background_Check__c> records = checks(2, 'Clear');
        User staff = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Integer status;
        Test.startTest();
        System.runAs(staff) {
            status = post(records, null, true);
        }
        Test.stopTest();
        Assert.areEqual(403, status, 'no Modify All Data, no seed');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Background_Check__c WITH SYSTEM_MODE], 'nothing is saved');
    }

    @IsTest
    static void anObjectWithNoGuardGets400AndNothingIsSaved() {
        System.runAs(admin()) {
            List<Contact> people = PW_TestDataFactory.contact().buildMany(2);
            Integer before = [SELECT COUNT() FROM Contact WITH SYSTEM_MODE];
            Test.startTest();
            Integer status = post(people, null, true);
            Test.stopTest();
            Assert.areEqual(400, status, 'Contacts have no guard');
            Assert.areEqual(before, [SELECT COUNT() FROM Contact WITH SYSTEM_MODE], 'nothing is saved');
        }
    }

    @IsTest
    static void badRequestsGet400() {
        System.runAs(admin()) {
            List<PW_Background_Check__c> records = checks(1, 'Clear');
            Assert.areEqual(400, post(new List<SObject>(), null, true), 'no records');
            Assert.areEqual(400, post(records, 'Name', true), 'a key field that is not an external Id');
            List<SObject> mixed = new List<SObject>{ records[0], PW_TestDataFactory.contact().buildOne() };
            Assert.areEqual(400, post(mixed, null, true), 'two objects in one request');
            List<SObject> tooMany = new List<SObject>();
            for (Integer index = 0; index <= PW_SeedGuardedRecords.MAX_RECORDS; index++) {
                tooMany.add(records[0]);
            }
            Assert.areEqual(400, post(tooMany, null, true), 'more than 200');
            RestContext.request.requestBody = Blob.valueOf('not json');
            PW_SeedGuardedRecords.save();
            Assert.areEqual(400, RestContext.response.statusCode, 'not JSON');
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Background_Check__c WITH SYSTEM_MODE], 'nothing is saved');
        }
    }
}
