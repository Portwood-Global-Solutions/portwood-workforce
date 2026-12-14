/**
 * Tests for PW_PortalIdentityEmailChangeSystem: the system-mode reads and saves behind a portal
 * email change, and that each read finds only what it names.
 */
@IsTest(testFor='ApexClass:PW_PortalIdentityEmailChangeSystem')
private class PW_PortalIdentityEmailChangeSystemTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static List<Contact> people(List<String> emails) {
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (String email : emails) {
            rows.add(new Map<Schema.SObjectField, Object>{ Contact.Email => email });
        }
        return PW_TestDataFactory.createContacts(rows);
    }

    private static Map<Schema.SObjectField, Object> change(Id contactId, String digest) {
        return new Map<Schema.SObjectField, Object>{
            PW_Login_Challenge__c.PW_Contact__c => contactId,
            PW_Login_Challenge__c.PW_Email_Digest__c => null,
            PW_Login_Challenge__c.PW_Purpose__c => 'Email Change',
            PW_Login_Challenge__c.PW_Stage__c => 'Awaiting Current',
            PW_Login_Challenge__c.PW_New_Email__c => 'new@example.net',
            PW_Login_Challenge__c.PW_Link_Digest__c => digest,
            PW_Login_Challenge__c.PW_Expires_At__c => Datetime.now().addMinutes(30)
        };
    }

    @IsTest
    static void openChangesForFindsOnlyTheContactsOpenEmailChanges() {
        System.runAs(runner()) {
            List<Contact> pair = people(new List<String>{ 'ana@example.org', 'ben@example.org' });
            Map<Schema.SObjectField, Object> used = change(pair[0].Id, PW_Digest.sha256Hex('used'));
            used.put(PW_Login_Challenge__c.PW_Consumed__c, true);
            Map<Schema.SObjectField, Object> signIn = change(pair[0].Id, PW_Digest.sha256Hex('sign-in'));
            signIn.put(PW_Login_Challenge__c.PW_Purpose__c, 'Sign In');
            Map<Schema.SObjectField, Object> expired = change(pair[0].Id, PW_Digest.sha256Hex('expired'));
            expired.put(PW_Login_Challenge__c.PW_Expires_At__c, Datetime.now().addMinutes(-1));
            List<PW_Login_Challenge__c> saved = PW_TestDataFactory.createLoginChallenges(
                new List<Map<Schema.SObjectField, Object>>{
                    change(pair[0].Id, PW_Digest.sha256Hex('open')),
                    expired,
                    used,
                    signIn,
                    change(pair[1].Id, PW_Digest.sha256Hex('ben'))
                }
            );
            Set<Id> found = new Map<Id, PW_Login_Challenge__c>(
                    PW_PortalIdentityEmailChangeSystem.openChangesFor(pair[0].Id)
                )
                .keySet();
            Assert.areEqual(
                new Set<Id>{ saved[0].Id, saved[1].Id },
                found,
                'Open email changes of this Contact, expired or not; never used ones, sign-ins, or anyone else\'s'
            );
        }
    }

    @IsTest
    static void openChangesByDigestFindsOnlyALiveEmailChange() {
        System.runAs(runner()) {
            Contact ana = people(new List<String>{ 'ana@example.org' })[0];
            Map<Schema.SObjectField, Object> expired = change(ana.Id, PW_Digest.sha256Hex('expired'));
            expired.put(PW_Login_Challenge__c.PW_Expires_At__c, Datetime.now().addMinutes(-1));
            Map<Schema.SObjectField, Object> used = change(ana.Id, PW_Digest.sha256Hex('used'));
            used.put(PW_Login_Challenge__c.PW_Consumed__c, true);
            Map<Schema.SObjectField, Object> signIn = change(ana.Id, PW_Digest.sha256Hex('sign-in'));
            signIn.put(PW_Login_Challenge__c.PW_Purpose__c, 'Sign In');
            PW_TestDataFactory.createLoginChallenges(
                new List<Map<Schema.SObjectField, Object>>{
                    change(ana.Id, PW_Digest.sha256Hex('open')),
                    expired,
                    used,
                    signIn
                }
            );
            Datetime now = Datetime.now();
            List<PW_Login_Challenge__c> open = PW_PortalIdentityEmailChangeSystem.openChangesByDigest(
                PW_Digest.sha256Hex('open'),
                now
            );
            Assert.areEqual(1, open.size(), 'The live change is found');
            Assert.areEqual('ana@example.org', open[0].PW_Contact__r.Email, 'With the current address');
            for (String other : new List<String>{ 'expired', 'used', 'sign-in', 'unknown' }) {
                Assert.areEqual(
                    0,
                    PW_PortalIdentityEmailChangeSystem.openChangesByDigest(PW_Digest.sha256Hex(other), now).size(),
                    'A ' + other + ' key finds nothing'
                );
            }
            Assert.areEqual(
                0,
                PW_PortalIdentityEmailChangeSystem.openChangesByDigest(PW_Digest.sha256Hex('open'), now.addMinutes(31))
                    .size(),
                'A key 31 minutes old finds nothing'
            );
        }
    }

    @IsTest
    static void usedByAnotherIgnoresTheContactItself() {
        System.runAs(runner()) {
            List<Contact> pair = people(new List<String>{ 'ana@example.org', 'ben@example.org' });
            Assert.isTrue(
                PW_PortalIdentityEmailChangeSystem.usedByAnother(pair[0].Id, 'ben@example.org'),
                'Ben has it'
            );
            Assert.isFalse(
                PW_PortalIdentityEmailChangeSystem.usedByAnother(pair[0].Id, 'ana@example.org'),
                'Ana is not another'
            );
            Assert.isFalse(
                PW_PortalIdentityEmailChangeSystem.usedByAnother(pair[0].Id, 'new@example.net'),
                'Nobody has it'
            );
        }
    }

    @IsTest
    static void saveChangesAndChangeEmailWriteInSystemMode() {
        System.runAs(runner()) {
            Contact ana = people(new List<String>{ 'ana@example.org' })[0];
            PW_Login_Challenge__c created = new PW_Login_Challenge__c(
                PW_Contact__c = ana.Id,
                PW_Purpose__c = PW_PortalIdentityEmailChangeSystem.PURPOSE_EMAIL_CHANGE,
                PW_Stage__c = 'Awaiting Current',
                PW_New_Email__c = 'new@example.net',
                PW_Link_Digest__c = PW_Digest.sha256Hex('key'),
                PW_Expires_At__c = Datetime.now().addMinutes(30)
            );
            Test.startTest();
            PW_PortalIdentityEmailChangeSystem.saveChanges(new List<PW_Login_Challenge__c>{ created });
            PW_PortalIdentityEmailChangeSystem.changeEmail(ana.Id, 'new@example.net');
            Test.stopTest();
            Assert.isNotNull(created.Id, 'The change is saved');
            Assert.areEqual(
                'new@example.net',
                [SELECT Email FROM Contact WHERE Id = :ana.Id WITH SYSTEM_MODE].Email,
                'The email is changed'
            );
            Assert.isTrue(
                [SELECT PW_Consumed__c FROM PW_Login_Challenge__c WHERE Id = :created.Id WITH SYSTEM_MODE]
                .PW_Consumed__c,
                'The Contact trigger closes the Contact\'s open challenges when the email changes (RT-02)'
            );
        }
    }
}
