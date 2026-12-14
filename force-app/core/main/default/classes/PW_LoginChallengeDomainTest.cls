/**
 * Tests for PW_LoginChallengeDomain. These rules work on unsaved records, so no data is needed.
 */
@IsTest(testFor='ApexClass:PW_LoginChallengeDomain')
private class PW_LoginChallengeDomainTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void issueStoresOnlyDigests() {
        System.runAs(runner()) {
            String emailDigest = PW_Digest.sha256Hex('someone@example.org');
            PW_LoginChallengeDomain.Issued issued = PW_LoginChallengeDomain.issue(null, emailDigest);
            Assert.isTrue(PW_Digest.isUrlValue(issued.linkValue), 'A link value is made');
            Assert.isTrue(Pattern.matches('[0-9]{8}', issued.code), 'An 8-digit code is made');
            Assert.areEqual(
                PW_Digest.sha256Hex(issued.linkValue),
                issued.challenge.PW_Link_Digest__c,
                'The link is stored as its digest'
            );
            Assert.areEqual(
                PW_LoginChallengeDomain.codeDigest(emailDigest, issued.code),
                issued.challenge.PW_Otp_Digest__c,
                'The code is stored as its digest'
            );
            Assert.areNotEqual(
                PW_LoginChallengeDomain.codeDigest(PW_Digest.sha256Hex('other@example.org'), issued.code),
                issued.challenge.PW_Otp_Digest__c,
                'The same code digests differently for another address'
            );
            Assert.isFalse(issued.challenge.PW_Consumed__c, 'A new challenge is open');
        }
    }

    @IsTest
    static void matchesAmongTwoHundredChallenges() {
        System.runAs(runner()) {
            List<PW_Login_Challenge__c> challenges = new List<PW_Login_Challenge__c>();
            for (Integer i = 0; i < 200; i++) {
                PW_LoginChallengeDomain.Issued issued = PW_LoginChallengeDomain.issue(
                    null,
                    PW_Digest.sha256Hex('e' + i)
                );
                Assert.isTrue(
                    Pattern.matches('[0-9]{4} [0-9]{4}', PW_LoginChallengeDomain.readableCode(issued.code)),
                    'Each of 200 codes is 8 digits, emailed in two groups of 4: ' + issued.code
                );
                challenges.add(issued.challenge);
            }
            PW_Login_Challenge__c target = challenges[150];
            Assert.areEqual(
                target,
                PW_LoginChallengeDomain.matchLink(challenges, target.PW_Link_Digest__c),
                'The link digest finds its challenge'
            );
            Assert.areEqual(
                target,
                PW_LoginChallengeDomain.matchCode(challenges, target.PW_Otp_Digest__c),
                'The code digest finds its challenge'
            );
            Assert.isNull(
                PW_LoginChallengeDomain.matchLink(challenges, PW_Digest.sha256Hex('nothing')),
                'An unknown digest finds nothing'
            );
            target.PW_Attempts__c = PW_MagicLinkService.MAX_CODE_ATTEMPTS;
            Assert.isNull(
                PW_LoginChallengeDomain.matchCode(challenges, target.PW_Otp_Digest__c),
                'A locked challenge never matches'
            );
        }
    }

    @IsTest
    static void wrongCodesCountUntilLocked() {
        System.runAs(runner()) {
            PW_Login_Challenge__c challenge = PW_LoginChallengeDomain.issue(null, PW_Digest.sha256Hex('x')).challenge;
            challenge.PW_Attempts__c = null;
            List<PW_Login_Challenge__c> list1 = new List<PW_Login_Challenge__c>{ challenge };
            for (Integer i = 1; i <= PW_MagicLinkService.MAX_CODE_ATTEMPTS; i++) {
                Assert.areEqual(
                    1,
                    PW_LoginChallengeDomain.countWrongCode(list1).size(),
                    'An open challenge is counted'
                );
                Assert.areEqual(i, challenge.PW_Attempts__c, 'Attempts go up by one');
            }
            Assert.isTrue(challenge.PW_Consumed__c, 'The challenge locks at the cap');
            Assert.isTrue(PW_LoginChallengeDomain.isLocked(challenge), 'The challenge reads as locked');
            Assert.isTrue(
                PW_LoginChallengeDomain.countWrongCode(list1).isEmpty(),
                'A locked challenge is not counted again'
            );
        }
    }

    @IsTest
    static void codeDigestIsKeyedWithTheOrgPepper() {
        System.runAs(runner()) {
            String emailDigest = PW_Digest.sha256Hex('someone@example.org');
            String digest = PW_LoginChallengeDomain.codeDigest(emailDigest, '12345678');
            Assert.areNotEqual(
                PW_Digest.sha256Hex(emailDigest + ':12345678'),
                digest,
                'A plain digest of the code could be reversed by trying every code'
            );
            Assert.areEqual(
                PW_Digest.hmacSha256Hex(emailDigest + ':12345678', PW_IdentitySystem.pepper()),
                digest,
                'The code is keyed with the pepper'
            );
            Assert.areEqual(
                PW_IdentitySystem.pepper(),
                PW_Identity_Setting__c.getOrgDefaults().PW_Pepper__c,
                'The pepper is saved once, as the org default'
            );
        }
    }

    @IsTest
    static void retireAndNewestPickOneLiveChallenge() {
        System.runAs(runner()) {
            List<PW_Login_Challenge__c> challenges = new List<PW_Login_Challenge__c>();
            for (Integer i = 0; i < 200; i++) {
                PW_Login_Challenge__c challenge = PW_LoginChallengeDomain.issue(null, PW_Digest.sha256Hex('n'))
                    .challenge;
                challenges.add(challenge);
            }
            Datetime base = Datetime.now();
            List<Map<String, Object>> fields = new List<Map<String, Object>>();
            for (Integer i = 0; i < 200; i++) {
                fields.add(
                    new Map<String, Object>{
                        'CreatedDate' => base.addSeconds(i == 150 ? 10 : Math.mod(i, 3)),
                        'Name' => 'LC-' + String.valueOf(i).leftPad(7, '0')
                    }
                );
            }
            List<PW_Login_Challenge__c> dated = (List<PW_Login_Challenge__c>) JSON.deserialize(
                JSON.serialize(fields),
                List<PW_Login_Challenge__c>.class
            );
            Assert.areEqual(dated[150], PW_LoginChallengeDomain.newest(dated), 'The newest by creation time');
            dated[150].PW_Attempts__c = PW_MagicLinkService.MAX_CODE_ATTEMPTS;
            Assert.areEqual(
                dated[197],
                PW_LoginChallengeDomain.newest(dated),
                'A locked challenge is skipped; within one second the higher number wins'
            );
            Assert.isNull(PW_LoginChallengeDomain.newest(new List<PW_Login_Challenge__c>()), 'None for no challenges');
            for (PW_Login_Challenge__c challenge : PW_LoginChallengeDomain.retire(challenges)) {
                Assert.isTrue(challenge.PW_Consumed__c, 'Every retired challenge is closed');
            }
        }
    }

    @IsTest
    static void aChallengeMatchesOnlyItsContactsCurrentAddress() {
        System.runAs(runner()) {
            Id contactId = PW_TestDataFactory.createContacts(1)[0].Id;
            String digest = PW_Digest.sha256Hex('volunteer@example.org');
            PW_Login_Challenge__c challenge = new PW_Login_Challenge__c(
                PW_Contact__c = contactId,
                PW_Email_Digest__c = digest
            );
            challenge.PW_Contact__r = new Contact(Id = contactId, Email = ' Volunteer@Example.org');
            Assert.isTrue(PW_LoginChallengeDomain.matchesContactEmail(challenge), 'The same address matches');
            challenge.PW_Contact__r = new Contact(Id = contactId, Email = 'new@example.org');
            Assert.isFalse(PW_LoginChallengeDomain.matchesContactEmail(challenge), 'A changed address does not');
            challenge.PW_Contact__r = new Contact(Id = contactId);
            Assert.isFalse(PW_LoginChallengeDomain.matchesContactEmail(challenge), 'No address does not');
            Assert.isFalse(
                PW_LoginChallengeDomain.matchesContactEmail(new PW_Login_Challenge__c(PW_Email_Digest__c = digest)),
                'No Contact does not'
            );
            Assert.isFalse(PW_LoginChallengeDomain.matchesContactEmail(null), 'Null does not');
        }
    }

    @IsTest
    static void readableCodeSplitsOnlyAnEightDigitCode() {
        System.runAs(runner()) {
            Assert.areEqual('0042 0007', PW_LoginChallengeDomain.readableCode('00420007'), 'Leading zeros stay');
            Assert.areEqual('123456', PW_LoginChallengeDomain.readableCode('123456'), 'Another length is left as is');
            Assert.isNull(PW_LoginChallengeDomain.readableCode(null), 'Null stays null');
        }
    }
}
