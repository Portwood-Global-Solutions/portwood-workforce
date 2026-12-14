/**
 * Tests PW_PortalIdentitySignInSystem: the guest-safe reads behind sign-in, each limited to one
 * Contact, one session digest, or one email digest.
 */
@IsTest(testFor='ApexClass:PW_PortalIdentitySignInSystem')
private class PW_PortalIdentitySignInSystemTest {
    private static String digestOf(String value) {
        return PW_Digest.sha256Hex(value);
    }

    private static PW_Portal_Session__c session(Contact person, String sessionDigest, Map<SObjectField, Object> extra) {
        Map<SObjectField, Object> row = new Map<SObjectField, Object>{
            PW_Portal_Session__c.PW_Contact__c => person.Id,
            PW_Portal_Session__c.PW_Issued_Contact_Id__c => person.Id,
            PW_Portal_Session__c.PW_Email_Digest__c => digestOf(PW_Digest.normalizeEmail(person.Email)),
            PW_Portal_Session__c.PW_Session_Digest__c => sessionDigest,
            PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addDays(30),
            PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_MAGIC_LINK,
            PW_Portal_Session__c.PW_Revoked__c => false
        };
        row.putAll(extra);
        return PW_TestDataFactory.createPortalSessions(new List<Map<SObjectField, Object>>{ row })[0];
    }

    private static void challenge(String emailDigest, Map<SObjectField, Object> extra) {
        Map<SObjectField, Object> row = new Map<SObjectField, Object>{
            PW_Login_Challenge__c.PW_Email_Digest__c => emailDigest,
            PW_Login_Challenge__c.PW_Otp_Digest__c => digestOf('code'),
            PW_Login_Challenge__c.PW_Link_Digest__c => digestOf(PW_Digest.randomUrlValue()),
            PW_Login_Challenge__c.PW_Expires_At__c => Datetime.now().addMinutes(15),
            PW_Login_Challenge__c.PW_Attempts__c => 0,
            PW_Login_Challenge__c.PW_Consumed__c => false
        };
        row.putAll(extra);
        PW_TestDataFactory.createLoginChallenges(new List<Map<SObjectField, Object>>{ row });
    }

    @IsTest
    static void readsTheOwnerOfASessionAndTheSignedInVolunteer() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Contact lee = PW_TestDataFactory.contact().put('FirstName', 'Lee').put('PW_Is_Lead__c', true).insertOne();
            PW_TestDataFactoryPeople.volunteerGroup().withLeader(lee.Id).insertOne();
            String sessionDigest = digestOf(PW_Digest.randomUrlValue());
            session(lee, sessionDigest, new Map<SObjectField, Object>());

            Contact owner = PW_PortalIdentitySignInSystem.sessionOwner(sessionDigest);
            Assert.areEqual(lee.Id, owner.Id, 'The session belongs to Lee');
            Assert.areEqual('Lee', owner.FirstName, 'First name is read');
            Assert.areEqual(1, owner.PW_Led_Groups__r.size(), 'Groups Lee leads are read');
            Assert.isNull(
                PW_PortalIdentitySignInSystem.sessionOwner(digestOf('forged')),
                'No owner for a forged digest'
            );

            Contact me = PW_PortalIdentitySignInSystem.portalContact(lee.Id);
            Assert.areEqual(lee.Email, me.Email, 'The signed-in volunteer is read');
            Assert.isTrue(me.PW_Is_Lead__c, 'With the lead flag');
            Assert.isNull(PW_PortalIdentitySignInSystem.portalContact(null), 'No Contact for no Id');
        }
    }

    @IsTest
    static void listsOnlyLiveSessionsAndFindsAnyById() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Contact ana = PW_TestDataFactory.contact().insertOne();
            PW_Portal_Session__c live = session(ana, digestOf('a'), new Map<SObjectField, Object>());
            PW_Portal_Session__c revoked = session(
                ana,
                digestOf('b'),
                new Map<SObjectField, Object>{ PW_Portal_Session__c.PW_Revoked__c => true }
            );
            session(
                ana,
                digestOf('c'),
                new Map<SObjectField, Object>{ PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addDays(-1) }
            );

            List<PW_Portal_Session__c> listed = PW_PortalIdentitySignInSystem.liveSessions(ana.Id);
            Assert.areEqual(1, listed.size(), 'Only the live session');
            Assert.areEqual(live.Id, listed[0].Id, 'The live session');
            Assert.areEqual(ana.Id, PW_PortalIdentitySignInSystem.sessionById(revoked.Id).PW_Contact__c, 'Found by Id');
            delete as system revoked;
            Assert.isNull(PW_PortalIdentitySignInSystem.sessionById(revoked.Id), 'A deleted session is not found');
        }
    }

    @IsTest
    static void tellsWhetherTheNewestChallengeIsClosed() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            String none = digestOf('none@example.org');
            String open = digestOf('open@example.org');
            String used = digestOf('used@example.org');
            String locked = digestOf('locked@example.org');
            String expired = digestOf('expired@example.org');
            challenge(open, new Map<SObjectField, Object>());
            challenge(used, new Map<SObjectField, Object>{ PW_Login_Challenge__c.PW_Consumed__c => true });
            challenge(
                locked,
                new Map<SObjectField, Object>{
                    PW_Login_Challenge__c.PW_Attempts__c => PW_MagicLinkService.MAX_CODE_ATTEMPTS
                }
            );
            challenge(
                expired,
                new Map<SObjectField, Object>{ PW_Login_Challenge__c.PW_Expires_At__c => Datetime.now().addMinutes(-1) }
            );

            Assert.isFalse(PW_PortalIdentitySignInSystem.newestChallengeIsClosed(none), 'No challenge is not closed');
            Assert.isFalse(PW_PortalIdentitySignInSystem.newestChallengeIsClosed(open), 'An open challenge');
            Assert.isTrue(PW_PortalIdentitySignInSystem.newestChallengeIsClosed(used), 'A used challenge');
            Assert.isTrue(PW_PortalIdentitySignInSystem.newestChallengeIsClosed(locked), 'A locked challenge');
            Assert.isTrue(PW_PortalIdentitySignInSystem.newestChallengeIsClosed(expired), 'An expired challenge');
        }
    }
}
