/**
 * Tests for PW_IdentityCleanupJob: each stage removes only what has aged out.
 */
@IsTest(testFor='ApexClass:PW_IdentityCleanupJob')
private class PW_IdentityCleanupJobTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static List<Map<Schema.SObjectField, Object>> rows(Schema.SObjectField field, Object value, Integer count) {
        List<Map<Schema.SObjectField, Object>> result = new List<Map<Schema.SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            result.add(new Map<Schema.SObjectField, Object>{ field => value });
        }
        return result;
    }

    @IsTest
    static void removesChallengesADayAfterExpiry() {
        System.runAs(runner()) {
            PW_TestDataFactory.createLoginChallenges(
                rows(PW_Login_Challenge__c.PW_Expires_At__c, Datetime.now().addDays(-2), 200)
            );
            PW_TestDataFactory.createLoginChallenges(
                rows(PW_Login_Challenge__c.PW_Expires_At__c, Datetime.now().addHours(-1), 3)
            );
            Test.startTest();
            Database.executeBatch(new PW_IdentityCleanupJob(), 2000);
            Test.stopTest();
            Assert.areEqual(
                3,
                [SELECT COUNT() FROM PW_Login_Challenge__c WITH SYSTEM_MODE],
                'Only challenges older than a day are removed'
            );
        }
    }

    @IsTest
    static void removesSessionsAfterRetention() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            List<Map<Schema.SObjectField, Object>> old = rows(
                PW_Portal_Session__c.PW_Expires_At__c,
                Datetime.now().addDays(-91),
                200
            );
            for (Map<Schema.SObjectField, Object> row : old) {
                row.put(PW_Portal_Session__c.PW_Contact__c, person.Id);
            }
            PW_TestDataFactory.createPortalSessions(old);
            PW_TestDataFactory.createPortalSessions(rows(PW_Portal_Session__c.PW_Contact__c, person.Id, 2));
            Test.startTest();
            Database.executeBatch(new PW_IdentityCleanupJob(1), 2000);
            Test.stopTest();
            Assert.areEqual(
                2,
                [SELECT COUNT() FROM PW_Portal_Session__c WITH SYSTEM_MODE],
                'Only sessions past retention are removed'
            );
        }
    }

    @IsTest
    static void removesIdleBuckets() {
        System.runAs(runner()) {
            PW_TestDataFactory.createRateLimitBuckets(
                rows(PW_Rate_Limit_Bucket__c.PW_Window_Start__c, Datetime.now().addDays(-2), 200)
            );
            PW_TestDataFactory.createRateLimitBuckets(
                rows(PW_Rate_Limit_Bucket__c.PW_Window_Start__c, Datetime.now(), 4)
            );
            Test.startTest();
            Database.executeBatch(new PW_IdentityCleanupJob(2), 2000);
            Test.stopTest();
            Assert.areEqual(
                4,
                [SELECT COUNT() FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE],
                'Only idle buckets are removed'
            );
        }
    }

    @IsTest
    static void scheduleStartsTheFirstBatch() {
        System.runAs(runner()) {
            Test.startTest();
            new PW_ScheduledWork('PW_IdentityCleanupJob').execute((SchedulableContext) null);
            Integer batches = [
                SELECT COUNT()
                FROM AsyncApexJob
                WHERE JobType = 'BatchApex' AND ApexClass.Name = 'PW_IdentityCleanupJob'
                WITH SYSTEM_MODE
            ];
            Test.stopTest();
            Assert.areEqual(1, batches, 'The schedule starts one batch');
            Assert.areEqual('0 15 3 * * ?', new PW_IdentityCleanupJob().cronExpression(), 'Runs nightly at 3:15');
        }
    }

    @IsTest
    static void isAScheduledJobNotASchedulable() {
        System.runAs(runner()) {
            Object job = new PW_IdentityCleanupJob();
            Assert.isTrue(job instanceof PW_ScheduledJob, 'The job implements PW_ScheduledJob');
            Assert.isTrue(job instanceof Database.Batchable<SObject>, 'The job is still a batch');
            Assert.isFalse(job instanceof Schedulable, 'Only PW_ScheduledWork is Schedulable');
        }
    }
}
