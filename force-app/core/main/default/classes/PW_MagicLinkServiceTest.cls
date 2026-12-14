/**
 * Tests for PW_MagicLinkService: identical requests for known and unknown addresses, link and code
 * exchange, the attempt cap, rate limits, and revocation by the volunteer and by staff. Abuse
 * limits are tested in PW_MagicLinkServiceAbuseTest, and the red team's regression tests are in
 * tests/security/apex.
 */
@IsTest(
    testFor='ApexClass:PW_MagicLinkService, ApexClass:PW_IdentitySystem, ApexClass:PW_LoginChallengeDomain, ApexClass:PW_PortalSessionSelector'
)
private class PW_MagicLinkServiceTest {
    private static final String CODE = '12345678';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static List<PW_Login_Challenge__c> challenges() {
        return [
            SELECT
                PW_Contact__c,
                PW_Email_Digest__c,
                PW_Otp_Digest__c,
                PW_Link_Digest__c,
                PW_Expires_At__c,
                PW_Attempts__c,
                PW_Consumed__c
            FROM PW_Login_Challenge__c
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Id
            LIMIT 1000
        ];
    }

    /**
     * Creates an open challenge for a Contact whose raw link value and code the test knows.
     * @param person the Contact
     * @param linkValue the raw link value
     * @param extra field values that override the defaults
     * @return the saved challenge
     */
    private static PW_Login_Challenge__c challengeFor(
        Contact person,
        String linkValue,
        Map<Schema.SObjectField, Object> extra
    ) {
        String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));
        Map<Schema.SObjectField, Object> row = new Map<Schema.SObjectField, Object>{
            PW_Login_Challenge__c.PW_Contact__c => person.Id,
            PW_Login_Challenge__c.PW_Email_Digest__c => emailDigest,
            PW_Login_Challenge__c.PW_Otp_Digest__c => PW_LoginChallengeDomain.codeDigest(emailDigest, CODE),
            PW_Login_Challenge__c.PW_Link_Digest__c => PW_Digest.sha256Hex(linkValue)
        };
        row.putAll(extra);
        return PW_TestDataFactory.createLoginChallenges(new List<Map<Schema.SObjectField, Object>>{ row })[0];
    }

    @IsTest
    static void knownAndUnknownAddressesGetTheSameResult() {
        Contact person;
        System.runAs(runner()) {
            person = PW_TestDataFactory.createContacts(1)[0];
        }
        System.runAs(guestLike()) {
            Test.startTest();
            PW_MagicLinkService.RequestResult known = PW_MagicLinkService.requestLink(
                '  ' + person.Email.toUpperCase() + ' ',
                null
            );
            PW_MagicLinkService.RequestResult unknown = PW_MagicLinkService.requestLink('nobody@example.org', null);
            Integer queued = Limits.getQueueableJobs();
            Test.stopTest();
            Assert.areEqual(
                JSON.serialize(known),
                JSON.serialize(unknown),
                'Known and unknown addresses get the same result'
            );
            Assert.areEqual(
                PW_MagicLinkService.CHALLENGE_MINUTES,
                known.expiresInMinutes,
                'The result says how long the code lasts'
            );
            Assert.areEqual(8, known.codeDigits, 'The result says the code is 8 digits');
            Assert.areEqual(1, queued, 'Only the known address queues the email job (red team RT-12)');
        }
        List<PW_Login_Challenge__c> saved = challenges();
        Assert.areEqual(2, saved.size(), 'Both requests store a challenge');
        Assert.areEqual(person.Id, saved[0].PW_Contact__c, 'The known address is tied to its Contact');
        Assert.isNull(saved[1].PW_Contact__c, 'The unknown address has no Contact');
        Assert.areEqual(
            PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email)),
            saved[0].PW_Email_Digest__c,
            'Only the email digest is stored'
        );
        for (PW_Login_Challenge__c challenge : saved) {
            Assert.areEqual(64, challenge.PW_Otp_Digest__c.length(), 'The code is stored as a digest');
            Assert.areEqual(64, challenge.PW_Link_Digest__c.length(), 'The link is stored as a digest');
            Assert.isTrue(
                challenge.PW_Expires_At__c <= Datetime.now().addMinutes(15),
                'The challenge expires within 15 minutes'
            );
        }
    }

    @IsTest
    static void refusesAddressesThatAreNotEmail() {
        System.runAs(runner()) {
            for (String email : new List<String>{ null, '', 'no-at-sign', 'a@b', 'x'.repeat(250) + '@example.org' }) {
                try {
                    PW_MagicLinkService.requestLink(email, null);
                    Assert.fail('Must refuse ' + email);
                } catch (PW_Exception.ValidationException error) {
                    Assert.areEqual('PW_Error_Email_Format', error.getLabelKey(), 'The email label key is set');
                }
            }
            Assert.areEqual(0, challenges().size(), 'No challenge is stored');
        }
    }

    @IsTest
    static void limitsRequestsPerAddress() {
        System.runAs(runner()) {
            for (Integer i = 0; i < PW_MagicLinkService.EMAIL_REQUESTS_PER_WINDOW; i++) {
                PW_MagicLinkService.requestLink('limited@example.org', null);
            }
            try {
                PW_MagicLinkService.requestLink('LIMITED@example.org', null);
                Assert.fail('The sixth request in the window must be refused');
            } catch (PW_Exception.RateLimitedException error) {
                Assert.areEqual(PW_Exception.LABEL_RATE_LIMITED, error.getLabelKey(), 'Refused as rate limited');
            }
            Assert.areEqual(
                PW_MagicLinkService.EMAIL_REQUESTS_PER_WINDOW,
                challenges().size(),
                'Only allowed requests store challenges'
            );
        }
    }

    @IsTest
    static void limitsRequestsPerIpAddress() {
        System.runAs(runner()) {
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex('request:ip:203.0.113.9'),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => PW_MagicLinkService.IP_REQUESTS_PER_WINDOW
                    }
                }
            );
            try {
                PW_MagicLinkService.requestLink('fresh@example.org', '203.0.113.9');
                Assert.fail('A busy IP address must be refused');
            } catch (PW_Exception.RateLimitedException error) {
                Assert.areEqual(0, challenges().size(), 'No challenge is stored');
            }
        }
    }

    @IsTest
    static void linkSignsInOnceForAUserWithNoObjectAccess() {
        Contact person;
        String linkValue = PW_Digest.randomUrlValue();
        System.runAs(runner()) {
            person = PW_TestDataFactory.createContacts(1)[0];
            challengeFor(person, linkValue, new Map<Schema.SObjectField, Object>());
        }
        System.runAs(guestLike()) {
            PW_MagicLinkService.SessionResult result = PW_MagicLinkService.exchangeLink(
                linkValue,
                'Phone\n<b>Safari</b>'
            );
            Assert.isTrue(result.success, 'The link signs in');
            Assert.isTrue(PW_Digest.isUrlValue(result.sessionValue), 'A session value is returned');
            Assert.isTrue(result.expiresAt > Datetime.now().addDays(29), 'The session lasts 30 days');
            Assert.areEqual(
                person.Id,
                PW_IdentityResolver.resolve(result.sessionValue).contactId,
                'The session resolves to the Contact'
            );
            Assert.isFalse(PW_MagicLinkService.exchangeLink(linkValue, null).success, 'A used link never works again');
        }
        PW_Portal_Session__c session = [
            SELECT PW_Session_Digest__c, PW_Device_Label__c, PW_Mode__c
            FROM PW_Portal_Session__c
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        Assert.areEqual(64, session.PW_Session_Digest__c.length(), 'Only the session digest is stored');
        Assert.areEqual(
            'Phone <b>Safari</b>',
            session.PW_Device_Label__c,
            'Control characters are removed from the label'
        );
        Assert.areEqual(PW_Identity.MODE_MAGIC_LINK, session.PW_Mode__c, 'The mode is magic link');
    }

    @IsTest
    static void refusesBadExpiredLockedOrContactlessLinks() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            String expired = PW_Digest.randomUrlValue();
            challengeFor(
                person,
                expired,
                new Map<Schema.SObjectField, Object>{
                    PW_Login_Challenge__c.PW_Expires_At__c => Datetime.now().addSeconds(-1)
                }
            );
            String locked = PW_Digest.randomUrlValue();
            challengeFor(
                person,
                locked,
                new Map<Schema.SObjectField, Object>{
                    PW_Login_Challenge__c.PW_Attempts__c => PW_MagicLinkService.MAX_CODE_ATTEMPTS
                }
            );
            String unknown = PW_Digest.randomUrlValue();
            challengeFor(
                person,
                unknown,
                new Map<Schema.SObjectField, Object>{ PW_Login_Challenge__c.PW_Contact__c => null }
            );
            for (
                String linkValue : new List<String>{ null, 'bad', expired, locked, unknown, PW_Digest.randomUrlValue() }
            ) {
                PW_MagicLinkService.SessionResult result = PW_MagicLinkService.exchangeLink(linkValue, null);
                Assert.isFalse(result.success, 'Refused: ' + linkValue);
                Assert.isNull(result.sessionValue, 'No session value on failure');
            }
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Portal_Session__c WITH SYSTEM_MODE], 'No session is created');
        }
    }

    @IsTest
    static void codeSignsInWithTheRightAddress() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            challengeFor(person, PW_Digest.randomUrlValue(), new Map<Schema.SObjectField, Object>());
            Assert.isFalse(
                PW_MagicLinkService.exchangeCode('other@example.org', CODE, null).success,
                'The code only works with its address'
            );
            PW_MagicLinkService.SessionResult result = PW_MagicLinkService.exchangeCode(person.Email, CODE, 'Laptop');
            Assert.isTrue(result.success, 'The right code signs in');
            Assert.areEqual(
                person.Id,
                PW_IdentityResolver.resolve(result.sessionValue).contactId,
                'The session resolves to the Contact'
            );
            Assert.isFalse(
                PW_MagicLinkService.exchangeCode(person.Email, CODE, null).success,
                'A used code never works again'
            );
        }
    }

    @IsTest
    static void wrongCodesLockTheChallengeAndAreSaved() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            PW_Login_Challenge__c challenge = challengeFor(
                person,
                PW_Digest.randomUrlValue(),
                new Map<Schema.SObjectField, Object>()
            );
            for (Integer i = 0; i < PW_MagicLinkService.MAX_CODE_ATTEMPTS; i++) {
                Assert.isFalse(
                    PW_MagicLinkService.exchangeCode(person.Email, '00000000', null).success,
                    'A wrong code fails'
                );
            }
            PW_Login_Challenge__c after = [
                SELECT PW_Attempts__c, PW_Consumed__c
                FROM PW_Login_Challenge__c
                WHERE Id = :challenge.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(PW_MagicLinkService.MAX_CODE_ATTEMPTS, after.PW_Attempts__c, 'Every wrong code is counted');
            Assert.isTrue(after.PW_Consumed__c, 'The challenge locks at the cap');
            Assert.isFalse(
                PW_MagicLinkService.exchangeCode(person.Email, CODE, null).success,
                'The right code no longer works'
            );
            for (String code : new List<String>{ null, '1234567', '123456789', 'abcdefgh' }) {
                Assert.isFalse(
                    PW_MagicLinkService.exchangeCode(person.Email, code, null).success,
                    'Malformed code fails: ' + code
                );
            }
        }
    }

    @IsTest
    static void aCodeThatIsNotEightDigitsIsAWrongTry() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            PW_Login_Challenge__c challenge = challengeFor(
                person,
                PW_Digest.randomUrlValue(),
                new Map<Schema.SObjectField, Object>()
            );
            String wrong = JSON.serialize(PW_MagicLinkService.exchangeCode(person.Email, '00000000', null));
            // With the wrong 8-digit code above, these four make five wrong tries, which lock the code.
            for (
                String code : new List<String>{
                    CODE.left(6),
                    CODE + '9',
                    CODE.left(7) + 'a',
                    CODE.left(4) +
                    ' ' +
                    CODE.right(4)
                }
            ) {
                Assert.areEqual(
                    wrong,
                    JSON.serialize(PW_MagicLinkService.exchangeCode(person.Email, code, null)),
                    'A code that is not 8 digits gets the answer a wrong code gets: ' + code
                );
            }
            PW_Login_Challenge__c after = [
                SELECT PW_Attempts__c, PW_Consumed__c
                FROM PW_Login_Challenge__c
                WHERE Id = :challenge.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(
                PW_MagicLinkService.MAX_CODE_ATTEMPTS,
                after.PW_Attempts__c,
                'Each counts as one wrong try'
            );
            Assert.isTrue(after.PW_Consumed__c, 'Five of them lock the code');
            String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));
            Assert.areEqual(
                5,
                [
                    SELECT PW_Count__c
                    FROM PW_Rate_Limit_Bucket__c
                    WHERE PW_Bucket_Digest__c = :PW_Digest.sha256Hex('verify:email:' + emailDigest)
                    WITH SYSTEM_MODE
                ]
                .PW_Count__c,
                'Each counts against the address too'
            );
        }
    }

    @IsTest
    static void limitsCodeChecksPerAddress() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex(
                            'verify:email:' + emailDigest
                        ),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => PW_MagicLinkService.CODE_CHECKS_PER_WINDOW
                    }
                }
            );
            challengeFor(person, PW_Digest.randomUrlValue(), new Map<Schema.SObjectField, Object>());
            try {
                PW_MagicLinkService.exchangeCode(person.Email, CODE, null);
                Assert.fail('Code checks past the limit must be refused, even with the right code');
            } catch (PW_Exception.RateLimitedException error) {
                Assert.areEqual(
                    0,
                    [SELECT COUNT() FROM PW_Portal_Session__c WITH SYSTEM_MODE],
                    'No session is created'
                );
            }
        }
    }

    @IsTest
    static void signOutRevokesOnlyThatSession() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            String first = PW_Digest.randomUrlValue();
            String second = PW_Digest.randomUrlValue();
            challengeFor(person, first, new Map<Schema.SObjectField, Object>());
            String sessionValue = PW_MagicLinkService.exchangeLink(first, null).sessionValue;
            challengeFor(person, second, new Map<Schema.SObjectField, Object>());
            String otherDevice = PW_MagicLinkService.exchangeLink(second, null).sessionValue;
            Assert.areEqual(1, PW_MagicLinkService.signOut(sessionValue), 'One session is revoked');
            Assert.areEqual(0, PW_MagicLinkService.signOut(sessionValue), 'Signing out twice does nothing');
            Assert.areEqual(0, PW_MagicLinkService.signOut('bad'), 'A malformed value does nothing');
            try {
                PW_IdentityResolver.resolve(sessionValue);
                Assert.fail('A revoked session must not resolve');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.areEqual(
                    person.Id,
                    PW_IdentityResolver.resolve(otherDevice).contactId,
                    'The other device stays signed in'
                );
            }
        }
    }

    @IsTest
    static void staffRevokeTwoHundredSessionsInUserMode() {
        User staff = PW_TestDataFactory.createUser('Standard User', new List<String>{ 'PW_Admin' });
        List<PW_Portal_Session__c> sessions;
        List<Contact> contacts;
        System.runAs(runner()) {
            contacts = PW_TestDataFactory.createContacts(200);
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Contact person : contacts) {
                rows.add(new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Contact__c => person.Id });
                rows.add(new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Contact__c => person.Id });
            }
            sessions = PW_TestDataFactory.createPortalSessions(rows);
        }
        System.runAs(staff) {
            Set<Id> contactIds = new Map<Id, Contact>(contacts).keySet();
            Set<Id> byId = new Set<Id>{ sessions[0].Id, sessions[1].Id };
            Assert.areEqual(2, PW_MagicLinkService.revokeSessions(byId), 'Two sessions revoked by Id');
            Assert.areEqual(0, PW_MagicLinkService.revokeSessions(byId), 'Already revoked sessions are skipped');
            Assert.areEqual(
                398,
                PW_MagicLinkService.revokeForContacts(contactIds),
                'Every other session for 200 Contacts is revoked'
            );
            Assert.areEqual(0, PW_MagicLinkService.revokeSessions(null), 'Null revokes nothing');
            try {
                Database.update(
                    new PW_Portal_Session__c(Id = sessions[0].Id, PW_Revoked__c = false),
                    AccessLevel.USER_MODE
                );
                Assert.fail('Staff must not edit a session directly');
            } catch (TypeException error) {
                Assert.isTrue(error.getMessage().contains('not allowed'), 'User mode refuses the edit');
            }
        }
        Assert.areEqual(
            400,
            [SELECT COUNT() FROM PW_Portal_Session__c WHERE PW_Revoked__c = TRUE WITH SYSTEM_MODE],
            'All 400 sessions are revoked'
        );
    }

    @IsTest
    static void staffWithoutAccessCannotRevoke() {
        User noAccess = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        PW_Portal_Session__c session;
        System.runAs(runner()) {
            session = PW_TestDataFactory.createPortalSessions(
                new List<Map<Schema.SObjectField, Object>>{ new Map<Schema.SObjectField, Object>() }
            )[0];
        }
        System.runAs(noAccess) {
            try {
                PW_MagicLinkService.revokeSessions(new Set<Id>{ session.Id });
                Assert.fail('A user with no access must not revoke sessions');
            } catch (QueryException error) {
                Assert.isTrue(String.isNotBlank(error.getMessage()), 'User mode refuses the read');
            }
        }
    }

    @IsTest
    static void signInUrlPutsTheLinkInTheFragment() {
        System.runAs(runner()) {
            PW_MagicLinkService.portalUrlOverride = 'https://example.org/volunteer/';
            String linkValue = PW_Digest.randomUrlValue();
            Assert.areEqual(
                'https://example.org/volunteer' + PW_MagicLinkService.SIGN_IN_PATH + '#link=' + linkValue,
                PW_MagicLinkService.signInUrl(linkValue),
                'The portal address, the sign-in path, and the value in the fragment'
            );
        }
    }

    @IsTest
    static void noPortalAddressMeansNoLink() {
        System.runAs(runner()) {
            PW_MagicLinkService.portalUrlOverride = '';
            Assert.isNull(PW_MagicLinkService.signInUrl('abc'), 'With no portal address there is no link at all');
        }
    }

    @IsTest
    static void signInUrlUsesOnlyThePortalSiteOrTheSetting() {
        System.runAs(runner()) {
            String base = PW_MagicLinkService.portalBaseUrl();
            String url = PW_MagicLinkService.signInUrl('abc');
            if (base == null) {
                Assert.isNull(url, 'With no portal address there is no link, never the org domain');
                return;
            }
            Assert.isTrue(url.startsWith('https://'), 'The URL is https: ' + url);
            Assert.isFalse(url.contains('.my.salesforce.com'), 'Never the internal org domain: ' + url);
            Assert.isFalse(url.contains('vforcesite'), 'Never the Visualforce path: ' + url);
        }
    }
}
