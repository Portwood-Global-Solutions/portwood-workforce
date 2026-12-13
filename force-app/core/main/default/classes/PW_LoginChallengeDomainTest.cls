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
            Assert.isTrue(Pattern.matches('[0-9]{6}', issued.code), 'A 6-digit code is made');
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
                challenges.add(PW_LoginChallengeDomain.issue(null, PW_Digest.sha256Hex('e' + i)).challenge);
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
}
