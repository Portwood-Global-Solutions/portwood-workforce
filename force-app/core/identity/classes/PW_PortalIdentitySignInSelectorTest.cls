/**
 * Tests PW_PortalIdentitySignInSelector: which Contacts may get a welcome link, read in user mode.
 */
@IsTest(testFor='ApexClass:PW_PortalIdentitySignInSelector')
private class PW_PortalIdentitySignInSelectorTest {
    @IsTest
    static void selectsActiveVolunteersWithEmailOnly() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Contact active = PW_TestDataFactory.contact().withVolunteerStatus('Active').insertOne();
            Contact noEmail = PW_TestDataFactory.contact().withEmail(null).withVolunteerStatus('Active').insertOne();
            Contact prospect = PW_TestDataFactory.contact().withVolunteerStatus('Prospect').insertOne();
            Set<Id> asked = new Set<Id>{ active.Id, noEmail.Id, prospect.Id };

            List<Contact> found = new PW_PortalIdentitySignInSelector().selectActiveWithEmail(asked);

            Assert.areEqual(1, found.size(), 'Only the Active volunteer with an email');
            Assert.areEqual(active.Id, found[0].Id, 'The Active volunteer');
            Assert.areEqual(active.Email, found[0].Email, 'Its email is read');
            Assert.isTrue(new PW_PortalIdentitySignInSelector().selectActiveWithEmail(null).isEmpty(), 'Nothing asked');
        }
    }

    @IsTest
    static void runsInUserMode() {
        Contact active = PW_TestDataFactory.contact().withVolunteerStatus('Active').insertOne();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            try {
                List<Contact> found = new PW_PortalIdentitySignInSelector()
                    .selectActiveWithEmail(new Set<Id>{ active.Id });
                Assert.isTrue(found.isEmpty(), 'A user with no Portwood access sees no one');
            } catch (QueryException error) {
                Assert.isTrue(error.getMessage().length() > 0, 'A user with no Portwood access may not read Contacts');
            }
        }
    }
}
