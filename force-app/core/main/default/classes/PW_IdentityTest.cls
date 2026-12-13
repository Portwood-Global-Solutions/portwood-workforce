/**
 * Tests for PW_Identity.
 */
@IsTest(testFor='ApexClass:PW_Identity')
private class PW_IdentityTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void scopesFollowTheMode() {
        System.runAs(runner()) {
            Id contactId = PW_TestDataFactory.createContacts(1)[0].Id;
            PW_Identity volunteer = new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
            Assert.isTrue(volunteer.hasScope(PW_Identity.SCOPE_SELF), 'Magic link acts for self');
            Assert.isFalse(volunteer.hasScope(PW_Identity.SCOPE_LEAD), 'Magic link is not a lead');
            PW_Identity lead = new PW_Identity(contactId, PW_Identity.MODE_LEAD, null);
            Assert.isTrue(
                lead.hasScope(PW_Identity.SCOPE_LEAD) && lead.hasScope(PW_Identity.SCOPE_SELF),
                'Lead acts for self and leads'
            );
            PW_Identity kiosk = new PW_Identity(contactId, PW_Identity.MODE_KIOSK, null);
            Assert.areEqual(new Set<String>{ PW_Identity.SCOPE_KIOSK }, kiosk.scopes, 'Kiosk only uses kiosk pages');
            PW_Identity portal = new PW_Identity(contactId, PW_Identity.MODE_PORTAL_USER, null);
            Assert.areEqual(contactId, portal.contactId, 'The Contact is kept');
            Assert.areEqual(PW_Identity.MODE_PORTAL_USER, portal.mode, 'The mode is kept');
            Assert.isNull(portal.sessionId, 'Large org mode has no session');
        }
    }

    @IsTest
    static void refusesAMissingContact() {
        System.runAs(runner()) {
            try {
                new PW_Identity(null, PW_Identity.MODE_MAGIC_LINK, null);
                Assert.fail('An identity without a Contact must fail closed');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'It fails as not authorized');
            }
        }
    }
}
