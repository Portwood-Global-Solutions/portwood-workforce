/**
 * M0 red team findings against magic-link sign-in requests and codes (RT-01, RT-07, RT-08,
 * RT-10, and from the re-test RT-11 and RT-12 in docs/security/m0-red-team.md). Each method
 * asserts the secure behavior, so it FAILS until its finding is fixed; after that it stays as a
 * regression test (move it into the owning package with the fix).
 *
 * Needs the platform identity classes from m0/platform. Records come from PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_MagicLinkService, ApexClass:PW_LoginChallengeDomain, ApexClass:PW_RateLimiter')
private class PW_RedTeamSignInTest {
    private static final String SOURCE_IP = '203.0.113.5';
    private static final String LOCKED_CODE = '777777';

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Contact volunteer(String email) {
        return PW_TestDataFactory.createContacts(
            new List<Map<Schema.SObjectField, Object>>{ new Map<Schema.SObjectField, Object>{ Contact.Email => email } }
        )[0];
    }

    /**
     * Saves an open challenge whose code the test knows, stored the way requestLink stores one.
     * @param person the volunteer
     * @param code the 6-digit code
     */
    private static void openChallenge(Contact person, String code) {
        String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));
        PW_TestDataFactory.createLoginChallenges(
            new List<Map<Schema.SObjectField, Object>>{
                new Map<Schema.SObjectField, Object>{
                    PW_Login_Challenge__c.PW_Contact__c => person.Id,
                    PW_Login_Challenge__c.PW_Email_Digest__c => emailDigest,
                    PW_Login_Challenge__c.PW_Otp_Digest__c => PW_LoginChallengeDomain.codeDigest(emailDigest, code)
                }
            }
        );
    }

    /** Moves every rate-limit window into the past, as if 16 minutes had gone by. */
    private static void ageRateLimitWindows() {
        List<PW_Rate_Limit_Bucket__c> buckets = [SELECT Id FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE LIMIT 1000];
        for (PW_Rate_Limit_Bucket__c bucket : buckets) {
            bucket.PW_Window_Start__c = Datetime.now().addMinutes(-16);
        }
        update as system buckets;
    }

    private static Boolean signsIn(String email, String code) {
        try {
            return PW_MagicLinkService.exchangeCode(email, code, 'red team').success;
        } catch (PW_Exception.RateLimitedException e) {
            return false;
        }
    }

    private static Boolean requested(String email, String sourceIp) {
        try {
            PW_MagicLinkService.requestLink(email, sourceIp);
            return true;
        } catch (PW_Exception.RateLimitedException e) {
            return false;
        }
    }

    @IsTest
    static void rt01CodeChecksAreLimitedPerSourceNotOnlyPerAddress() {
        // The fix reads the source IP from RestContext.request.remoteAddress (not a parameter), so
        // every check below comes from SOURCE_IP the way the platform reports it.
        Integer evaluated = 0;
        System.runAs(admin()) {
            RestContext.request = new RestRequest();
            RestContext.request.remoteAddress = SOURCE_IP;
            Test.startTest();
            for (Integer address = 0; address < 4; address++) {
                for (Integer i = 0; i < PW_MagicLinkService.CODE_CHECKS_PER_WINDOW; i++) {
                    try {
                        PW_MagicLinkService.exchangeCode(
                            'nobody' + address + '@example.org',
                            String.valueOf(100000 + i),
                            null
                        );
                        evaluated++;
                    } catch (PW_Exception.RateLimitedException e) {
                        evaluated += 0;
                    }
                }
            }
            Test.stopTest();
        }
        Assert.isTrue(
            evaluated <= PW_MagicLinkService.IP_REQUESTS_PER_WINDOW,
            'One caller had ' + evaluated + ' codes checked in one window by spreading them over four addresses'
        );
    }

    @IsTest
    static void rt01ANewRequestRetiresOlderChallenges() {
        Contact person;
        System.runAs(admin()) {
            person = volunteer('retire@example.org');
        }
        System.runAs(admin()) {
            Test.startTest();
            PW_MagicLinkService.requestLink(person.Email, SOURCE_IP);
            PW_MagicLinkService.requestLink(person.Email, SOURCE_IP);
            Test.stopTest();
        }
        Datetime now = Datetime.now();
        Integer open = [
            SELECT COUNT()
            FROM PW_Login_Challenge__c
            WHERE PW_Contact__c = :person.Id AND PW_Consumed__c = FALSE AND PW_Expires_At__c > :now
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(1, open, 'Every live code multiplies each guess; only the newest may stay open');
    }

    @IsTest
    static void rt01WrongCodesAreCappedAcrossWindows() {
        Contact person;
        System.runAs(admin()) {
            person = volunteer('capped@example.org');
        }
        Boolean signedIn;
        System.runAs(admin()) {
            Test.startTest();
            for (Integer window = 0; window < 3; window++) {
                openChallenge(person, String.valueOf(900000 + window));
                for (Integer i = 0; i < PW_MagicLinkService.CODE_CHECKS_PER_WINDOW; i++) {
                    signsIn(person.Email, String.valueOf(100000 + window * 100 + i));
                }
                ageRateLimitWindows();
            }
            openChallenge(person, LOCKED_CODE);
            signedIn = signsIn(person.Email, LOCKED_CODE);
            Test.stopTest();
        }
        Assert.isFalse(signedIn, 'After 30 wrong codes the volunteer stays locked even when a new window opens');
    }

    @IsTest
    static void rt07AVolunteerGetsAtMostTenSignInEmailsADay() {
        Contact person;
        System.runAs(admin()) {
            person = volunteer('flooded@example.org');
        }
        // No Test.startTest/stopTest: the queued email jobs must not run, or a scratch org's small
        // daily email allowance (15) is used up before the assertion. That alone shows the risk.
        System.runAs(admin()) {
            for (Integer window = 0; window < 4; window++) {
                for (Integer i = 0; i < PW_MagicLinkService.EMAIL_REQUESTS_PER_WINDOW; i++) {
                    requested(person.Email, '203.0.113.' + (window * 10 + i));
                }
                ageRateLimitWindows();
            }
        }
        Integer emailed = [SELECT COUNT() FROM PW_Login_Challenge__c WHERE PW_Contact__c = :person.Id WITH SYSTEM_MODE];
        Assert.isTrue(emailed <= 10, emailed + ' sign-in emails went to one volunteer in about an hour');
    }

    @IsTest
    static void rt08TheSignInLinkOpensThePortal() {
        String link;
        System.runAs(admin()) {
            Test.startTest();
            link = PW_MagicLinkService.signInUrl(PW_Digest.randomUrlValue());
            Test.stopTest();
        }
        String page = link.substringBefore('#');
        Assert.isFalse(page.contains('.my.salesforce.com'), 'The link opens the internal org domain: ' + page);
        Assert.isFalse(page.contains('vforcesite'), 'The link opens the Visualforce site path: ' + page);
    }

    @IsTest
    static void rt10RequestsWithNoSourceIpAreStillLimited() {
        Integer accepted = 0;
        System.runAs(admin()) {
            Test.startTest();
            for (Integer i = 0; i <= PW_MagicLinkService.IP_REQUESTS_PER_WINDOW; i++) {
                accepted += requested('blank.ip' + i + '@example.org', null) ? 1 : 0;
            }
            Test.stopTest();
        }
        Assert.isTrue(
            accepted <= PW_MagicLinkService.IP_REQUESTS_PER_WINDOW,
            accepted + ' requests with no source IP were accepted; the per-IP limit never applied'
        );
    }

    @IsTest
    static void rt10OneIpv6NetworkSharesOneLimit() {
        Integer accepted = 0;
        System.runAs(admin()) {
            Test.startTest();
            for (Integer i = 0; i <= PW_MagicLinkService.IP_REQUESTS_PER_WINDOW; i++) {
                accepted += requested('v6.' + i + '@example.org', '2001:db8:0:1::' + (i + 1)) ? 1 : 0;
            }
            Test.stopTest();
        }
        Assert.isTrue(
            accepted <= PW_MagicLinkService.IP_REQUESTS_PER_WINDOW,
            accepted + ' requests from one IPv6 /64 were accepted; each address got its own limit'
        );
    }

    /**
     * Wrong codes from one network, each for a different address, so no per-address limit is used.
     * @param network the network number, used as the last part of an IPv4 address
     * @param guesses how many codes to check
     * @return how many were checked (not refused)
     */
    private static Integer guessFrom(Integer network, Integer guesses) {
        RestContext.request.remoteAddress = '198.51.100.' + network;
        Integer evaluated = 0;
        for (Integer i = 0; i < guesses; i++) {
            try {
                PW_MagicLinkService.exchangeCode('spread' + network + '.' + i + '@example.org', LOCKED_CODE, null);
                evaluated++;
            } catch (PW_Exception.RateLimitedException e) {
                evaluated += 0;
            }
        }
        return evaluated;
    }

    @IsTest
    static void rt11WrongCodesAreCappedAcrossTheWholeOrg() {
        // 80 wrong codes in one window from 8 networks, each for its own address: every
        // per-address and per-network limit stays unused, so only an org-wide ceiling stops them.
        Integer evaluated = 0;
        System.runAs(admin()) {
            RestContext.request = new RestRequest();
            for (Integer network = 1; network <= 4; network++) {
                evaluated += guessFrom(network, 10);
            }
            Test.startTest();
            for (Integer network = 5; network <= 8; network++) {
                evaluated += guessFrom(network, 10);
            }
            Test.stopTest();
        }
        Assert.isTrue(
            evaluated < 80,
            'All ' +
                evaluated +
                ' wrong codes from 8 networks were checked in one window; nothing caps guessing across the org'
        );
    }

    @IsTest
    static void rt12RequestsForUnknownAddressesDoNotEachQueueAJob() {
        Integer queued;
        System.runAs(admin()) {
            Test.startTest();
            for (Integer i = 0; i < 20; i++) {
                requested('nobody' + i + '@example.org', SOURCE_IP);
            }
            queued = Limits.getQueueableJobs();
            Test.stopTest();
        }
        Assert.isTrue(
            queued < 20,
            '20 sign-in requests for addresses that belong to no one queued ' +
                queued +
                ' jobs: every anonymous request uses one of the org\'s daily async Apex executions'
        );
    }
}
