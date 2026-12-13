/**
 * SPIKE ONLY tests for PW_GuestSpikeController. The spike objects are outside the score, so
 * PW_TestDataFactory cannot build them; this class creates them in @TestSetup and is deleted
 * with the spike.
 */
@IsTest
private class PW_GuestSpikeControllerTest {
    private static final String VALID_KEY = 'pwSpikeValidKey_0123456789abcdefghijklmnopqrstuv';
    private static final String EXPIRED_KEY = 'pwSpikeExpiredKey_0123456789abcdefghijklmnopqrstu';
    private static final String REVOKED_KEY = 'pwSpikeRevokedKey_0123456789abcdefghijklmnopqrstu';

    @TestSetup
    static void createData() {
        Contact volunteer = new Contact(FirstName = 'Riley', LastName = 'Spike');
        insert volunteer;

        List<PW_Spike_Opportunity__c> rows = new List<PW_Spike_Opportunity__c>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(
                new PW_Spike_Opportunity__c(
                    Name = 'Shift ' + i,
                    PW_Published__c = Math.mod(i, 2) == 0,
                    PW_Starts_On__c = Date.today().addDays(i),
                    PW_Location__c = 'Site ' + i,
                    PW_Internal_Note__c = 'STAFF ONLY ' + i
                )
            );
        }
        insert rows;

        PW_Spike_Session__c expired = session(volunteer.Id, EXPIRED_KEY);
        expired.PW_Expires_At__c = System.now().addMinutes(-1);
        PW_Spike_Session__c revoked = session(volunteer.Id, REVOKED_KEY);
        revoked.PW_Revoked__c = true;
        insert new List<PW_Spike_Session__c>{ session(volunteer.Id, VALID_KEY), expired, revoked };
    }

    private static PW_Spike_Session__c session(Id contactId, String key) {
        return new PW_Spike_Session__c(
            PW_Contact__c = contactId,
            PW_Session_Digest__c = EncodingUtil.convertToHex(Crypto.generateDigest('SHA-256', Blob.valueOf(key))),
            PW_Expires_At__c = System.now().addDays(1),
            PW_Revoked__c = false
        );
    }

    // The site guest user, who calls these endpoints in small org mode.
    private static User siteGuest() {
        return [SELECT Id FROM User WHERE UserType = 'Guest' AND Profile.Name = 'PW_Volunteer_Portal Profile' LIMIT 1];
    }

    private static User currentUser() {
        return new User(Id = UserInfo.getUserId());
    }

    private static void prepareRest() {
        RestContext.request = new RestRequest();
        RestContext.response = new RestResponse();
    }

    @IsTest
    static void listsOnlyPublishedRowsWithAllowListedFields() {
        System.runAs(siteGuest()) {
            Test.startTest();
            List<PW_GuestSpikeController.OpportunityDto> results = PW_GuestSpikeController.listPublishedOpportunities();
            Test.stopTest();

            Assert.areEqual(50, results.size(), 'Results are capped at 50 rows.');
            Assert.areEqual('Shift 0', results[0].title, 'Results are ordered by start date.');
            String json = JSON.serialize(results);
            Assert.isFalse(json.contains('STAFF ONLY'), 'The internal note never leaves Apex.');
            Assert.isFalse(json.contains('Shift 1"'), 'Unpublished rows are never returned.');
        }
    }

    @IsTest
    static void validKeyResolvesTheContact() {
        Contact volunteer = [SELECT Id FROM Contact WHERE LastName = 'Spike' LIMIT 1];
        System.runAs(siteGuest()) {
            prepareRest();

            Test.startTest();
            PW_GuestSpikeController.IdentityDto identity = PW_GuestSpikeController.whoAmI(VALID_KEY);
            Test.stopTest();

            Assert.isTrue(identity.signedIn, 'A valid key signs the volunteer in.');
            Assert.areEqual('small', identity.mode, 'A key means small org mode.');
            Assert.areEqual(volunteer.Id, identity.contactId, 'The key resolves to its Contact.');
            Assert.areEqual('Riley', identity.firstName, 'The first name comes back.');
            Assert.areNotEqual(401, RestContext.response.statusCode, 'A signed-in call is not a 401.');
        }
    }

    @IsTest
    static void badKeysFailClosedWithTheSameAnswer() {
        System.runAs(siteGuest()) {
            List<String> badKeys = new List<String>{
                EXPIRED_KEY,
                REVOKED_KEY,
                'pwSpikeUnknownKey_0123456789abcdefghijklmnopqrstu',
                'short',
                'has spaces and symbols !!! 0123456789abcdefghijklmn',
                'x'.repeat(200)
            };
            String expected = JSON.serialize(new PW_GuestSpikeController.IdentityDto());

            Test.startTest();
            for (String key : badKeys) {
                prepareRest();
                PW_GuestSpikeController.IdentityDto identity = PW_GuestSpikeController.whoAmI(key);
                Assert.areEqual(expected, JSON.serialize(identity), 'Every bad key gets the same answer.');
                Assert.areEqual(401, RestContext.response.statusCode, 'Every bad key gets a 401.');
            }
            Test.stopTest();
        }
    }

    @IsTest
    static void blankKeyForAnInternalUserWithoutContactIsNotSignedIn() {
        System.runAs(currentUser()) {
            prepareRest();
            Test.startTest();
            PW_GuestSpikeController.IdentityDto identity = PW_GuestSpikeController.whoAmI('');
            Test.stopTest();

            Assert.isFalse(identity.signedIn, 'A user with no Contact is not a volunteer.');
            Assert.areEqual(401, RestContext.response.statusCode, 'Not signed in is a 401.');
        }
    }

    @IsTest
    static void loggedInUserWithContactIsLargeOrgMode() {
        System.runAs(currentUser()) {
            Contact volunteer = [SELECT Id FROM Contact WHERE LastName = 'Spike' LIMIT 1];

            Test.startTest();
            PW_GuestSpikeController.IdentityDto identity = PW_GuestSpikeController.signedIn('large', volunteer.Id, 'Riley');
            Test.stopTest();

            Assert.isTrue(identity.signedIn, 'A site user with a Contact is signed in.');
            Assert.areEqual('large', identity.mode, 'A site login means large org mode.');
            Assert.areEqual(volunteer.Id, identity.contactId, 'The Contact comes back.');
        }
    }

    @IsTest
    static void constantTimeEqualsComparesWholeValues() {
        System.runAs(siteGuest()) {
            Assert.isTrue(PW_GuestSpikeController.constantTimeEquals('abc123', 'abc123'), 'Equal values match.');
            Assert.isFalse(PW_GuestSpikeController.constantTimeEquals('abc123', 'abc124'), 'One different character fails.');
            Assert.isFalse(PW_GuestSpikeController.constantTimeEquals('abc', 'abc123'), 'Different lengths fail.');
            Assert.isFalse(PW_GuestSpikeController.constantTimeEquals(null, 'abc'), 'Null fails.');
        }
    }

    @IsTest
    static void blankKeyForTheGuestIsNotSignedIn() {
        System.runAs(siteGuest()) {
            prepareRest();
            Test.startTest();
            PW_GuestSpikeController.IdentityDto identity = PW_GuestSpikeController.whoAmI(null);
            Test.stopTest();

            Assert.isFalse(identity.signedIn, 'A guest with no key is not signed in.');
            Assert.areEqual(401, RestContext.response.statusCode, 'Not signed in is a 401.');
        }
    }
}
