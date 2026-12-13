/**
 * Tests for PW_RateLimiter and PW_RateLimitSystem.
 */
@IsTest(testFor='ApexClass:PW_RateLimiter, ApexClass:PW_RateLimitSystem')
private class PW_RateLimiterTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void allowsUpToTheLimitThenRefuses() {
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            for (Integer i = 0; i < 3; i++) {
                PW_RateLimiter.check('email:a@example.org', 3, 60);
            }
            try {
                PW_RateLimiter.check('email:a@example.org', 3, 60);
                Assert.fail('The fourth request must be refused');
            } catch (PW_Exception.RateLimitedException error) {
                Assert.areEqual(PW_Exception.LABEL_RATE_LIMITED, error.getLabelKey(), 'Refused as rate limited');
            }
            Assert.isTrue(
                PW_RateLimiter.tryAcquire(new List<String>{ 'email:b@example.org' }, 3, 60).get('email:b@example.org'),
                'Another subject has its own count'
            );
        }
        String digest = PW_Digest.sha256Hex('email:a@example.org');
        PW_Rate_Limit_Bucket__c bucket = [
            SELECT PW_Bucket_Digest__c, PW_Count__c
            FROM PW_Rate_Limit_Bucket__c
            WHERE PW_Bucket_Digest__c = :digest
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(4, bucket.PW_Count__c, 'The refused request is counted too, and only the digest is stored');
    }

    @IsTest
    static void refusedRequestsStillCountWhenNotThrown() {
        System.runAs(runner()) {
            for (Integer i = 0; i < 5; i++) {
                PW_RateLimiter.tryAcquire(new List<String>{ 'ip:198.51.100.1' }, 2, 60);
            }
            PW_Rate_Limit_Bucket__c bucket = [SELECT PW_Count__c FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE LIMIT 1];
            Assert.areEqual(5, bucket.PW_Count__c, 'A caller that keeps trying keeps counting');
        }
    }

    @IsTest
    static void startsANewWindowWhenTheOldOneEnds() {
        System.runAs(runner()) {
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex('old'),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now().addMinutes(-20),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => 99
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex('blank'),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => null,
                        PW_Rate_Limit_Bucket__c.PW_Count__c => null
                    }
                }
            );
            Map<String, Boolean> allowed = PW_RateLimiter.tryAcquire(new List<String>{ 'old', 'blank' }, 1, 600);
            Assert.isTrue(allowed.get('old'), 'An ended window starts again');
            Assert.isTrue(allowed.get('blank'), 'A bucket with no window starts one');
        }
    }

    @IsTest
    static void countsTwoHundredSubjectsInOneQueryAndOneSave() {
        System.runAs(runner()) {
            Map<String, Integer> limitByKey = new Map<String, Integer>();
            for (Integer i = 0; i < 200; i++) {
                limitByKey.put('subject:' + i, Math.mod(i, 2) == 0 ? 1 : 5);
            }
            Test.startTest();
            PW_RateLimiter.tryAcquire(limitByKey, 60);
            Map<String, Boolean> second = PW_RateLimiter.tryAcquire(limitByKey, 60);
            Assert.areEqual(2, Limits.getQueries(), 'One query per call');
            Assert.areEqual(2, Limits.getDmlStatements(), 'One save per call');
            Test.stopTest();
            Assert.isFalse(second.get('subject:0'), 'A limit of 1 refuses the second request');
            Assert.isTrue(second.get('subject:1'), 'A limit of 5 allows the second request');
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE],
                'One bucket per subject'
            );
        }
    }

    @IsTest
    static void refusesBadArguments() {
        System.runAs(runner()) {
            List<String> refused = new List<String>();
            try {
                PW_RateLimiter.tryAcquire(new List<String>(), 1, 60);
            } catch (PW_Exception error) {
                refused.add('no keys');
            }
            try {
                PW_RateLimiter.tryAcquire(new List<String>{ 'k' }, 0, 60);
            } catch (PW_Exception error) {
                refused.add('zero max');
            }
            try {
                PW_RateLimiter.tryAcquire(new List<String>{ 'k' }, 1, 0);
            } catch (PW_Exception error) {
                refused.add('zero window');
            }
            try {
                PW_RateLimiter.tryAcquire(new List<String>{ ' ' }, 1, 60);
            } catch (PW_Exception error) {
                refused.add('blank key');
            }
            Assert.areEqual(4, refused.size(), 'Every bad argument is refused: ' + refused);
        }
    }
}
