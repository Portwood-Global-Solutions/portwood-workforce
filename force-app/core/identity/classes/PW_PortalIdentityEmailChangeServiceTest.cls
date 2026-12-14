/**
 * Tests for PW_PortalIdentityEmailChangeService: a portal email change approved from the current
 * address and verified from the new one, with its keys, refusals, limits, emails, and budgets, and
 * how saveMyProfile (PW_PortalIdentityProfileService) starts one.
 */
@IsTest(testFor='ApexClass:PW_PortalIdentityEmailChangeService, ApexClass:PW_PortalIdentityProfileService')
private class PW_PortalIdentityEmailChangeServiceTest {
    private static final String PORTAL = 'https://helpers.example.org/volunteer';
    private static final String OLD_EMAIL = 'ana.ruiz@example.org';
    private static final String NEW_EMAIL = 'ana.r@example.net';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    // Ana reads Spanish, so each email change email must be written in it.
    private static Contact ana() {
        return PW_TestDataFactory.createContacts(
            new List<Map<Schema.SObjectField, Object>>{
                new Map<Schema.SObjectField, Object>{
                    Contact.FirstName => 'Ana',
                    Contact.LastName => 'Ruiz',
                    Contact.Email => OLD_EMAIL,
                    Contact.PW_Preferred_Language__c => 'es'
                }
            }
        )[0];
    }

    private static Contact other(String email) {
        return PW_TestDataFactory.createContacts(
            new List<Map<Schema.SObjectField, Object>>{
                new Map<Schema.SObjectField, Object>{ Contact.LastName => 'Cole', Contact.Email => email }
            }
        )[0];
    }

    /**
     * Saves an email change at a stage with a key the test knows, as the service would.
     * @param contactId the volunteer
     * @param stage Awaiting Current or Awaiting New
     * @return the raw key
     */
    private static String changeAt(Id contactId, String stage) {
        String key = PW_Digest.randomUrlValue();
        PW_TestDataFactory.createLoginChallenges(
            new List<Map<Schema.SObjectField, Object>>{
                new Map<Schema.SObjectField, Object>{
                    PW_Login_Challenge__c.PW_Contact__c => contactId,
                    PW_Login_Challenge__c.PW_Email_Digest__c => null,
                    PW_Login_Challenge__c.PW_Purpose__c => 'Email Change',
                    PW_Login_Challenge__c.PW_Stage__c => stage,
                    PW_Login_Challenge__c.PW_New_Email__c => NEW_EMAIL,
                    PW_Login_Challenge__c.PW_Link_Digest__c => PW_Digest.sha256Hex(key),
                    PW_Login_Challenge__c.PW_Expires_At__c => Datetime.now().addMinutes(30)
                }
            }
        );
        return key;
    }

    private static String sessionFor(Id contactId) {
        String value = PW_Digest.randomUrlValue();
        PW_TestDataFactory.createPortalSessions(
            new List<Map<Schema.SObjectField, Object>>{
                new Map<Schema.SObjectField, Object>{
                    PW_Portal_Session__c.PW_Contact__c => contactId,
                    PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(value)
                }
            }
        );
        return value;
    }

    private static PW_Login_Challenge__c changeOf(Id contactId) {
        return [
            SELECT PW_Stage__c, PW_New_Email__c, PW_Consumed__c, PW_Link_Digest__c, PW_Expires_At__c, PW_Email_Digest__c
            FROM PW_Login_Challenge__c
            WHERE PW_Contact__c = :contactId AND PW_Purpose__c = 'Email Change'
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT 1
        ];
    }

    private static String emailOf(Id contactId) {
        return [SELECT Email FROM Contact WHERE Id = :contactId WITH SYSTEM_MODE].Email;
    }

    private static Mailbox useMailbox() {
        Mailbox box = new Mailbox();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', box);
        PW_MagicLinkService.portalUrlOverride = PORTAL;
        return box;
    }

    // The key after "#link=" in an emailed confirm link.
    private static String keyIn(String link) {
        Assert.isTrue(link.startsWith(PORTAL + '/confirm-email#link='), 'The link opens the confirm page: ' + link);
        return link.substringAfter('#link=');
    }

    private static Exception refusalOf(String key) {
        try {
            new PW_PortalIdentityEmailChangeService().confirmEmailChange(key);
        } catch (Exception error) {
            return error;
        }
        Assert.fail('The key must be refused');
        return null;
    }

