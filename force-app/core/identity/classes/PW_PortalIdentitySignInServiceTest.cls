/**
 * Tests PW_PortalIdentitySignInService against the IDN-001 scenarios in
 * score/acceptance/idn.feature: requesting a sign-in email, trading a link or code for a session,
 * signing out, who am I, devices, staff revocation, and welcome links. Sign-in calls run as a user
 * with no Portwood access, the way the portal guest user does.
 */
@IsTest(testFor='ApexClass:PW_PortalIdentitySignInService')
private class PW_PortalIdentitySignInServiceTest {
    private static final String CODE = '4829135670'.left(PW_MagicLinkService.CODE_DIGITS);
    private static final String DEVICE = 'Ana\'s phone';

    private static PW_IPortalIdentitySignInService service() {
        return PW_PortalIdentityServices.signIn();
    }

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static Contact volunteer(String firstName, String email) {
        return PW_TestDataFactory.contact()
            .withEmail(email)
            .withVolunteerStatus('Active')
            .put('FirstName', firstName)
            .insertOne();
    }

    private static String digestOf(String email) {
        return PW_Digest.sha256Hex(PW_Digest.normalizeEmail(email));
    }

    // An open challenge whose link key and code the test knows.
    private static PW_Login_Challenge__c challenge(Contact person, String linkKey, Map<SObjectField, Object> extra) {
        String emailDigest = digestOf(person.Email);
        Map<SObjectField, Object> row = new Map<SObjectField, Object>{
            PW_Login_Challenge__c.PW_Contact__c => person.Id,
            PW_Login_Challenge__c.PW_Email_Digest__c => emailDigest,
            PW_Login_Challenge__c.PW_Otp_Digest__c => PW_LoginChallengeDomain.codeDigest(emailDigest, CODE),
            PW_Login_Challenge__c.PW_Link_Digest__c => PW_Digest.sha256Hex(linkKey),
            PW_Login_Challenge__c.PW_Expires_At__c => Datetime.now().addMinutes(15),
            PW_Login_Challenge__c.PW_Attempts__c => 0,
            PW_Login_Challenge__c.PW_Consumed__c => false
        };
        row.putAll(extra);
        return PW_TestDataFactory.createLoginChallenges(new List<Map<SObjectField, Object>>{ row })[0];
    }

