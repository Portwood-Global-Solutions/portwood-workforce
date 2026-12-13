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

    @IsTest
    static void eachRuleKeepsItsOwnWindowAndCost() {
        System.runAs(runner()) {
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex('short'),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now().addMinutes(-20),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => 5
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex('long'),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now().addMinutes(-20),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => 5
                    }
                }
            );
            Map<String, Boolean> allowed = PW_RateLimiter.tryAcquire(
                new List<PW_RateLimiter.Rule>{
                    new PW_RateLimiter.Rule('short', 5, 900),
                    new PW_RateLimiter.Rule('long', 5, 86400),
                    new PW_RateLimiter.Rule('batch', 10, 86400).withCost(11)
                }
            );
            Assert.isTrue(allowed.get('short'), 'A 15-minute window that ended starts again');
            Assert.isFalse(allowed.get('long'), 'A day window 20 minutes old keeps its count');
            Assert.isFalse(allowed.get('batch'), 'A cost over the limit is refused');
        }
    }

    @IsTest
    static void aBucketAParallelRequestSavedFirstIsCountedNotFailed() {
        System.runAs(runner()) {
            String digest = PW_Digest.sha256Hex('raced');
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => digest,
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now(),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => 1
                    }
                }
            );
            PW_RateLimiter.Tally tally = new PW_RateLimiter.Tally(
                new List<PW_RateLimiter.Rule>{ new PW_RateLimiter.Rule('raced', 2, 60) }
            );
            // As if this request read before the other one saved: it sees no bucket and makes one.
            Set<String> failed = tally.countAndSave(tally.digests(), new List<PW_Rate_Limit_Bucket__c>());
            Assert.areEqual(new Set<String>{ digest }, failed, 'The duplicate is reported, not thrown');
            Assert.areEqual(1, [SELECT COUNT() FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE], 'No second bucket');
            Assert.isFalse(tally.allowedByKey(failed).get('raced'), 'A request that could not be counted is refused');
            failed = tally.countAndSave(failed, PW_RateLimitSystem.lockBuckets(failed));
            Assert.isTrue(failed.isEmpty(), 'Counting again on the saved bucket works');
            Assert.isTrue(tally.allowedByKey(failed).get('raced'), 'The second hit is within a limit of 2');
            Assert.isFalse(
                PW_RateLimiter.tryAcquire(new List<String>{ 'raced' }, 2, 60).get('raced'),
                'The third is not'
            );
        }
    }

    @IsTest
    static void aRequestThatRacedForItsOwnRowReachesNoSharedRowUnlessItsRecountAllows() {
        System.runAs(runner()) {
            // A parallel request made this row first and used up its limit of 1.
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex('raced own'),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now(),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => 1
                    }
                }
            );
            PW_RateLimiter.Rule shared = new PW_RateLimiter.Rule('shared', 5, 900).afterOthers();
            PW_RateLimiter.Tally tally = new PW_RateLimiter.Tally(
                new List<PW_RateLimiter.Rule>{ new PW_RateLimiter.Rule('raced own', 1, 900), shared }
            );
            // As if this request read before the other one saved: it sees no row, so its own rule
            // seems to allow it, but saving its row reports the duplicate.
            Set<String> failed = tally.countAndSave(tally.own(), new List<PW_Rate_Limit_Bucket__c>());
            Assert.areEqual(1, failed.size(), 'The race is found when the own rows are saved');
            failed = tally.lockCountAndSave(failed, failed);
            Map<String, Boolean> allowed = tally.allowedByKey(failed);
            Assert.isFalse(allowed.get('raced own'), 'Counted again on the saved row, the request is over');
            Assert.isFalse(allowed.get('shared'), 'So the shared rule is not reached');
            Assert.isNull(shared.count, 'And never counted');
            Assert.areEqual(0, bucketCount('shared'), 'Its row is never made or locked (red team RT-14)');
        }
    }

    @IsTest
    static void aSharedRuleCountsOnlyWhatEveryOtherRuleAllows() {
        System.runAs(runner()) {
            List<Boolean> sharedAllowed = new List<Boolean>();
            List<Decimal> sharedCounts = new List<Decimal>();
            for (Integer i = 0; i < 3; i++) {
                PW_RateLimiter.Rule shared = new PW_RateLimiter.Rule('everyone', 5, 900).afterOthers();
                Map<String, Boolean> allowed = PW_RateLimiter.tryAcquire(
                    new List<PW_RateLimiter.Rule>{ new PW_RateLimiter.Rule('one subject', 2, 900), shared }
                );
                sharedAllowed.add(allowed.get('everyone'));
                sharedCounts.add(shared.count);
            }
            Assert.areEqual(new List<Boolean>{ true, true, false }, sharedAllowed, 'Refused once the subject is over');
            Assert.areEqual(
                new List<Decimal>{ 1, 2, null },
                sharedCounts,
                'The shared rule does not count a request another rule refused'
            );
        }
        String digest = PW_Digest.sha256Hex('everyone');
        Assert.areEqual(
            2,
            [SELECT PW_Count__c FROM PW_Rate_Limit_Bucket__c WHERE PW_Bucket_Digest__c = :digest WITH SYSTEM_MODE]
            .PW_Count__c,
            'Only the two allowed requests are counted'
        );
    }

    @IsTest
    static void aSharedRowIsLockedOnlyOnceTheOtherRulesAllow() {
        System.runAs(runner()) {
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex('full'),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now(),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => 1
                    }
                }
            );
            List<Integer> queries = new List<Integer>();
            List<Decimal> sharedCounts = new List<Decimal>();
            for (String subject : new List<String>{ 'full', 'free', 'full' }) {
                Integer before = Limits.getQueries();
                PW_RateLimiter.tryAcquire(
                    new List<PW_RateLimiter.Rule>{
                        new PW_RateLimiter.Rule(subject, 1, 900),
                        new PW_RateLimiter.Rule('shared', 5, 900).afterOthers()
                    }
                );
                queries.add(Limits.getQueries() - before);
                sharedCounts.add(bucketCount('shared'));
            }
            Assert.areEqual(
                new List<Integer>{ 1, 2, 1 },
                queries,
                'A request its own rule refuses never reads or locks the shared row (red team RT-14); once this transaction holds the row, it is read with the others'
            );
            Assert.areEqual(
                new List<Decimal>{ 0, 1, 1 },
                sharedCounts,
                'Only the allowed request reached the shared row'
            );
        }
    }

    @IsTest
    static void aRuleThatCountsIfOthersAllowSkipsWhatTheyRefuse() {
        System.runAs(runner()) {
            List<Boolean> answers = new List<Boolean>();
            for (Integer i = 0; i < 3; i++) {
                answers.add(
                    PW_RateLimiter.tryAcquire(
                            new List<PW_RateLimiter.Rule>{
                                new PW_RateLimiter.Rule('window', 2, 900),
                                new PW_RateLimiter.Rule('day', 10, 86400).ifOthersAllow()
                            }
                        )
                        .get('day')
                );
            }
            Assert.areEqual(new List<Boolean>{ true, true, false }, answers, 'Not reached once the window is over');
            Assert.areEqual(2, bucketCount('day'), 'The day counts only what the window allowed');
            Assert.areEqual(3, bucketCount('window'), 'The window counts every request');
        }
    }

    @IsTest
    static void aRefundTakesBackOnlyThisWindowsCount() {
        System.runAs(runner()) {
            PW_RateLimiter.Rule counted = new PW_RateLimiter.Rule('refunded', 3, 900);
            PW_RateLimiter.tryAcquire(new List<PW_RateLimiter.Rule>{ new PW_RateLimiter.Rule('refunded', 3, 900) });
            PW_RateLimiter.tryAcquire(new List<PW_RateLimiter.Rule>{ counted });
            PW_RateLimiter.refund(counted);
            PW_RateLimiter.refund(counted);
            PW_RateLimiter.refund(new PW_RateLimiter.Rule('never counted', 3, 900));
            Assert.areEqual(1, bucketCount('refunded'), 'One refund takes back one request, once');

            PW_RateLimiter.Rule stale = new PW_RateLimiter.Rule('restarted', 3, 900);
            PW_RateLimiter.tryAcquire(new List<PW_RateLimiter.Rule>{ stale });
            String digest = PW_Digest.sha256Hex('restarted');
            PW_Rate_Limit_Bucket__c bucket = PW_RateLimitSystem.lockBuckets(new Set<String>{ digest })[0];
            bucket.PW_Window_Start__c = bucket.PW_Window_Start__c.addSeconds(5);
            PW_RateLimitSystem.saveBuckets(new List<PW_Rate_Limit_Bucket__c>{ bucket });
            PW_RateLimiter.refund(stale);
            Assert.areEqual(1, bucketCount('restarted'), 'A refund never reaches into a new window');
            Assert.areEqual(0, bucketCount('never counted'), 'A rule that counted nothing saves nothing');
        }
    }

    @IsTest
    static void aSharedCapCountsOnlyWhatItAllowsAndCanCountNothing() {
        System.runAs(runner()) {
            List<Boolean> answers = new List<Boolean>();
            for (Integer i = 0; i < 3; i++) {
                answers.add(
                    PW_RateLimiter.tryAcquire(
                            new List<PW_RateLimiter.Rule>{ new PW_RateLimiter.Rule('cap', 2, 900).onlyAllowed() }
                        )
                        .get('cap')
                );
            }
            PW_RateLimiter.Rule probe = new PW_RateLimiter.Rule('cap', 2, 900).countNothing();
            PW_RateLimiter.Rule fresh = new PW_RateLimiter.Rule('fresh', 2, 900).countNothing();
            Map<String, Boolean> probed = PW_RateLimiter.tryAcquire(new List<PW_RateLimiter.Rule>{ probe, fresh });
            Assert.areEqual(new List<Boolean>{ true, true, false }, answers, 'Refused past the cap');
            Assert.areEqual(2, bucketCount('cap'), 'A refused request is not counted');
            Assert.isFalse(probed.get('cap'), 'Counting nothing still answers as a count would');
            Assert.isTrue(probed.get('fresh'), 'And allows what a count would allow');
            Assert.isFalse(probe.counted, 'Nothing was added');
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Rate_Limit_Bucket__c WHERE PW_Count__c = 0 WITH SYSTEM_MODE],
                'The row is still saved, with a count of 0'
            );
        }
    }

    @IsTest
    static void aKeptShareIsOnlyForFirstRequests() {
        System.runAs(runner()) {
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex('org'),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now(),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => 2
                    }
                }
            );
            List<Boolean> answers = new List<Boolean>();
            for (String subject : new List<String>{ 'x', 'x', 'y', 'z' }) {
                PW_RateLimiter.Rule first = new PW_RateLimiter.Rule('subject:' + subject, 10, 86400);
                PW_RateLimiter.Rule org = new PW_RateLimiter.Rule('org', 4, 86400)
                    .afterOthers()
                    .onlyAllowed()
                    .keepForFirst(first, 1);
                answers.add(PW_RateLimiter.tryAcquire(new List<PW_RateLimiter.Rule>{ first, org }).get('org'));
            }
            Assert.areEqual(
                new List<Boolean>{ true, false, true, false },
                answers,
                'A repeat stops short of the kept share; a first request may use it; nothing passes the max'
            );
            Assert.areEqual(4, bucketCount('org'), 'Only allowed requests are counted');
        }
    }

    private static Decimal bucketCount(String key) {
        String digest = PW_Digest.sha256Hex(key);
        Decimal total = 0;
        for (PW_Rate_Limit_Bucket__c bucket : [
            SELECT PW_Count__c
            FROM PW_Rate_Limit_Bucket__c
            WHERE PW_Bucket_Digest__c = :digest
            WITH SYSTEM_MODE
        ]) {
            total += bucket.PW_Count__c;
        }
        return total;
    }

    @IsTest
    static void refusesBadRules() {
        System.runAs(runner()) {
            List<String> refused = new List<String>();
            try {
                PW_RateLimiter.tryAcquire((List<PW_RateLimiter.Rule>) null);
            } catch (PW_Exception error) {
                refused.add('no rules');
            }
            try {
                PW_RateLimiter.tryAcquire(new Map<String, Integer>(), 60);
            } catch (PW_Exception error) {
                refused.add('no keys');
            }
            try {
                PW_RateLimiter.tryAcquire(
                    new List<PW_RateLimiter.Rule>{
                        new PW_RateLimiter.Rule('k', 1, 60),
                        new PW_RateLimiter.Rule('k', 2, 60)
                    }
                );
            } catch (PW_Exception error) {
                refused.add('duplicate key');
            }
            try {
                new PW_RateLimiter.Rule('k', 1, 60).withCost(0);
            } catch (PW_Exception error) {
                refused.add('zero cost');
            }
            PW_RateLimiter.Rule first = new PW_RateLimiter.Rule('first', 1, 60);
            for (Integer kept : new List<Integer>{ null, -1, 2 }) {
                try {
                    new PW_RateLimiter.Rule('k', 2, 60).keepForFirst(first, kept);
                } catch (PW_Exception error) {
                    refused.add('kept ' + kept);
                }
            }
            try {
                new PW_RateLimiter.Rule('k', 2, 60).keepForFirst(null, 1);
            } catch (PW_Exception error) {
                refused.add('no first rule');
            }
            Assert.areEqual(8, refused.size(), 'Every bad rule is refused: ' + refused);
        }
    }
}