    // saveMyProfile with a new email: the label of its refusal, or "saved".
    private static String saveAnswer(PW_Identity identity, String email) {
        PW_PortalIdentityProfileService service = new PW_PortalIdentityProfileService();
        PW_MyProfileDto profile = service.getMyProfile(identity);
        profile.email = email;
        try {
            service.saveMyProfile(identity, profile);
            return 'saved';
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
    }

    // --- saveMyProfile starts a change ---------------------------------------------------------

    @IsTest
    static void saveMyProfileStartsAChangeAndKeepsTheEmailAndTheSessionWithinBudget() {
        System.runAs(runner()) {
            Contact self = ana();
            String sessionValue = sessionFor(self.Id);
            Mailbox box = useMailbox();
            PW_Identity identity = PW_IdentityResolver.resolve(sessionValue);
            PW_MyProfileDto profile = new PW_PortalIdentityProfileService().getMyProfile(identity);
            profile.email = ' ' + NEW_EMAIL + ' ';
            profile.phone = '555-0199';
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            PW_MyProfileDto saved = new PW_PortalIdentityProfileService().saveMyProfile(identity, profile);
            Assert.isTrue(Limits.getQueries() - queries <= 4, 'saveMyProfile stays within 4 queries');
            Assert.isTrue(Limits.getDmlStatements() - dml <= 4, 'saveMyProfile stays within 4 saves');
            Assert.isTrue(Limits.getCpuTime() - cpu <= 800, 'saveMyProfile stays within 800 ms of CPU');
            Test.stopTest();
            Contact after = [SELECT Email, Phone FROM Contact WHERE Id = :self.Id WITH SYSTEM_MODE];
            Assert.areEqual(OLD_EMAIL, after.Email, 'The email waits for both addresses');
            Assert.areEqual('555-0199', after.Phone, 'The rest of the profile is saved');
            Assert.areEqual(OLD_EMAIL, saved.email, 'The answer shows the email in use');
            Assert.areEqual(
                'myProfile.email.checkCurrent',
                saved.messageKey,
                'The answer says to check the current inbox'
            );
            Assert.areEqual(NEW_EMAIL, saved.pendingEmail, 'The answer names the pending email');
            Assert.areEqual(self.Id, PW_IdentityResolver.resolve(sessionValue).contactId, 'The session still works');
            PW_Login_Challenge__c change = changeOf(self.Id);
            Assert.areEqual('Awaiting Current', change.PW_Stage__c, 'One change waits for the current address');
            Assert.areEqual(NEW_EMAIL, change.PW_New_Email__c, 'For the new email, trimmed');
            Assert.areEqual(1, box.sent.size(), 'One email goes out');
            Assert.areEqual(OLD_EMAIL, box.sent[0].emailAddress, 'Only to the current address');
            Assert.areEqual('es', box.sent[0].language, 'In her Preferred Language');
        }
    }

    @IsTest
    static void saveMyProfileLimitsEmailTakenAnswersSoItCannotListWhoVolunteers() {
        System.runAs(runner()) {
            Contact self = ana();
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Integer index = 0; index < 6; index++) {
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        Contact.LastName => 'Volunteer' + index,
                        Contact.Email => 'volunteer' +
                        index +
                        '@example.org',
                        Contact.Phone => '555-0300'
                    }
                );
            }
            PW_TestDataFactory.createContacts(rows);
            PW_Identity identity = new PW_Identity(self.Id, PW_Identity.MODE_MAGIC_LINK, null);
            List<String> answers = new List<String>();
            Test.startTest();
            for (Map<Schema.SObjectField, Object> row : rows) {
                answers.add(saveAnswer(identity, (String) row.get(Contact.Email)));
            }
            Test.stopTest();
            String taken = 'PW_Error_Idn_Email_Taken';
            Assert.areEqual(
                new List<String>{ taken, taken, taken, taken, taken, 'PW_Error_Rate_Limited' },
                answers,
                'Five Email Taken answers a day, then Rate Limited'
            );
            List<PW_Rate_Limit_Bucket__c> buckets = [
                SELECT PW_Bucket_Digest__c
                FROM PW_Rate_Limit_Bucket__c
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(1, buckets.size(), 'One count for Ana');
            Assert.areEqual(
                PW_Digest.sha256Hex(PW_PortalIdentityEmailChangeService.changeLimitKey(self.Id)),
                buckets[0].PW_Bucket_Digest__c,
                'It holds a SHA-256 hex digest of her Contact Id, never an email address'
            );
            Assert.areEqual(
                6,
                [SELECT COUNT() FROM Contact WHERE Email LIKE 'volunteer%' AND Phone = '555-0300' WITH SYSTEM_MODE],
                'No other Contact changes'
            );
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Login_Challenge__c WITH SYSTEM_MODE], 'No change starts');
        }
    }

    @IsTest
    static void saveMyProfileRefusesEveryNewEmailOnceTheDaysLimitIsUsed() {
        System.runAs(runner()) {
            Contact self = ana();
            useMailbox();
            Test.startTest();
            for (Integer index = 0; index < PW_PortalIdentityEmailChangeService.CHANGES_PER_DAY; index++) {
                PW_PortalIdentityEmailChangeService.countRequest(self.Id);
            }
            String answer = saveAnswer(
                new PW_Identity(self.Id, PW_Identity.MODE_MAGIC_LINK, null),
                'nobody.has.this@example.net'
            );
            Test.stopTest();
            Assert.areEqual('PW_Error_Rate_Limited', answer, 'Past the limit a free email is refused like a taken one');
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Login_Challenge__c WITH SYSTEM_MODE],
                'No change starts and no email goes out'
            );
        }
    }

    // --- start ---------------------------------------------------------------------------------

    @IsTest
    static void startSavesOneChangeAtAwaitingCurrentAndEmailsTheCurrentAddress() {
        System.runAs(runner()) {
            Contact self = ana();
            Mailbox box = useMailbox();
            Test.startTest();
            new PW_PortalIdentityEmailChangeService()
                .start(new Contact(Id = self.Id, Email = OLD_EMAIL, PW_Preferred_Language__c = 'es'), NEW_EMAIL);
            Test.stopTest();
            PW_Login_Challenge__c change = changeOf(self.Id);
            Assert.areEqual('Awaiting Current', change.PW_Stage__c, 'The change waits for the current address');
            Assert.areEqual(NEW_EMAIL, change.PW_New_Email__c, 'The change names the new email');
            Assert.isFalse(change.PW_Consumed__c, 'The change is open');
            Assert.isNull(change.PW_Email_Digest__c, 'Sign-in never finds an email change by address');
            Assert.isTrue(
                change.PW_Expires_At__c > Datetime.now().addMinutes(29) &&
                    change.PW_Expires_At__c <= Datetime.now().addMinutes(30),
                'The key works for 30 minutes'
            );
            Assert.areEqual(OLD_EMAIL, emailOf(self.Id), 'The Contact keeps its email');
            Assert.areEqual(1, box.sent.size(), 'One email goes out');
            PW_TemplatedSendDto approve = box.sent[0];
            Assert.areEqual('PW_Address_Change_Approve', approve.templateKey, 'The approve email');
            Assert.areEqual(OLD_EMAIL, approve.emailAddress, 'It goes to the current address only');
            Assert.isNull(approve.contactId, 'It goes to the address, not to whatever the Contact holds later');
            Assert.areEqual(self.Id, approve.relatedRecordId, 'It is filed under the volunteer');
            Assert.areEqual('es', approve.language, 'It is written in her language');
            Assert.areEqual(NEW_EMAIL, approve.mergeValues.get('newEmail'), 'It names the new email');
            Assert.areEqual('30', approve.mergeValues.get('minutes'), 'It says how long the link works');
            String key = keyIn(approve.mergeValues.get('approveLink'));
            Assert.isTrue(PW_Digest.isUrlValue(key), 'The key is 32 random bytes');
            Assert.areEqual(PW_Digest.sha256Hex(key), change.PW_Link_Digest__c, 'Only the SHA-256 digest is stored');
        }
    }

    @IsTest
    static void startCancelsEveryEarlierChangeInOneSave() {
        System.runAs(runner()) {
            Contact self = ana();
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Integer index = 0; index < 200; index++) {
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Login_Challenge__c.PW_Contact__c => self.Id,
                        PW_Login_Challenge__c.PW_Email_Digest__c => null,
                        PW_Login_Challenge__c.PW_Purpose__c => 'Email Change',
                        PW_Login_Challenge__c.PW_Stage__c => 'Awaiting Current',
                        PW_Login_Challenge__c.PW_New_Email__c => 'old' +
                        index +
                        '@example.net',
                        PW_Login_Challenge__c.PW_Link_Digest__c => PW_Digest.sha256Hex('earlier' + index)
                    }
                );
            }
            PW_TestDataFactory.createLoginChallenges(rows);
            Mailbox box = useMailbox();
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            new PW_PortalIdentityEmailChangeService()
                .start(new Contact(Id = self.Id, Email = OLD_EMAIL, PW_Preferred_Language__c = 'fr'), NEW_EMAIL);
            Assert.areEqual(1, Limits.getQueries() - queries, 'One query finds the earlier changes');
            Assert.areEqual(1, Limits.getDmlStatements() - dml, 'One save cancels them and adds the new one');
            Test.stopTest();
            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM PW_Login_Challenge__c
                    WHERE PW_Contact__c = :self.Id AND PW_Consumed__c = TRUE AND PW_New_Email__c = NULL
                    WITH SYSTEM_MODE
                ],
                'Every earlier change is used, with its new email cleared'
            );
            Assert.areEqual(
                1,
                [
                    SELECT COUNT()
                    FROM PW_Login_Challenge__c
                    WHERE PW_Contact__c = :self.Id AND PW_Consumed__c = FALSE
                    WITH SYSTEM_MODE
                ],
                'Only the new change is open'
            );
            Assert.isNull(box.sent[0].language, 'A language Messaging cannot write goes in English');
        }
    }

    // --- confirmEmailChange: approve -------------------------------------------------------------

    @IsTest
    static void approveMovesToAwaitingNewWithANewKeyAndEmailsTheNewAddress() {
        System.runAs(runner()) {
            Contact self = ana();
            String approveKey = changeAt(self.Id, 'Awaiting Current');
            Mailbox box = useMailbox();
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            PW_EmailChangeAckDto answer = new PW_PortalIdentityEmailChangeService().confirmEmailChange(approveKey);
            Assert.isTrue(Limits.getQueries() - queries <= 5, 'Approving stays within 5 queries');
            Assert.isTrue(Limits.getDmlStatements() - dml <= 5, 'Approving stays within 5 saves');
            Test.stopTest();
            Assert.areEqual('myProfile.email.checkNew', answer.messageKey, 'The answer says to check the new email');
            PW_Login_Challenge__c change = changeOf(self.Id);
            Assert.areEqual('Awaiting New', change.PW_Stage__c, 'The change waits for the new address');
            Assert.areNotEqual(
                PW_Digest.sha256Hex(approveKey),
                change.PW_Link_Digest__c,
                'A new key replaces the first'
            );
            Assert.areEqual(OLD_EMAIL, emailOf(self.Id), 'The email does not change yet');
            Assert.areEqual(1, box.sent.size(), 'One email goes out');
            PW_TemplatedSendDto verify = box.sent[0];
            Assert.areEqual('PW_Address_Change_Verify', verify.templateKey, 'The verify email');
            Assert.areEqual(NEW_EMAIL, verify.emailAddress, 'It goes to the new address');
            Assert.isNull(verify.contactId, 'As a plain address: it is on no record yet');
            Assert.areEqual('es', verify.language, 'In her Preferred Language (RT-18)');
            Assert.areEqual(
                change.PW_Link_Digest__c,
                PW_Digest.sha256Hex(keyIn(verify.mergeValues.get('verifyLink'))),
                'Its link carries the new key'
            );
            Assert.areEqual(
                'PW_Error_Idn_Link_Expired',
                ((PW_Exception) refusalOf(approveKey)).getLabelKey(),
                'The approve key works once'
            );
        }
    }

    // --- confirmEmailChange: verify --------------------------------------------------------------

    @IsTest
    static void verifyChangesTheEmailEndsEverySessionAndTellsTheOldAddress() {
        System.runAs(runner()) {
            Contact self = ana();
            String verifyKey = changeAt(self.Id, 'Awaiting New');
            String laptop = sessionFor(self.Id);
            String phone = sessionFor(self.Id);
            Mailbox box = useMailbox();
            Test.startTest();
            PW_EmailChangeAckDto answer = new PW_PortalIdentityEmailChangeService().confirmEmailChange(verifyKey);
            Test.stopTest();
            Assert.areEqual('myProfile.email.changed', answer.messageKey, 'The answer says the email changed');
            Assert.areEqual(NEW_EMAIL, emailOf(self.Id), 'The Contact has the new email');
            PW_Login_Challenge__c change = changeOf(self.Id);
            Assert.areEqual('Done', change.PW_Stage__c, 'The change is done');
            Assert.isTrue(change.PW_Consumed__c, 'The key is used');
            Assert.isNull(change.PW_New_Email__c, 'The pending email is cleared');
            for (String sessionValue : new List<String>{ laptop, phone }) {
                try {
                    PW_IdentityResolver.resolve(sessionValue);
                    Assert.fail('Every session ends when the email changes (RT-02)');
                } catch (PW_Exception.NotAuthorizedException error) {
                    Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'The session is refused');
                }
            }
            Assert.areEqual(1, box.sent.size(), 'One email goes out');
            PW_TemplatedSendDto notice = box.sent[0];
            Assert.areEqual('PW_Address_Changed', notice.templateKey, 'The changed notice');
            Assert.areEqual(OLD_EMAIL, notice.emailAddress, 'It goes to the old address');
            Assert.areEqual('es', notice.language, 'In her Preferred Language');
            Assert.areEqual(NEW_EMAIL, notice.mergeValues.get('newEmail'), 'It names the new email');
            Assert.isFalse(notice.mergeValues.containsKey('minutes'), 'It carries no link');
        }
    }

    @IsTest
    static void verifyEnds200SessionsInOneSaveWithinBudget() {
        System.runAs(runner()) {
            Contact self = ana();
            String verifyKey = changeAt(self.Id, 'Awaiting New');
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Integer index = 0; index < 200; index++) {
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Portal_Session__c.PW_Contact__c => self.Id,
                        PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex('device' + index)
                    }
                );
            }
            PW_TestDataFactory.createPortalSessions(rows);
            useMailbox();
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            new PW_PortalIdentityEmailChangeService().confirmEmailChange(verifyKey);
            Assert.isTrue(Limits.getQueries() - queries <= 5, 'Verifying stays within 5 queries, the trigger included');
            Assert.isTrue(Limits.getDmlStatements() - dml <= 5, 'Verifying stays within 5 saves, the trigger included');
            Assert.isTrue(Limits.getCpuTime() - cpu <= 1500, 'Verifying stays within 1500 ms of CPU');
            Test.stopTest();
            Assert.areEqual(
                0,
                [
                    SELECT COUNT()
                    FROM PW_Portal_Session__c
                    WHERE PW_Contact__c = :self.Id AND PW_Revoked__c = FALSE
                    WITH SYSTEM_MODE
                ],
                'All 200 sessions end'
            );
        }
    }

    @IsTest
    static void verifyChecksTheNewEmailAgainAndClosesTheChangeWhenItIsTaken() {
        System.runAs(runner()) {
            Contact self = ana();
            String verifyKey = changeAt(self.Id, 'Awaiting New');
            String sessionValue = sessionFor(self.Id);
            other(NEW_EMAIL.toUpperCase());
            Mailbox box = useMailbox();
            Test.startTest();
            Exception error = refusalOf(verifyKey);
            Test.stopTest();
            Assert.areEqual(
                'PW_Error_Idn_Link_Expired',
                ((PW_Exception) error).getLabelKey(),
                'Same as any failed link'
            );
            Assert.areEqual(OLD_EMAIL, emailOf(self.Id), 'Ana keeps her email');
            Assert.areEqual(self.Id, PW_IdentityResolver.resolve(sessionValue).contactId, 'Her session still works');
            PW_Login_Challenge__c change = changeOf(self.Id);
            Assert.isTrue(change.PW_Consumed__c, 'The change is used');
            Assert.isNull(change.PW_New_Email__c, 'The pending email is cleared');
            Assert.areEqual(0, box.sent.size(), 'Nothing is sent');
        }
    }

    // --- refusals ------------------------------------------------------------------------------

    @IsTest
    static void everyFailedKeyGetsTheSameAnswerAndChangesNothing() {
        System.runAs(runner()) {
            Contact self = ana();
            String openKey = changeAt(self.Id, 'Awaiting Current');
            String signInKey = PW_Digest.randomUrlValue();
            PW_TestDataFactory.createLoginChallenges(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Login_Challenge__c.PW_Contact__c => self.Id,
                        PW_Login_Challenge__c.PW_Email_Digest__c => PW_Digest.sha256Hex(OLD_EMAIL),
                        PW_Login_Challenge__c.PW_Link_Digest__c => PW_Digest.sha256Hex(signInKey)
                    }
                }
            );
            useMailbox();
            Map<String, String> keys = new Map<String, String>{
                'unknown' => PW_Digest.randomUrlValue(),
                'sign-in key' => signInKey,
                'blank' => '',
                'null' => null,
                '65 characters' => openKey + openKey.left(22),
                '42 characters' => openKey.left(42),
                'not base64url' => openKey.left(42) + '+'
            };
            Test.startTest();
            Set<String> answers = new Set<String>();
            for (String name : keys.keySet()) {
                Exception error = refusalOf(keys.get(name));
                answers.add(((PW_Exception) error).getLabelKey() + ' / ' + error.getMessage());
            }
            Test.stopTest();
            String expected = 'PW_Error_Idn_Link_Expired / ' + refusalOf(PW_Digest.randomUrlValue()).getMessage();
            Assert.areEqual(new Set<String>{ expected }, answers, 'Every failure answers the same');
            Assert.areEqual(OLD_EMAIL, emailOf(self.Id), 'The email is unchanged');
            Assert.areEqual('Awaiting Current', changeOf(self.Id).PW_Stage__c, 'The open change is untouched');
            Assert.areEqual(
                1,
                [
                    SELECT COUNT()
                    FROM PW_Login_Challenge__c
                    WHERE PW_Purpose__c = 'Sign In' AND PW_Consumed__c = FALSE
                    WITH SYSTEM_MODE
                ],
                'The sign-in link still works for sign-in'
            );
        }
    }

    @IsTest
    static void aKeyStopsWorkingAfter30Minutes() {
        System.runAs(runner()) {
            Contact self = ana();
            String approveKey = changeAt(self.Id, 'Awaiting Current');
            useMailbox();
            PW_PortalIdentityEmailChangeService.nowOverride = Datetime.now().addMinutes(31);
            Test.startTest();
            Exception error = refusalOf(approveKey);
            Test.stopTest();
            Assert.areEqual('PW_Error_Idn_Link_Expired', ((PW_Exception) error).getLabelKey(), 'An old key is refused');
            Assert.areEqual('Awaiting Current', changeOf(self.Id).PW_Stage__c, 'The change was never approved');
            Assert.areEqual(OLD_EMAIL, emailOf(self.Id), 'The email is unchanged');
        }
    }

    @IsTest
    static void aNewChangeCancelsTheKeyOfTheOneBefore() {
        System.runAs(runner()) {
            Contact self = ana();
            String earlierKey = changeAt(self.Id, 'Awaiting Current');
            Mailbox box = useMailbox();
            Test.startTest();
            new PW_PortalIdentityEmailChangeService()
                .start(
                    new Contact(Id = self.Id, Email = OLD_EMAIL, PW_Preferred_Language__c = 'en_US'),
                    'ana.ruiz@example.com'
                );
            Exception error = refusalOf(earlierKey);
            Test.stopTest();
            Assert.areEqual(
                'PW_Error_Idn_Link_Expired',
                ((PW_Exception) error).getLabelKey(),
                'The earlier key is refused'
            );
            Assert.areEqual('ana.ruiz@example.com', box.sent[0].mergeValues.get('newEmail'), 'The new email names it');
        }
    }

    @IsTest
    static void confirmAttemptsAreLimitedPerNetwork() {
        System.runAs(runner()) {
            Test.startTest();
            for (Integer attempt = 0; attempt < PW_PortalIdentityEmailChangeService.CONFIRMS_PER_WINDOW; attempt++) {
                refusalOf(PW_Digest.randomUrlValue());
            }
            Exception error = refusalOf(PW_Digest.randomUrlValue());
            Test.stopTest();
            Assert.isInstanceOfType(error, PW_Exception.RateLimitedException.class, 'Too many tries are refused');
        }
    }

    // --- secrets and emails ----------------------------------------------------------------------

    @IsTest
    static void noRecordHoldsAKeyAndADoneChangeHoldsNoAddress() {
        System.runAs(runner()) {
            Contact self = ana();
            String approveKey = changeAt(self.Id, 'Awaiting Current');
            Mailbox box = useMailbox();
            Test.startTest();
            new PW_PortalIdentityEmailChangeService().confirmEmailChange(approveKey);
            Test.stopTest();
            String verifyKey = keyIn(box.sent[0].mergeValues.get('verifyLink'));
            new PW_PortalIdentityEmailChangeService().confirmEmailChange(verifyKey);
            String stored =
                JSON.serialize(
                    [
                        SELECT PW_Link_Digest__c, PW_Email_Digest__c, PW_Otp_Digest__c, PW_New_Email__c, PW_Stage__c
                        FROM PW_Login_Challenge__c
                        WITH SYSTEM_MODE
                    ]
                ) + JSON.serialize([SELECT PW_Bucket_Digest__c FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE]);
            Assert.isFalse(stored.contains(approveKey), 'No challenge or rate-limit row holds the approve key');
            Assert.isFalse(stored.contains(verifyKey), 'Or the verify key');
            Assert.isFalse(stored.containsIgnoreCase(NEW_EMAIL), 'A done change keeps no address');
            Assert.isFalse(stored.containsIgnoreCase(OLD_EMAIL), 'No row names the old address');
        }
    }

    @IsTest
    static void mailLogsAndSendsNothingWithoutAPortalAddress() {
        System.runAs(runner()) {
            Contact self = ana();
            Mailbox box = useMailbox();
            PW_MagicLinkService.portalUrlOverride = '';
            Test.startTest();
            new PW_PortalIdentityEmailChangeService()
                .start(new Contact(Id = self.Id, Email = OLD_EMAIL, PW_Preferred_Language__c = 'en_US'), NEW_EMAIL);
            Test.stopTest();
            Test.getEventBus().deliver();
            Assert.areEqual(0, box.sent.size(), 'A link with no portal address is not sent');
            List<PW_Error_Log__c> logs = [SELECT PW_Message__c, PW_Severity__c FROM PW_Error_Log__c WITH SYSTEM_MODE];
            Assert.areEqual(1, logs.size(), 'The missing address is logged once');
            Assert.areEqual('ERROR', logs[0].PW_Severity__c, 'As an error');
            Assert.isFalse(logs[0].PW_Message__c.containsIgnoreCase('example'), 'The log names no address');
        }
    }

    @IsTest
    static void mailLogsARefusedSendWithoutAnAddressOrKey() {
        System.runAs(runner()) {
            Contact self = ana();
            Mailbox box = useMailbox();
            box.refusal = 'PW_Error_Validation';
            Test.startTest();
            new PW_PortalIdentityEmailChangeService()
                .start(new Contact(Id = self.Id, Email = OLD_EMAIL, PW_Preferred_Language__c = 'en_US'), NEW_EMAIL);
            Test.stopTest();
            Test.getEventBus().deliver();
            List<PW_Error_Log__c> logs = [SELECT PW_Message__c, PW_Severity__c FROM PW_Error_Log__c WITH SYSTEM_MODE];
            Assert.areEqual(1, logs.size(), 'The refused send is logged');
            Assert.areEqual('WARNING', logs[0].PW_Severity__c, 'As a warning');
            Assert.isTrue(logs[0].PW_Message__c.contains('PW_Error_Validation'), 'With the reason');
            Assert.isFalse(logs[0].PW_Message__c.containsIgnoreCase('example'), 'And no address');
            String key = keyIn(box.sent[0].mergeValues.get('approveLink'));
            Assert.isFalse(logs[0].PW_Message__c.contains(key), 'And no key');
        }
    }

    @IsTest
    static void noEmailGoesToABlankAddress() {
        System.runAs(runner()) {
            Contact self = ana();
            Mailbox box = useMailbox();
            Test.startTest();
            new PW_PortalIdentityEmailChangeService()
                .start(new Contact(Id = self.Id, Email = null, PW_Preferred_Language__c = 'en_US'), NEW_EMAIL);
            Test.stopTest();
            Assert.areEqual(0, box.sent.size(), 'There is no current address to ask');
            Assert.areEqual('Awaiting Current', changeOf(self.Id).PW_Stage__c, 'So the change can never be approved');
        }
    }

    /**
     * Stands in for Messaging: keeps each templated send and can refuse them.
     */
    private class Mailbox implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();
        String refusal;

        /**
         * Keeps the sends. The service hands over one email per call.
         * @param sends the sends
         * @return one result, refused with the refusal when one is set
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            PW_RecordResultDto result = new PW_RecordResultDto();
            result.success = refusal == null;
            result.errorKey = refusal;
            return new List<PW_RecordResultDto>{ result };
        }

        /**
         * Not used here.
         * @param asOf unused
         * @return never returns
         */
        public Integer releaseHeldSends(Datetime asOf) {
            throw new PW_Exception('Not used by these tests');
        }
    }
}