    private static List<Map<SObjectField, Object>> sessionRows(Contact person, Integer count) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Portal_Session__c.PW_Contact__c => person.Id,
                    PW_Portal_Session__c.PW_Issued_Contact_Id__c => person.Id,
                    PW_Portal_Session__c.PW_Email_Digest__c => digestOf(person.Email),
                    PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(PW_Digest.randomUrlValue()),
                    PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addDays(30),
                    PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_MAGIC_LINK,
                    PW_Portal_Session__c.PW_Device_Label__c => 'Device ' + i,
                    PW_Portal_Session__c.PW_Last_Used_At__c => Datetime.now().addMinutes(-i),
                    PW_Portal_Session__c.PW_Revoked__c => false
                }
            );
        }
        return rows;
    }

    private static List<PW_Portal_Session__c> sessions(Contact person, Integer count) {
        return PW_TestDataFactory.createPortalSessions(sessionRows(person, count));
    }

    private static PW_Identity signedIn(PW_Portal_Session__c session) {
        return new PW_Identity(session.PW_Contact__c, PW_Identity.MODE_MAGIC_LINK, session.Id);
    }

    private static Map<Id, PW_Portal_Session__c> reread(List<PW_Portal_Session__c> rows) {
        return new Map<Id, PW_Portal_Session__c>(
            [SELECT Id, PW_Revoked__c FROM PW_Portal_Session__c WHERE Id IN :rows WITH SYSTEM_MODE]
        );
    }

    private static Integer sessionCount() {
        return [SELECT COUNT() FROM PW_Portal_Session__c WITH SYSTEM_MODE LIMIT 1000];
    }

    private static PW_CodeExchangeDto codeFor(String email, String code) {
        PW_CodeExchangeDto exchange = new PW_CodeExchangeDto();
        exchange.email = email;
        exchange.code = code;
        return exchange;
    }

    private static String refusal(Attempt attempt) {
        try {
            attempt.run();
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private interface Attempt {
        /**
         * Makes the call.
         */
        void run();
    }

    private class RequestAttempt implements Attempt {
        private final String email;
        RequestAttempt(String email) {
            this.email = email;
        }
        /**
         * Makes the call.
         */
        public void run() {
            PW_SignInRequestDto request = new PW_SignInRequestDto();
            request.email = email;
            service().requestSignIn(email == null ? null : request);
        }
    }

    private class LinkAttempt implements Attempt {
        private final String linkKey;
        private final String device;
        LinkAttempt(String linkKey, String device) {
            this.linkKey = linkKey;
            this.device = device;
        }
        /**
         * Makes the call.
         */
        public void run() {
            service().exchangeLink(linkKey, device);
        }
    }

    private class CodeAttempt implements Attempt {
        private final PW_CodeExchangeDto exchange;
        private final String device;
        CodeAttempt(PW_CodeExchangeDto exchange, String device) {
            this.exchange = exchange;
            this.device = device;
        }
        /**
         * Makes the call.
         */
        public void run() {
            service().exchangeCode(exchange, device);
        }
    }

    private class RevokeAttempt implements Attempt {
        private final PW_Identity identity;
        private final Id sessionId;
        RevokeAttempt(PW_Identity identity, Id sessionId) {
            this.identity = identity;
            this.sessionId = sessionId;
        }
        /**
         * Makes the call.
         */
        public void run() {
            service().revokeMySession(identity, sessionId);
        }
    }

    private class ListAttempt implements Attempt {
        private final List<Id> ids;
        private final Boolean welcome;
        ListAttempt(List<Id> ids, Boolean welcome) {
            this.ids = ids;
            this.welcome = welcome;
        }
        /**
         * Makes the call.
         */
        public void run() {
            if (welcome) {
                service().issueWelcomeLinks(ids);
            } else {
                service().revokeSessions(ids);
            }
        }
    }

    @IsTest
    static void requestSignInGivesEveryAddressTheSameAnswer() {
        Contact ana;
        System.runAs(admin()) {
            ana = volunteer('Ana', 'ana.ruiz@example.org');
        }
        System.runAs(guestLike()) {
            PW_SignInRequestDto known = new PW_SignInRequestDto();
            known.email = ana.Email;
            known.returnPath = 'https://evil.example.com/steal';
            PW_SignInRequestDto unknown = new PW_SignInRequestDto();
            unknown.email = 'nobody.here@example.org';
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            PW_SignInAckDto knownAck = service().requestSignIn(known);
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            PW_SignInAckDto unknownAck = service().requestSignIn(unknown);
            Test.stopTest();
            Assert.areEqual(JSON.serialize(knownAck), JSON.serialize(unknownAck), 'Same answer for every email');
            Assert.areEqual(
                PW_MagicLinkService.CODE_DIGITS,
                knownAck.codeLength,
                'The answer says how long the code is'
            );
            Assert.areEqual(
                PW_PortalIdentitySignInService.MESSAGE_CHECK_EMAIL,
                knownAck.messageKey,
                'Check your email'
            );
            Assert.isTrue(queries <= 6, 'Request stays near its budget: ' + queries + ' queries');
            Assert.isTrue(dml <= 6, 'Request stays near its budget: ' + dml + ' DML');
        }
        List<PW_Login_Challenge__c> made = [
            SELECT PW_Contact__c, PW_Email_Digest__c
            FROM PW_Login_Challenge__c
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Name
        ];
        Assert.areEqual(2, made.size(), 'Both requests make a challenge');
        Assert.areEqual(ana.Id, made[0].PW_Contact__c, 'The known address is tied to Ana');
        Assert.isNull(made[1].PW_Contact__c, 'The unknown address has no Contact');
    }

    @IsTest
    static void requestSignInRefusesBadAddressesAndFloods() {
        Contact ana;
        System.runAs(admin()) {
            ana = volunteer('Ana', 'ana.ruiz@example.org');
        }
        System.runAs(guestLike()) {
            for (String email : new List<String>{ null, '', 'not-an-email', 'x'.repeat(75) + '@example.org' }) {
                Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal(new RequestAttempt(email)), 'Refuses ' + email);
            }
            Test.startTest();
            String last;
            for (Integer i = 0; i <= PW_MagicLinkService.EMAIL_REQUESTS_PER_WINDOW; i++) {
                last = refusal(new RequestAttempt(ana.Email));
            }
            Test.stopTest();
            Assert.areEqual(PW_Exception.LABEL_RATE_LIMITED, last, 'Requests past the limit for one email are refused');
        }
    }

    @IsTest
    static void exchangeLinkGivesAThirtyDaySession() {
        Contact lee;
        String linkKey = PW_Digest.randomUrlValue();
        System.runAs(admin()) {
            lee = PW_TestDataFactory.contact()
                .withEmail('lee.park@example.org')
                .put('FirstName', 'Lee')
                .put('PW_Is_Lead__c', true)
                .insertOne();
            PW_TestDataFactoryPeople.volunteerGroup().withLeader(lee.Id).insertOne();
            challenge(lee, linkKey, new Map<SObjectField, Object>());
        }
        System.runAs(guestLike()) {
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            PW_PortalSessionInfoDto info = service().exchangeLink(linkKey, DEVICE);
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Test.stopTest();
            Assert.areEqual('Lee', info.firstName, 'The answer has the first name');
            Assert.isTrue(info.lead, 'Lee leads shifts');
            Assert.isTrue(info.groupLeader, 'Lee leads a group');
            Assert.isTrue(info.expiresAt > Datetime.now().addDays(29), 'The session lasts 30 days');
            Assert.isTrue(queries <= 4, 'Within 4 SOQL: ' + queries);
            Assert.isTrue(dml <= 3, 'Within 3 DML: ' + dml);
            PW_Portal_Session__c saved = [
                SELECT PW_Contact__c, PW_Session_Digest__c, PW_Device_Label__c, PW_Mode__c
                FROM PW_Portal_Session__c
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            Assert.areEqual(lee.Id, saved.PW_Contact__c, 'The session is Lee\'s');
            Assert.areEqual(
                PW_Digest.sha256Hex(info.sessionKey),
                saved.PW_Session_Digest__c,
                'Only the digest is kept'
            );
            Assert.areEqual(DEVICE, saved.PW_Device_Label__c, 'The device is named');
            Assert.areEqual(
                PW_PortalIdentitySignInService.LABEL_LINK_EXPIRED,
                refusal(new LinkAttempt(linkKey, 'Another laptop')),
                'A link works only once'
            );
        }
        Assert.areEqual(1, sessionCount(), 'Lee still has exactly one session');
    }

    @IsTest
    static void exchangeLinkRefusesBadExpiredAndFloodedLinks() {
        Contact ana;
        String oldKey = PW_Digest.randomUrlValue();
        String usedKey = PW_Digest.randomUrlValue();
        System.runAs(admin()) {
            ana = volunteer('Ana', 'ana.ruiz@example.org');
            challenge(
                ana,
                oldKey,
                new Map<SObjectField, Object>{ PW_Login_Challenge__c.PW_Expires_At__c => Datetime.now().addMinutes(-1) }
            );
            challenge(ana, usedKey, new Map<SObjectField, Object>{ PW_Login_Challenge__c.PW_Consumed__c => true });
        }
        System.runAs(guestLike()) {
            List<Attempt> malformed = new List<Attempt>{
                new LinkAttempt('', DEVICE),
                new LinkAttempt('k'.repeat(65), DEVICE),
                new LinkAttempt('bad key!', DEVICE),
                new LinkAttempt(oldKey, ''),
                new LinkAttempt(oldKey, 'd'.repeat(81))
            };
            for (Attempt attempt : malformed) {
                Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal(attempt), 'Malformed input is refused');
            }
            for (String key : new List<String>{ oldKey, usedKey, 'never-issued' }) {
                Assert.areEqual(
                    PW_PortalIdentitySignInService.LABEL_LINK_EXPIRED,
                    refusal(new LinkAttempt(key, DEVICE)),
                    'An expired, used, or unknown link is refused the same way'
                );
            }
            Test.startTest();
            String last;
            for (Integer i = 0; i < PW_PortalIdentitySignInService.LINK_TRADES_PER_WINDOW; i++) {
                last = refusal(new LinkAttempt('wrong-' + i, DEVICE));
            }
            Test.stopTest();
            Assert.areEqual(
                PW_Exception.LABEL_RATE_LIMITED,
                last,
                'Link trades past the limit for a network are refused'
            );
        }
        Assert.areEqual(0, sessionCount(), 'No session is made');
    }

    @IsTest
    static void exchangeCodeCountsWrongCodesAndGivesASession() {
        Contact ana;
        Contact ben;
        PW_Login_Challenge__c open;
        System.runAs(admin()) {
            ben = volunteer('Ben', 'ben.cole@example.org');
            challenge(ben, PW_Digest.randomUrlValue(), new Map<SObjectField, Object>());
            ana = volunteer('Ana', 'ana.ruiz@example.org');
            open = challenge(
                ana,
                PW_Digest.randomUrlValue(),
                new Map<SObjectField, Object>{ PW_Login_Challenge__c.PW_Attempts__c => 2 }
            );
        }
        System.runAs(guestLike()) {
            for (String malformed : new List<String>{ '48a9', '', '1'.repeat(PW_MagicLinkService.CODE_DIGITS + 1) }) {
                Assert.areEqual(
                    PW_PortalIdentitySignInService.LABEL_CODE_WRONG,
                    refusal(new CodeAttempt(codeFor(ben.Email, malformed), DEVICE)),
                    'A code of the wrong form is answered like a wrong code: ' + malformed
                );
            }
            Assert.areEqual(
                PW_PortalIdentitySignInService.LABEL_CODE_WRONG,
                refusal(new CodeAttempt(codeFor(ben.Email, null), DEVICE)),
                'A missing code is answered like a wrong code'
            );
            Assert.areEqual(
                PW_Exception.LABEL_VALIDATION,
                refusal(new CodeAttempt(null, DEVICE)),
                'A missing exchange is refused'
            );
            Assert.areEqual(
                PW_PortalIdentitySignInService.LABEL_CODE_WRONG,
                refusal(new CodeAttempt(codeFor(ana.Email, '0'.repeat(PW_MagicLinkService.CODE_DIGITS)), DEVICE)),
                'A wrong code is refused'
            );
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            PW_PortalSessionInfoDto info = service().exchangeCode(codeFor(ana.Email, CODE), 'Library computer');
            Integer queries = Limits.getQueries() - queriesBefore;
            Test.stopTest();
            Assert.isNotNull(info.sessionKey, 'The right code gives a session');
            Assert.areEqual('Ana', info.firstName, 'The answer has the first name');
            Assert.isFalse(info.groupLeader, 'Ana leads no group');
            Assert.isTrue(queries <= 6, 'Code trade stays near its budget: ' + queries);
        }
        PW_Login_Challenge__c used = [
            SELECT PW_Consumed__c, PW_Attempts__c
            FROM PW_Login_Challenge__c
            WHERE Id = :open.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(3, used.PW_Attempts__c, 'The wrong code was counted and stayed counted');
        Assert.isTrue(used.PW_Consumed__c, 'The challenge is used');
    }

    @IsTest
    static void exchangeCodeSaysWhenTheChallengeIsUsedUp() {
        Contact ana;
        System.runAs(admin()) {
            ana = volunteer('Ana', 'ana.ruiz@example.org');
            challenge(
                ana,
                PW_Digest.randomUrlValue(),
                new Map<SObjectField, Object>{
                    PW_Login_Challenge__c.PW_Attempts__c => PW_MagicLinkService.MAX_CODE_ATTEMPTS,
                    PW_Login_Challenge__c.PW_Consumed__c => true
                }
            );
        }
        System.runAs(guestLike()) {
            Test.startTest();
            String usedUp = refusal(new CodeAttempt(codeFor(ana.Email, CODE), DEVICE));
            String unknown = refusal(
                new CodeAttempt(codeFor('nobody.here@example.org', '1'.repeat(PW_MagicLinkService.CODE_DIGITS)), DEVICE)
            );
            Test.stopTest();
            Assert.areEqual(
                PW_PortalIdentitySignInService.LABEL_LINK_EXPIRED,
                usedUp,
                'The right code after the wrong-code limit is refused as used up'
            );
            Assert.areEqual(
                PW_PortalIdentitySignInService.LABEL_CODE_WRONG,
                unknown,
                'A code for an unknown email gets the wrong-code refusal'
            );
        }
        Assert.areEqual(0, sessionCount(), 'No session is made');
    }

    @IsTest
    static void signOutEndsOnlyThisDevice() {
        List<PW_Portal_Session__c> anas;
        System.runAs(admin()) {
            anas = sessions(volunteer('Ana', 'ana.ruiz@example.org'), 2);
        }
        Test.startTest();
        PW_SubmitResultDto result = service().signOut(signedIn(anas[0]));
        PW_SubmitResultDto portalUser = service()
            .signOut(new PW_Identity(anas[0].PW_Contact__c, PW_Identity.MODE_PORTAL_USER, null));
        Test.stopTest();
        Assert.isTrue(result.accepted, 'Sign-out is accepted');
        Assert.isTrue(portalUser.accepted, 'A logged-in portal user is answered the same way');
        Map<Id, PW_Portal_Session__c> after = reread(anas);
        Assert.isTrue(after.get(anas[0].Id).PW_Revoked__c, 'This device is signed out');
        Assert.isFalse(after.get(anas[1].Id).PW_Revoked__c, 'The other device stays signed in');
    }

    @IsTest
    static void whoAmIDescribesTheSignedInVolunteer() {
        PW_Portal_Session__c session;
        System.runAs(admin()) {
            Contact lee = PW_TestDataFactory.contact()
                .withEmail('lee.park@example.org')
                .put('FirstName', 'Lee')
                .put('LastName', 'Park')
                .put('PW_Is_Lead__c', true)
                .put('PW_Manages_Household__c', true)
                .insertOne();
            PW_TestDataFactoryPeople.volunteerGroup().withLeader(lee.Id).insertOne();
            session = sessions(lee, 1)[0];
        }
        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        PW_WhoAmIDto who = service().whoAmI(signedIn(session));
        Integer queries = Limits.getQueries() - queriesBefore;
        Test.stopTest();
        Assert.areEqual('Lee', who.firstName, 'First name');
        Assert.areEqual('Park', who.lastName, 'Last name');
        Assert.areEqual('lee.park@example.org', who.email, 'Email');
        Assert.isTrue(who.lead && who.groupLeader && who.householdManager, 'Lead, group leader, household manager');
        Assert.isFalse(who.minor, 'Not a minor');
        Assert.isTrue(queries <= 3, 'Within 3 SOQL: ' + queries);
        Assert.isFalse(
            JSON.serialize(who).contains(String.valueOf(session.PW_Contact__c).left(15)),
            'The answer has no Contact Id'
        );
    }

    @IsTest
    static void whoAmIFailsClosedWhenTheContactIsGone() {
        Contact gone;
        System.runAs(admin()) {
            gone = volunteer('Gone', 'gone@example.org');
            delete as system gone;
        }
        try {
            service().whoAmI(new PW_Identity(gone.Id, PW_Identity.MODE_MAGIC_LINK, null));
            Assert.fail('A deleted Contact must not resolve');
        } catch (PW_Exception.NotAuthorizedException error) {
            Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'Not authorized');
        }
    }

    @IsTest
    static void devicesListAndRevokeStayWithinTheVolunteer() {
        List<PW_Portal_Session__c> anas;
        PW_Portal_Session__c bens;
        Id deletedId;
        System.runAs(admin()) {
            Contact ana = volunteer('Ana', 'ana.ruiz@example.org');
            List<Map<SObjectField, Object>> rows = sessionRows(ana, 4);
            rows[2].put(PW_Portal_Session__c.PW_Revoked__c, true);
            rows[3].put(PW_Portal_Session__c.PW_Expires_At__c, Datetime.now().addDays(-1));
            anas = PW_TestDataFactory.createPortalSessions(rows);
            bens = sessions(volunteer('Ben', 'ben.cole@example.org'), 2)[0];
            PW_Portal_Session__c doomed = sessions(ana, 1)[0];
            deletedId = doomed.Id;
            delete as system doomed;
        }
        PW_Identity ana = signedIn(anas[0]);
        List<PW_DeviceSessionViewDto> devices = service().listMySessions(ana);
        Assert.areEqual(2, devices.size(), 'Only live sessions are listed');
        Assert.areEqual(anas[0].Id, devices[0].sessionId, 'Newest use first');
        Assert.isTrue(devices[0].current, 'This device is marked current');
        Assert.isFalse(devices[1].current, 'The other device is not current');

        Assert.areEqual(
            PW_Exception.LABEL_NOT_AUTHORIZED,
            refusal(new RevokeAttempt(ana, bens.Id)),
            'Another volunteer\'s device cannot be signed out'
        );
        Assert.areEqual(PW_RestSupport.LABEL_NOT_FOUND, refusal(new RevokeAttempt(ana, deletedId)), 'A gone session');
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal(new RevokeAttempt(ana, null)), 'A missing Id');
        Assert.areEqual(
            PW_Exception.LABEL_VALIDATION,
            refusal(new RevokeAttempt(ana, anas[0].PW_Contact__c)),
            'An Id of another kind'
        );

        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        List<PW_DeviceSessionViewDto> left = service().revokeMySession(ana, anas[1].Id);
        Integer queries = Limits.getQueries() - queriesBefore;
        Test.stopTest();
        Assert.areEqual(1, left.size(), 'Only this device is left');
        Assert.isTrue(left[0].current, 'And it is current');
        Assert.isTrue(queries <= 2, 'Within 2 SOQL: ' + queries);
        Assert.isTrue(reread(new List<PW_Portal_Session__c>{ anas[1] }).get(anas[1].Id).PW_Revoked__c, 'Revoked');
        Assert.isFalse(reread(new List<PW_Portal_Session__c>{ bens }).get(bens.Id).PW_Revoked__c, 'Ben is untouched');
    }

    @IsTest
    static void staffSignTwoHundredVolunteersOutOfEveryDevice() {
        List<Id> contactIds = new List<Id>();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        PW_Portal_Session__c cara;
        System.runAs(admin()) {
            for (Contact person : PW_TestDataFactory.createContacts(200)) {
                contactIds.add(person.Id);
                rows.addAll(sessionRows(person, 2));
            }
            PW_TestDataFactory.createPortalSessions(rows);
            cara = sessions(volunteer('Cara', 'cara.diaz@example.org'), 1)[0];
        }
        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        Integer dmlBefore = Limits.getDmlStatements();
        Integer revoked = service().revokeSessions(contactIds);
        Integer queries = Limits.getQueries() - queriesBefore;
        Integer dml = Limits.getDmlStatements() - dmlBefore;
        Test.stopTest();
        Assert.areEqual(400, revoked, 'Every live session is revoked');
        Assert.isTrue(queries <= 1 && dml <= 1, 'Within 1 SOQL and 1 DML: ' + queries + ', ' + dml);
        Assert.isFalse(reread(new List<PW_Portal_Session__c>{ cara }).get(cara.Id).PW_Revoked__c, 'Cara is untouched');
        Assert.areEqual(0, service().revokeSessions(null), 'No one named, no one signed out');

        contactIds.add(cara.PW_Contact__c);
        Assert.areEqual(
            PW_PortalIdentitySignInService.LABEL_TOO_MANY,
            refusal(new ListAttempt(contactIds, false)),
            'More than 200 at once is refused'
        );
    }

    @IsTest
    static void aUserWithNoPortwoodAccessSignsNoOneOut() {
        PW_Portal_Session__c session;
        System.runAs(admin()) {
            session = sessions(volunteer('Ana', 'ana.ruiz@example.org'), 1)[0];
        }
        System.runAs(guestLike()) {
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                refusal(new ListAttempt(new List<Id>{ session.PW_Contact__c }, false)),
                'A user who may not see sessions is refused'
            );
        }
        Assert.isFalse(reread(new List<PW_Portal_Session__c>{ session }).get(session.Id).PW_Revoked__c, 'Untouched');
    }

    @IsTest
    static void welcomeLinksGoToActiveVolunteersWithEmail() {
        Contact ana;
        Contact ben;
        Contact cy;
        Contact dee;
        System.runAs(admin()) {
            ana = volunteer('Ana', 'ana.ruiz@example.org');
            ben = volunteer('Ben', 'ben.cole@example.org');
            cy = PW_TestDataFactory.contact().withEmail(null).withVolunteerStatus('Active').insertOne();
            dee = PW_TestDataFactory.contact().withVolunteerStatus('Prospect').insertOne();
        }
        PW_MagicLinkService.portalUrlOverride = 'https://portal.example.org/volunteer';
        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        List<PW_WelcomeLinkDto> links = service().issueWelcomeLinks(new List<Id>{ ana.Id, ben.Id, cy.Id, dee.Id });
        Integer queries = Limits.getQueries() - queriesBefore;
        Test.stopTest();
        Assert.areEqual(2, links.size(), 'Only Ana and Ben get links');
        Assert.isTrue(queries <= 2, 'Within 2 SOQL: ' + queries);
        Map<Id, PW_WelcomeLinkDto> byContact = new Map<Id, PW_WelcomeLinkDto>();
        for (PW_WelcomeLinkDto link : links) {
            byContact.put(link.contactId, link);
            Assert.isTrue(link.expiresAt > Datetime.now().addDays(6), 'The link lasts 7 days');
            Assert.isTrue(link.loginLink.contains('#link='), 'The key is after "#"');
        }
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Login_Challenge__c WHERE PW_Contact__c IN (:cy.Id, :dee.Id) WITH SYSTEM_MODE],
            'No link for a person with no email or not Active'
        );
        String anaKey = byContact.get(ana.Id).loginLink.substringAfter('#link=');
        Assert.isNotNull(service().exchangeLink(anaKey, DEVICE).sessionKey, 'Ana\'s link signs her in');
        Assert.areEqual(
            PW_PortalIdentitySignInService.LABEL_LINK_EXPIRED,
            refusal(new LinkAttempt(anaKey, DEVICE)),
            'Once'
        );
        Assert.areEqual(0, service().issueWelcomeLinks(new List<Id>()).size(), 'No one named, no links');
    }

    @IsTest
    static void welcomeLinksForTwoHundredFitTheBudget() {
        List<Id> contactIds = new List<Id>();
        System.runAs(admin()) {
            contactIds.addAll(
                new Map<Id, Contact>(PW_TestDataFactory.contact().withVolunteerStatus('Active').insertMany(201))
                    .keySet()
            );
        }
        Assert.areEqual(
            PW_PortalIdentitySignInService.LABEL_TOO_MANY,
            refusal(new ListAttempt(contactIds, true)),
            'More than 200 at once is refused'
        );
        contactIds.remove(200);
        PW_MagicLinkService.portalUrlOverride = 'https://portal.example.org/volunteer';
        // The org makes its sign-in pepper once, on the first sign-in ever; an org in use has it.
        PW_IdentitySystem.pepper();
        Test.startTest();
        Integer queriesBefore = Limits.getQueries();
        Integer dmlBefore = Limits.getDmlStatements();
        Integer cpuBefore = Limits.getCpuTime();
        List<PW_WelcomeLinkDto> links = service().issueWelcomeLinks(contactIds);
        Integer queries = Limits.getQueries() - queriesBefore;
        Integer dml = Limits.getDmlStatements() - dmlBefore;
        Integer cpu = Limits.getCpuTime() - cpuBefore;
        Test.stopTest();
        Assert.areEqual(200, links.size(), 'Everyone gets a link');
        Assert.areEqual(200, [SELECT COUNT() FROM PW_Login_Challenge__c WITH SYSTEM_MODE], 'One challenge each');
        Assert.isTrue(queries <= 2 && dml <= 1, 'Within 2 SOQL and 1 DML: ' + queries + ', ' + dml);
        Assert.isTrue(cpu <= 2000, 'Within 2000 ms of CPU: ' + cpu);
    }

    @IsTest
    static void welcomeLinksReadThePortalAddressOnce() {
        List<Id> contactIds = new List<Id>();
        System.runAs(admin()) {
            contactIds.addAll(
                new Map<Id, Contact>(PW_TestDataFactory.contact().withVolunteerStatus('Active').insertMany(4)).keySet()
            );
        }
        Integer queriesBefore = Limits.getQueries();
        service().issueWelcomeLinks(new List<Id>{ contactIds[0] });
        Integer forOne = Limits.getQueries() - queriesBefore;
        queriesBefore = Limits.getQueries();
        service().issueWelcomeLinks(new List<Id>{ contactIds[1], contactIds[2], contactIds[3] });
        Integer forThree = Limits.getQueries() - queriesBefore;
        Assert.isTrue(forThree <= forOne, 'Three links cost no more queries than one: ' + forOne + ', ' + forThree);
    }
}
