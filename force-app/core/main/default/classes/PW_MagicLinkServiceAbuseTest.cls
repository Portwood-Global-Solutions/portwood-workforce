/**
 * Tests for the abuse limits in PW_MagicLinkService (red team RT-01, RT-02, RT-07, RT-10, RT-11,
 * RT-12, RT-13, RT-14, RT-16, RT-17, note R3): only the newest challenge is live, code checks are limited per
 * network, per day, and across the whole org, requests per day, the org's daily emails stop new
 * challenges but keep a share for first emails, known and unknown addresses do the same database
 * work, a request its network refuses never reaches the address's day or the org's row, and a
 * challenge for an address the Contact no longer has never signs in.
 */
@IsTest(
    testFor='ApexClass:PW_MagicLinkService, ApexClass:PW_SignInLimits, ApexClass:PW_LoginChallengeDomain, ApexClass:PW_SourceNetwork'
)
private class PW_MagicLinkServiceAbuseTest {
    private static final String CODE = '12345678';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static List<PW_Login_Challenge__c> challenges() {
        return [
            SELECT PW_Contact__c, PW_Attempts__c, PW_Consumed__c
            FROM PW_Login_Challenge__c
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Name
            LIMIT 1000
        ];
    }

    /**
     * Creates an open challenge for a Contact whose code is CODE unless extra says otherwise.
     * @param person the Contact
     * @param extra field values that override the defaults
     * @return the saved challenge
     */
    private static PW_Login_Challenge__c challengeFor(Contact person, Map<Schema.SObjectField, Object> extra) {
        String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));
        Map<Schema.SObjectField, Object> row = new Map<Schema.SObjectField, Object>{
            PW_Login_Challenge__c.PW_Contact__c => person.Id,
            PW_Login_Challenge__c.PW_Email_Digest__c => emailDigest,
            PW_Login_Challenge__c.PW_Otp_Digest__c => PW_LoginChallengeDomain.codeDigest(emailDigest, CODE),
            PW_Login_Challenge__c.PW_Link_Digest__c => PW_Digest.sha256Hex(PW_Digest.randomUrlValue())
        };
        row.putAll(extra);
        return PW_TestDataFactory.createLoginChallenges(new List<Map<Schema.SObjectField, Object>>{ row })[0];
    }

    @IsTest
    static void aNewRequestRetiresTheOlderChallenge() {
        Contact person;
        System.runAs(runner()) {
            person = PW_TestDataFactory.createContacts(1)[0];
        }
        System.runAs(guestLike()) {
            PW_MagicLinkService.requestLink(person.Email, null);
            PW_MagicLinkService.requestLink(person.Email, null);
        }
        List<PW_Login_Challenge__c> saved = challenges();
        Assert.areEqual(2, saved.size(), 'Both requests store a challenge');
        Assert.isTrue(saved[0].PW_Consumed__c, 'The older challenge is retired');
        Assert.isFalse(saved[1].PW_Consumed__c, 'Only the newest stays open');
    }

    @IsTest
    static void aCodeIsCheckedOnlyAgainstTheNewestChallenge() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));
            PW_Login_Challenge__c older = challengeFor(
                person,
                new Map<Schema.SObjectField, Object>{
                    PW_Login_Challenge__c.PW_Otp_Digest__c => PW_LoginChallengeDomain.codeDigest(
                        emailDigest,
                        '65432100'
                    )
                }
            );
            PW_Login_Challenge__c newer = challengeFor(person, new Map<Schema.SObjectField, Object>());
            Assert.isFalse(
                PW_MagicLinkService.exchangeCode(person.Email, '65432100', null).success,
                'An older challenge\'s code no longer works'
            );
            Map<Id, PW_Login_Challenge__c> after = new Map<Id, PW_Login_Challenge__c>(
                [SELECT PW_Attempts__c FROM PW_Login_Challenge__c WITH SYSTEM_MODE]
            );
            Assert.areEqual(1, after.get(newer.Id).PW_Attempts__c, 'The wrong code counts against the newest');
            Assert.areEqual(0, after.get(older.Id).PW_Attempts__c, 'And not against the older one');
            Assert.isTrue(
                PW_MagicLinkService.exchangeCode(person.Email, CODE, null).success,
                'The newest code signs in'
            );
        }
    }

    @IsTest
    static void limitsCodeChecksPerIpAcrossAddresses() {
        System.runAs(runner()) {
            RestContext.request = new RestRequest();
            RestContext.request.remoteAddress = '198.51.100.7';
            Integer checked = 0;
            Integer refused = 0;
            for (Integer i = 0; i <= PW_MagicLinkService.CODE_CHECKS_PER_IP_PER_WINDOW; i++) {
                try {
                    PW_MagicLinkService.exchangeCode('spread' + Math.mod(i, 4) + '@example.org', CODE, null);
                    checked++;
                } catch (PW_Exception.RateLimitedException error) {
                    refused++;
                }
            }
            Assert.areEqual(PW_MagicLinkService.CODE_CHECKS_PER_IP_PER_WINDOW, checked, 'Checks up to the IP limit');
            Assert.areEqual(1, refused, 'The next check from that IP is refused, whatever the address');
        }
    }

    @IsTest
    static void capsCodeChecksAndRequestsPerDay() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex(
                            'verify:email:day:' + emailDigest
                        ),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now().addHours(-20),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => PW_MagicLinkService.CODE_CHECKS_PER_DAY
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex(
                            'request:email:day:' + emailDigest
                        ),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now().addHours(-20),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => PW_MagicLinkService.EMAIL_REQUESTS_PER_DAY
                    }
                }
            );
            challengeFor(person, new Map<Schema.SObjectField, Object>());
            List<String> refused = new List<String>();
            try {
                PW_MagicLinkService.exchangeCode(person.Email, CODE, null);
            } catch (PW_Exception.RateLimitedException error) {
                refused.add('code');
            }
            try {
                PW_MagicLinkService.requestLink(person.Email, '198.51.100.8');
            } catch (PW_Exception.RateLimitedException error) {
                refused.add('request');
            }
            Assert.areEqual(new List<String>{ 'code', 'request' }, refused, 'Both day caps hold after 20 hours');
            Assert.areEqual(1, challenges().size(), 'No new challenge is stored');
        }
    }

    private static void fillBucket(String key, Integer count) {
        PW_TestDataFactory.createRateLimitBuckets(
            new List<Map<Schema.SObjectField, Object>>{
                new Map<Schema.SObjectField, Object>{
                    PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex(key),
                    PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now(),
                    PW_Rate_Limit_Bucket__c.PW_Count__c => count
                }
            }
        );
    }

    // A subject's count: its row, or for a limit the whole org shares, the sum of its rows
    // (PW_SharedLimit). Row 0 is the plain key's row, so this works for both.
    private static Decimal bucketCount(String key) {
        List<String> digests = PW_SharedLimit.digests(key);
        Decimal total = 0;
        for (PW_Rate_Limit_Bucket__c bucket : [
            SELECT PW_Count__c
            FROM PW_Rate_Limit_Bucket__c
            WHERE PW_Bucket_Digest__c IN :digests
            WITH SYSTEM_MODE
        ]) {
            total += bucket.PW_Count__c;
        }
        return total;
    }

    // Email jobs actually queued. A job queued and then undone by a refused request still counts in
    // Limits.getQueueableJobs, so count the jobs themselves.
    private static Integer emailJobs() {
        return [SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name = 'PW_MagicLinkEmailJob' WITH SYSTEM_MODE];
    }

    private static Integer warnings(String text) {
        Test.getEventBus().deliver();
        Integer found = 0;
        for (PW_Error_Log__c log : [
            SELECT PW_Message__c
            FROM PW_Error_Log__c
            WHERE PW_Severity__c = :PW_ErrorLog.SEVERITY_WARNING
            WITH SYSTEM_MODE
        ]) {
            found += log.PW_Message__c.contains(text) ? 1 : 0;
        }
        return found;
    }

    @IsTest
    static void tooManyWrongCodesAcrossTheOrgTurnCodesOffButNotLinks() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            String linkValue = PW_Digest.randomUrlValue();
            challengeFor(
                person,
                new Map<Schema.SObjectField, Object>{
                    PW_Login_Challenge__c.PW_Link_Digest__c => PW_Digest.sha256Hex(linkValue)
                }
            );
            fillBucket(PW_SignInLimits.ORG_WRONG_CODES_KEY, PW_SignInLimits.orgWrongCodeCap() - 1);
            Assert.isFalse(
                PW_MagicLinkService.exchangeCode(person.Email, '00000000', null).success,
                'The last wrong code'
            );
            List<String> refused = new List<String>();
            for (Integer i = 0; i < 2; i++) {
                try {
                    PW_MagicLinkService.exchangeCode(person.Email, CODE, null);
                } catch (PW_Exception.RateLimitedException error) {
                    refused.add('right code');
                }
            }
            Assert.areEqual(2, refused.size(), 'Past the org limit even a right code is refused, for everyone');
            Assert.isTrue(PW_MagicLinkService.exchangeLink(linkValue, null).success, 'The link still signs in');
            Assert.areEqual(1, warnings('Wrong Codes per 15 Minutes'), 'Reaching the limit is logged once');
        }
    }

    @IsTest
    static void aCodeCheckThatRacesPastTheOrgLimitIsRefusedBeforeItsCodeIsCompared() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            challengeFor(person, new Map<Schema.SObjectField, Object>());
            String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));
            List<String> refused = new List<String>();
            for (String code : new List<String>{ '00000000', CODE }) {
                PW_SharedLimit orgWrongCodes = PW_SignInLimits.countCodeCheck(emailDigest);
                // As if parallel checks used up the limit after this one found it open.
                fillBucket(PW_SignInLimits.ORG_WRONG_CODES_KEY, PW_SignInLimits.orgWrongCodeCap());
                try {
                    PW_MagicLinkService.checkCode(orgWrongCodes, emailDigest, code);
                } catch (PW_Exception.RateLimitedException error) {
                    refused.add(code);
                }
            }
            Assert.areEqual(
                new List<String>{ '00000000', CODE },
                refused,
                'Counted before its code is compared, a check the limit refuses is refused, right code or not (red team RT-17)'
            );
            PW_Login_Challenge__c challenge = challenges()[0];
            Assert.areEqual(
                '0 false',
                challenge.PW_Attempts__c + ' ' + challenge.PW_Consumed__c,
                'Its code was never compared'
            );
            Assert.areEqual(
                0,
                bucketCount(PW_SignInLimits.ORG_WRONG_CODES_KEY),
                'What the checks did since their own limits is undone'
            );
            Assert.areEqual(2, bucketCount('verify:email:' + emailDigest), 'Their own limits stay counted');
            Assert.isTrue(
                PW_MagicLinkService.exchangeCode(person.Email, CODE, null).success,
                'Once the limit has room, the code still signs in'
            );
        }
    }

    @IsTest
    static void aRightCodeAtTheEdgeOfTheOrgLimitTakesItsCountBackAndLogsNothing() {
        List<String> seen = new List<String>();
        Integer cap = PW_SignInLimits.orgWrongCodeCap();
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            challengeFor(person, new Map<Schema.SObjectField, Object>());
            fillBucket(PW_SignInLimits.ORG_WRONG_CODES_KEY, cap - 1);
            for (String code : new List<String>{ CODE, '00000000' }) {
                Boolean success = PW_MagicLinkService.exchangeCode(person.Email, code, null).success;
                seen.add(
                    success +
                        ' ' +
                        bucketCount(PW_SignInLimits.ORG_WRONG_CODES_KEY) +
                        ' ' +
                        warnings('Wrong Codes per 15 Minutes')
                );
            }
        }
        Assert.areEqual(
            new List<String>{ 'true ' + (cap - 1) + ' 0', 'false ' + cap + ' 1' },
            seen,
            'A right code takes its count back and logs nothing; the next wrong code counts, uses up the limit, and logs it'
        );
    }

    @IsTest
    static void aRightCodeDoesNotCountAgainstTheOrgLimit() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            challengeFor(person, new Map<Schema.SObjectField, Object>());
            RestContext.request = new RestRequest();
            RestContext.request.remoteAddress = '198.51.100.9';
            Assert.isFalse(PW_MagicLinkService.exchangeCode(person.Email, '00000000', null).success, 'Wrong code');
            Assert.isTrue(PW_MagicLinkService.exchangeCode(person.Email, CODE, null).success, 'Right code');
            Assert.areEqual(
                1,
                bucketCount(PW_SignInLimits.ORG_WRONG_CODES_KEY),
                'Only the wrong code counts across the org'
            );
            Assert.areEqual(0, warnings('Wrong Codes'), 'Nothing is logged under the limit');
        }
    }

    private static String dayKey(Contact person) {
        return 'request:email:day:' + PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));
    }

    @IsTest
    static void onceTheOrgsEmailsAreUsedUpNothingChangesAndSentCodesStayOpen() {
        List<Contact> people;
        Integer cap = PW_SignInLimits.dailyEmailCap();
        System.runAs(runner()) {
            people = PW_TestDataFactory.createContacts(2);
            challengeFor(people[1], new Map<Schema.SObjectField, Object>());
            fillBucket(PW_SignInLimits.ORG_EMAILS_KEY, cap - 1);
        }
        System.runAs(guestLike()) {
            Test.startTest();
            PW_MagicLinkService.requestLink(people[0].Email, null);
            PW_MagicLinkService.RequestResult known = PW_MagicLinkService.requestLink(people[1].Email, null);
            PW_MagicLinkService.RequestResult unknown = PW_MagicLinkService.requestLink('nobody@example.org', null);
            Test.stopTest();
            Assert.areEqual(JSON.serialize(known), JSON.serialize(unknown), 'The answer does not change');
        }
        Assert.areEqual(1, emailJobs(), 'Only the email that fits in the cap is queued');
        List<PW_Login_Challenge__c> saved = challenges();
        Assert.areEqual(2, saved.size(), 'Past the cap no challenge is made, for a known or an unknown address');
        Assert.isFalse(saved[0].PW_Consumed__c, 'The code already sent stays open (note R3)');
        Assert.areEqual(cap, bucketCount(PW_SignInLimits.ORG_EMAILS_KEY), 'A request past the cap is not counted');
        System.runAs(runner()) {
            Assert.areEqual(1, warnings('Sign-In Emails per Day used up'), 'Using up the cap is logged once');
        }
    }

    @IsTest
    static void theLastFifthOfTheDailyEmailsIsKeptForFirstEmails() {
        List<Contact> people;
        Integer cap = PW_SignInLimits.dailyEmailCap();
        Integer kept = cap * PW_SignInLimits.FIRST_EMAILS_PERCENT / 100;
        System.runAs(runner()) {
            people = PW_TestDataFactory.createContacts(2);
            fillBucket(PW_SignInLimits.ORG_EMAILS_KEY, cap - kept - 1);
            // The first person already asked once today.
            fillBucket(dayKey(people[0]), 1);
        }
        System.runAs(guestLike()) {
            Test.startTest();
            PW_MagicLinkService.requestLink(people[0].Email, null);
            PW_MagicLinkService.requestLink(people[0].Email, null);
            PW_MagicLinkService.requestLink(people[1].Email, null);
            Test.stopTest();
        }
        Assert.areEqual(2, emailJobs(), 'A repeat stops at the kept share; a first email of the day still goes');
        Assert.areEqual(cap - kept + 1, bucketCount(PW_SignInLimits.ORG_EMAILS_KEY), 'Two emails were counted');
        System.runAs(runner()) {
            Assert.areEqual(1, warnings('80% used'), 'Reaching the kept share is logged once');
        }
    }

    // The rows written, writes, and queries of one sign-in request for each address, from its network.
    private static List<String> workOf(Map<String, String> networkByEmail) {
        List<String> work = new List<String>();
        for (String email : networkByEmail.keySet()) {
            Integer rows = Limits.getDmlRows();
            Integer statements = Limits.getDmlStatements();
            Integer queries = Limits.getQueries();
            PW_MagicLinkService.requestLink(email, networkByEmail.get(email));
            work.add(
                (Limits.getDmlRows() - rows) +
                    ' rows, ' +
                    (Limits.getDmlStatements() - statements) +
                    ' writes, ' +
                    (Limits.getQueries() - queries) +
                    ' queries'
            );
        }
        return work;
    }

    @IsTest
    static void knownAndUnknownAddressesDoTheSameDatabaseWork() {
        List<Contact> people;
        System.runAs(runner()) {
            people = PW_TestDataFactory.createContacts(2);
        }
        List<String> work;
        System.runAs(guestLike()) {
            PW_MagicLinkService.requestLink(people[0].Email, '198.51.100.30');
            // Each from a network of its own, as the red team's rt13 does, so only the address differs.
            work = workOf(
                new Map<String, String>{
                    people[1].Email => '198.51.100.31',
                    'nobody.work@example.org' => '198.51.100.32'
                }
            );
        }
        Assert.areEqual(work[0], work[1], 'Known and unknown addresses lock and write the same rows (red team RT-13)');
    }

    @IsTest
    static void nearAWarningKnownAndUnknownAddressesStillDoTheSameDatabaseWork() {
        List<Contact> people;
        Integer cap = PW_SignInLimits.dailyEmailCap();
        Integer kept = cap * PW_SignInLimits.FIRST_EMAILS_PERCENT / 100;
        System.runAs(runner()) {
            people = PW_TestDataFactory.createContacts(2);
            // Just under the 80% mark, where each request looks at the warning marker.
            fillBucket(PW_SignInLimits.ORG_EMAILS_KEY, cap - kept - 10);
        }
        List<String> work;
        System.runAs(guestLike()) {
            // The first email in the band takes the marker and logs the warning.
            PW_MagicLinkService.requestLink(people[0].Email, '198.51.100.33');
            work = workOf(
                new Map<String, String>{
                    people[1].Email => '198.51.100.34',
                    'nobody.band@example.org' => '198.51.100.35'
                }
            );
        }
        Assert.areEqual(
            work[0],
            work[1],
            'Once the marker is taken, known and unknown addresses only read it (red team RT-13, RT-16)'
        );
        System.runAs(runner()) {
            Assert.areEqual(1, warnings('80% used'), 'Reaching 80% is logged once');
        }
    }

    @IsTest
    static void aRequestItsNetworkRefusesLeavesTheAddressDayAndTheOrgRowAlone() {
        Contact person;
        String flooded = '198.51.100.40';
        System.runAs(runner()) {
            person = PW_TestDataFactory.createContacts(1)[0];
            fillBucket('request:ip:' + PW_SourceNetwork.subject(flooded), PW_MagicLinkService.IP_REQUESTS_PER_WINDOW);
        }
        List<String> work = new List<String>();
        System.runAs(guestLike()) {
            Test.startTest();
            for (String email : new List<String>{ person.Email, 'nobody.flood@example.org' }) {
                Integer statements = Limits.getDmlStatements();
                Integer queries = Limits.getQueries();
                try {
                    PW_MagicLinkService.requestLink(email, flooded);
                    work.add('allowed');
                } catch (PW_Exception.RateLimitedException error) {
                    work.add(
                        'refused: ' +
                            (Limits.getDmlStatements() - statements) +
                            ' writes, ' +
                            (Limits.getQueries() - queries) +
                            ' queries'
                    );
                }
            }
            Assert.areEqual(work[0], work[1], 'Known and unknown are refused with the same work: ' + work);
            Assert.isTrue(work[0].startsWith('refused'), 'The network is over its limit');
            Assert.areEqual(0, bucketCount(dayKey(person)), 'The address keeps its first email of the day (note R3)');
            List<String> orgRows = PW_SharedLimit.digests(PW_SignInLimits.ORG_EMAILS_KEY);
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Rate_Limit_Bucket__c WHERE PW_Bucket_Digest__c IN :orgRows WITH SYSTEM_MODE],
                'A refused request never makes, locks, or saves the org\'s rows (red team RT-14)'
            );
            PW_MagicLinkService.requestLink(person.Email, '198.51.100.41');
            Test.stopTest();
        }
        Assert.areEqual(1, bucketCount(dayKey(person)), 'From another network, the first request of the day counts');
        Assert.areEqual(1, bucketCount(PW_SignInLimits.ORG_EMAILS_KEY), 'And its email counts for the org');
    }

    @IsTest
    static void aChallengeForAnOldAddressDoesNotSignIn() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            String linkValue = PW_Digest.randomUrlValue();
            challengeFor(
                person,
                new Map<Schema.SObjectField, Object>{
                    PW_Login_Challenge__c.PW_Link_Digest__c => PW_Digest.sha256Hex(linkValue)
                }
            );
            PW_TriggerHandler.bypass('Contact');
            update as system new Contact(Id = person.Id, Email = 'moved.' + person.Email);
            PW_TriggerHandler.clearBypass('Contact');
            Assert.isFalse(
                PW_MagicLinkService.exchangeLink(linkValue, null).success,
                'The link was sent to an address the volunteer no longer has'
            );
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Portal_Session__c WITH SYSTEM_MODE], 'No session is created');
            Assert.isTrue(challenges()[0].PW_Consumed__c, 'The challenge is used up');
        }
    }
}
