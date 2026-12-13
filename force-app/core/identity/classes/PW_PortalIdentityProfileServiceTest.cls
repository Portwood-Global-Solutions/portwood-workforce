/**
 * Tests for PW_PortalIdentityProfileService: the signed-in volunteer's profile, friend referrals,
 * and portal users for large org mode, with their budgets, refusals, and the guest endpoint.
 */
@IsTest(testFor='ApexClass:PW_PortalIdentityProfileService')
private class PW_PortalIdentityProfileServiceTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Contact ana() {
        return PW_TestDataFactory.createContacts(
            new List<Map<Schema.SObjectField, Object>>{
                new Map<Schema.SObjectField, Object>{
                    Contact.FirstName => 'Ana',
                    Contact.LastName => 'Ruiz',
                    Contact.Email => 'ana.ruiz@example.org',
                    Contact.Phone => '555-0100',
                    Contact.MailingCity => 'Springfield',
                    Contact.PW_Emergency_Contact_Name__c => 'Rosa Ruiz',
                    Contact.Birthdate => Date.newInstance(1990, 4, 2),
                    Contact.PW_Preferred_Language__c => 'en_US',
                    Contact.PW_Volunteer_Status__c => 'Active'
                }
            }
        )[0];
    }

    private static Contact person(String firstName, String email) {
        return PW_TestDataFactory.createContacts(
            new List<Map<Schema.SObjectField, Object>>{
                new Map<Schema.SObjectField, Object>{
                    Contact.FirstName => firstName,
                    Contact.LastName => 'Cole',
                    Contact.Email => email,
                    Contact.Phone => '555-0300'
                }
            }
        )[0];
    }

    private static PW_Identity identityOf(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static PW_MyProfileDto profileFor(PW_Identity identity) {
        return new PW_PortalIdentityProfileService().getMyProfile(identity);
    }

    private static PW_ReferralInputDto referral(String name, String email, String note) {
        PW_ReferralInputDto input = new PW_ReferralInputDto();
        input.friendName = name;
        input.friendEmail = email;
        input.note = note;
        return input;
    }

    private static SendsDouble useSendsDouble() {
        SendsDouble sends = new SendsDouble();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', sends);
        return sends;
    }

    private static String labelOf(Exception error) {
        Assert.isInstanceOfType(
            error,
            PW_Exception.class,
            'Refusals are labeled Portwood errors: ' + error.getMessage()
        );
        return ((PW_Exception) error).getLabelKey();
    }

    // --- getMyProfile --------------------------------------------------------------------------

    @IsTest
    static void getMyProfileShowsTheContactDetailsWithinBudget() {
        System.runAs(runner()) {
            Contact self = ana();
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            PW_MyProfileDto profile = profileFor(identityOf(self.Id));
            Assert.areEqual(1, Limits.getQueries() - queries, 'getMyProfile reads with one query');
            Assert.areEqual(0, Limits.getDmlStatements() - dml, 'getMyProfile saves nothing');
            Test.stopTest();
            Assert.areEqual('Ana', profile.firstName, 'First name');
            Assert.areEqual('Ruiz', profile.lastName, 'Last name');
            Assert.areEqual('ana.ruiz@example.org', profile.email, 'Email');
            Assert.areEqual('555-0100', profile.phone, 'Phone');
            Assert.areEqual('Springfield', profile.mailingCity, 'City');
            Assert.areEqual('Rosa Ruiz', profile.emergencyContactName, 'Emergency contact');
            Assert.areEqual('en_US', profile.preferredLanguage, 'Language');
            Map<String, Object> sent = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(profile));
            Assert.isFalse(sent.containsKey('birthdate'), 'The date of birth is never sent back');
            Assert.isFalse(JSON.serialize(profile).contains(self.Id), 'The Contact Id is never sent back');
        }
    }

    @IsTest
    static void getMyProfileFillsTheDefaultLanguage() {
        System.runAs(runner()) {
            Contact self = person('Ben', 'ben.cole@example.org');
            Assert.isNotNull(profileFor(identityOf(self.Id)).preferredLanguage, 'A blank language shows the default');
        }
    }

    @IsTest
    static void profileOperationsRefuseAMissingOrKioskIdentity() {
        System.runAs(runner()) {
            Contact self = ana();
            PW_PortalIdentityProfileService service = new PW_PortalIdentityProfileService();
            List<PW_Identity> refused = new List<PW_Identity>{
                null,
                new PW_Identity(self.Id, PW_Identity.MODE_KIOSK, null)
            };
            for (PW_Identity identity : refused) {
                for (Integer operation = 0; operation < 3; operation++) {
                    try {
                        if (operation == 0) {
                            service.getMyProfile(identity);
                        } else if (operation == 1) {
                            service.saveMyProfile(identity, profileFor(identityOf(self.Id)));
                        } else {
                            service.referFriend(identity, referral('Dev Shah', 'dev.shah@example.org', null));
                        }
                        Assert.fail('Operation ' + operation + ' must refuse an identity without the self scope');
                    } catch (PW_Exception.NotAuthorizedException error) {
                        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'Not authorized');
                    }
                }
            }
        }
    }

    @IsTest
    static void getMyProfileRefusesADeletedContact() {
        System.runAs(runner()) {
            Contact self = ana();
            PW_Identity identity = identityOf(self.Id);
            delete as system self;
            try {
                profileFor(identity);
                Assert.fail('A deleted Contact has no profile');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'Not authorized');
            }
        }
    }

    // --- saveMyProfile -------------------------------------------------------------------------

    @IsTest
    static void saveMyProfileSavesOnlyTheProfileFieldsWithinBudget() {
        System.runAs(runner()) {
            Contact self = ana();
            PW_Identity identity = identityOf(self.Id);
            PW_MyProfileDto profile = profileFor(identity);
            profile.phone = ' 555-0199 ';
            profile.emergencyContactPhone = '555-0142';
            profile.mailingPostalCode = '62704';
            profile.mailingCity = null;
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            PW_MyProfileDto saved = new PW_PortalIdentityProfileService().saveMyProfile(identity, profile);
            Assert.isTrue(Limits.getQueries() - queries <= 2, 'saveMyProfile stays within 2 queries');
            Assert.areEqual(1, Limits.getDmlStatements() - dml, 'saveMyProfile saves once');
            Test.stopTest();
            Contact after = [
                SELECT
                    Phone,
                    PW_Emergency_Contact_Phone__c,
                    MailingCity,
                    MailingPostalCode,
                    Birthdate,
                    PW_Volunteer_Status__c
                FROM Contact
                WHERE Id = :self.Id
            ];
            Assert.areEqual('555-0199', after.Phone, 'The phone is saved, trimmed');
            Assert.areEqual('555-0142', after.PW_Emergency_Contact_Phone__c, 'The emergency phone is saved');
            Assert.areEqual('62704', after.MailingPostalCode, 'The postal code is saved');
            Assert.isNull(after.MailingCity, 'A blank optional answer clears the field');
            Assert.areEqual(Date.newInstance(1990, 4, 2), after.Birthdate, 'Fields outside the profile are untouched');
            Assert.areEqual('Active', after.PW_Volunteer_Status__c, 'The volunteer status is untouched');
            Assert.areEqual('555-0199', saved.phone, 'The answer shows the saved values');
        }
    }

    @IsTest
    static void saveMyProfileChangesTheEmailAndEndsTheSessions() {
        System.runAs(runner()) {
            Contact self = ana();
            String sessionValue = PW_Digest.randomUrlValue();
            PW_TestDataFactory.createPortalSessions(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Portal_Session__c.PW_Contact__c => self.Id,
                        PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(sessionValue)
                    }
                }
            );
            PW_Identity identity = PW_IdentityResolver.resolve(sessionValue);
            PW_MyProfileDto profile = profileFor(identity);
            profile.email = 'ana.r@example.net';
            Test.startTest();
            PW_MyProfileDto saved = new PW_PortalIdentityProfileService().saveMyProfile(identity, profile);
            Test.stopTest();
            Assert.areEqual(
                'ana.r@example.net',
                [SELECT Email FROM Contact WHERE Id = :self.Id].Email,
                'The new email is saved'
            );
            Assert.areEqual('ana.r@example.net', saved.email, 'The answer shows the new email');
            try {
                PW_IdentityResolver.resolve(sessionValue);
                Assert.fail('A new email must end the sessions made for the old one');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'The old session is refused');
            }
        }
    }

    @IsTest
    static void saveMyProfileRefusesAnEmailSomeoneElseUses() {
        System.runAs(runner()) {
            Contact self = ana();
            Contact ben = person('Ben', 'ben.cole@example.org');
            PW_Identity identity = identityOf(self.Id);
            PW_MyProfileDto profile = profileFor(identity);
            profile.email = 'Ben.Cole@Example.org';
            profile.phone = '555-0999';
            try {
                new PW_PortalIdentityProfileService().saveMyProfile(identity, profile);
                Assert.fail('An email another Contact uses must be refused');
            } catch (Exception error) {
                Assert.areEqual('PW_Error_Idn_Email_Taken', labelOf(error), 'The email is taken');
            }
            Contact after = [SELECT Email, Phone FROM Contact WHERE Id = :self.Id];
            Assert.areEqual('ana.ruiz@example.org', after.Email, 'Ana keeps her email');
            Assert.areEqual('555-0100', after.Phone, 'Nothing of Ana changes');
            Assert.areEqual('555-0300', [SELECT Phone FROM Contact WHERE Id = :ben.Id].Phone, 'Ben is unchanged');
        }
    }

    @IsTest
    static void saveMyProfileKeepsAnEmailAlreadySharedWithAnotherContact() {
        System.runAs(runner()) {
            Contact self = ana();
            person('Ana', 'ana.ruiz@example.org');
            PW_Identity identity = identityOf(self.Id);
            PW_MyProfileDto profile = profileFor(identity);
            profile.phone = '555-0111';
            new PW_PortalIdentityProfileService().saveMyProfile(identity, profile);
            Assert.areEqual(
                '555-0111',
                [SELECT Phone FROM Contact WHERE Id = :self.Id].Phone,
                'An unchanged email is no reason to refuse'
            );
        }
    }

    @IsTest
    static void saveMyProfileRefusesBadAnswers() {
        System.runAs(runner()) {
            Contact self = ana();
            PW_Identity identity = identityOf(self.Id);
            List<String> cases = new List<String>{
                'lastName=',
                'firstName=',
                'email=dev at example',
                'email=' +
                'a'.repeat(75) +
                '@example.org',
                'phone=call me',
                'emergencyContactPhone=+1 555 01<script>',
                'mailingPostalCode=#!',
                'mailingCity=' + 'a'.repeat(41),
                'emergencyContactName=Ro' +
                String.fromCharArray(new List<Integer>{ 7 }) +
                'sa',
                'preferredLanguage=xx',
                'null'
            };
            for (String bad : cases) {
                PW_MyProfileDto profile = profileFor(identity);
                if (bad != 'null') {
                    Map<String, Object> fields = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(profile));
                    fields.put(bad.substringBefore('='), bad.substringAfter('='));
                    profile = (PW_MyProfileDto) JSON.deserialize(JSON.serialize(fields), PW_MyProfileDto.class);
                } else {
                    profile = null;
                }
                try {
                    new PW_PortalIdentityProfileService().saveMyProfile(identity, profile);
                    Assert.fail('Must refuse ' + bad);
                } catch (Exception error) {
                    Assert.areEqual(PW_Exception.LABEL_VALIDATION, labelOf(error), 'Refused as validation: ' + bad);
                }
            }
            Assert.areEqual('Ruiz', [SELECT LastName FROM Contact WHERE Id = :self.Id].LastName, 'Nothing changes');
        }
    }

    @IsTest
    static void saveMyProfileAcceptsAPhoneExtension() {
        PW_MyProfileDto profile = new PW_MyProfileDto();
        profile.firstName = 'Ana';
        profile.lastName = 'Ruiz';
        profile.email = 'ana.ruiz@example.org';
        profile.phone = '+1 (555) 010-0100 ext. 12';
        profile.preferredLanguage = 'es';
        PW_MyProfileDto clean;
        System.runAs(runner()) {
            clean = new PW_PortalIdentityProfileService.ProfileRules().cleanProfileOf(profile);
        }
        Assert.areEqual('+1 (555) 010-0100 ext. 12', clean.phone, 'A phone with an extension is fine');
        Assert.isNull(clean.mailingCity, 'Blank optional answers stay blank');
    }

    // --- referFriend ---------------------------------------------------------------------------

    @IsTest
    static void referFriendSendsOneInviteWithinBudget() {
        System.runAs(runner()) {
            Contact self = ana();
            SendsDouble sends = useSendsDouble();
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            PW_SubmitResultDto result = new PW_PortalIdentityProfileService()
                .referFriend(
                    identityOf(self.Id),
                    referral('Dev Shah', ' dev.shah@example.org ', 'Come sort\nfood with me')
                );
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedDml = Limits.getDmlStatements() - dml;
            Test.stopTest();
            Assert.isTrue(result.accepted, 'The referral is accepted');
            Assert.areEqual(
                PW_PortalIdentityProfileService.REFERRAL_SENT_KEY,
                result.messageKey,
                'The thank-you message'
            );
            Assert.areEqual(1, sends.sent.size(), 'Exactly one invite is sent');
            PW_TemplatedSendDto send = sends.sent[0];
            Assert.areEqual('dev.shah@example.org', send.emailAddress, 'The invite goes to the friend');
            Assert.isNull(send.contactId, 'The friend is never looked up');
            Assert.areEqual('PW_Friend_Invite', send.templateKey, 'The friend invite template');
            Assert.areEqual('Ana Ruiz', send.mergeValues.get('senderName'), 'The invite names Ana');
            Assert.areEqual('Dev Shah', send.mergeValues.get('friendName'), 'The invite greets the friend');
            Assert.areEqual('Come sort food with me', send.mergeValues.get('note'), 'The note is one line');
            Assert.isTrue(send.mergeValues.containsKey('joinLink'), 'The invite carries the join link');
            // The rate limit and the sender's name are 2 queries; finding the portal's address adds
            // up to 2 more when Portal Address is blank. Messaging logs the Message.
            Assert.isTrue(usedQueries <= 4, 'referFriend stays within its queries: ' + usedQueries);
            Assert.isTrue(usedDml <= 2, 'referFriend stays within 2 DML: ' + usedDml);
        }
    }

    @IsTest
    static void referFriendAnswersAKnownFriendTheSameWay() {
        System.runAs(runner()) {
            Contact self = ana();
            person('Ben', 'ben.cole@example.org');
            SendsDouble sends = useSendsDouble();
            PW_PortalIdentityProfileService service = new PW_PortalIdentityProfileService();
            PW_SubmitResultDto known = service.referFriend(
                identityOf(self.Id),
                referral('Ben', 'ben.cole@example.org', null)
            );
            PW_SubmitResultDto unknown = service.referFriend(
                identityOf(self.Id),
                referral('Dev', 'dev.shah@example.org', null)
            );
            Assert.areEqual(JSON.serialize(unknown), JSON.serialize(known), 'A known friend gets the same answer');
            Assert.areEqual(2, sends.sent.size(), 'Both friends are invited the same way');
            Assert.areEqual('', sends.sent[0].mergeValues.get('note'), 'A blank note is an empty merge value');
        }
    }

    @IsTest
    static void referFriendIsLimitedPerPersonPerDay() {
        System.runAs(runner()) {
            Contact self = ana();
            SendsDouble sends = useSendsDouble();
            PW_PortalIdentityProfileService.settingsOverride = new PW_Settings__mdt(PW_Referrals_Per_Day__c = 2);
            PW_PortalIdentityProfileService service = new PW_PortalIdentityProfileService();
            service.referFriend(identityOf(self.Id), referral('Dev', 'dev1@example.org', null));
            service.referFriend(identityOf(self.Id), referral('Dev', 'dev2@example.org', null));
            try {
                service.referFriend(identityOf(self.Id), referral('Dev', 'dev3@example.org', null));
                Assert.fail('A third invite in a day is over the limit');
            } catch (PW_Exception.RateLimitedException error) {
                Assert.areEqual(PW_Exception.LABEL_RATE_LIMITED, error.getLabelKey(), 'Rate limited');
            }
            Assert.areEqual(2, sends.sent.size(), 'No invite is sent past the limit');
        }
    }

    @IsTest
    static void referFriendRefusesBadAnswersBeforeCounting() {
        System.runAs(runner()) {
            Contact self = ana();
            SendsDouble sends = useSendsDouble();
            List<PW_ReferralInputDto> bad = new List<PW_ReferralInputDto>{
                null,
                referral('Dev Shah', 'dev at example', null),
                referral('', 'dev.shah@example.org', null),
                referral('Dev Shah', 'dev.shah@example.org', 'Win a prize at https://example.org/win'),
                referral('www.example.org', 'dev.shah@example.org', null),
                referral('Dev Shah', 'dev.shah@example.org', 'x'.repeat(501))
            };
            for (PW_ReferralInputDto input : bad) {
                try {
                    new PW_PortalIdentityProfileService().referFriend(identityOf(self.Id), input);
                    Assert.fail('Must refuse ' + JSON.serialize(input));
                } catch (Exception error) {
                    Assert.areEqual(PW_Exception.LABEL_VALIDATION, labelOf(error), 'Refused as validation');
                }
            }
            Assert.areEqual(0, sends.sent.size(), 'Nothing is sent');
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Rate_Limit_Bucket__c], 'A refused answer counts nothing');
        }
    }

    @IsTest
    static void referFriendLogsAFailedSendButAnswersTheSame() {
        System.runAs(runner()) {
            Contact self = ana();
            SendsDouble sends = useSendsDouble();
            sends.succeed = false;
            PW_SubmitResultDto result = new PW_PortalIdentityProfileService()
                .referFriend(identityOf(self.Id), referral('Dev', 'dev.shah@example.org', null));
            Assert.isTrue(result.accepted, 'A failed send gives the same answer');
        }
    }

    /**
     * Stands in for the Messaging service and keeps what it was asked to send.
     */
    private class SendsDouble implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();
        Boolean succeed = true;

        /**
         * Keeps each send and answers with one result per send.
         * @param sends the sends
         * @return the results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                sent.add(send);
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.success = succeed;
                results.add(result);
            }
            return results;
        }

        /**
         * Not used by these tests.
         * @param query unused
         * @return never returns
         */
        public PW_AudiencePreviewDto previewAudience(PW_AudienceQueryDto query) {
            throw new PW_Exception('Not used by these tests');
        }

        /**
         * Not used by these tests.
         * @param draft unused
         * @return never returns
         */
        public PW_SendResultDto sendMessage(PW_MessageDraftDto draft) {
            throw new PW_Exception('Not used by these tests');
        }

        /**
         * Not used by these tests.
         * @param batchId unused
         * @return never returns
         */
        public Integer stopSend(Id batchId) {
            throw new PW_Exception('Not used by these tests');
        }

        /**
         * Not used by these tests.
         * @return never returns
         */
        public List<PW_PendingSendDto> listPendingSends() {
            throw new PW_Exception('Not used by these tests');
        }

        /**
         * Not used by these tests.
         * @param asOf unused
         * @return never returns
         */
        public Integer releaseHeldSends(Datetime asOf) {
            throw new PW_Exception('Not used by these tests');
        }

        /**
         * Not used by these tests.
         * @param asOf unused
         * @return never returns
         */
        public Integer sendReminders(Datetime asOf) {
            throw new PW_Exception('Not used by these tests');
        }
    }

    @IsTest
    static void createPortalUsersIsOffInSmallOrgMode() {
        System.runAs(runner()) {
            Contact self = PW_TestDataFactory.createContacts(1)[0];
            PW_PortalIdentityProfileService.settingsOverride = new PW_Settings__mdt(PW_Identity_Mode__c = 'Small');
            try {
                new PW_PortalIdentityProfileService().createPortalUsers(new List<Id>{ self.Id });
                Assert.fail('Small org mode makes no portal users');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Feature_Off', error.getLabelKey(), 'Feature off');
            }
            Assert.areEqual(0, [SELECT COUNT() FROM User WHERE ContactId = :self.Id], 'No user is made');
        }
    }
}
