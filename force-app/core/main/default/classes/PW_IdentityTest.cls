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
            Assert.isTrue(refusedAsPerson(kiosk), 'A kiosk never keeps a Contact, even one it was given');
            PW_Identity portal = new PW_Identity(contactId, PW_Identity.MODE_PORTAL_USER, null);
            Assert.areEqual(contactId, portal.contactId, 'The Contact is kept');
            Assert.areEqual(PW_Identity.MODE_PORTAL_USER, portal.mode, 'The mode is kept');
            Assert.isNull(portal.sessionId, 'Large org mode has no session');
        }
    }

    @IsTest
    static void refusesAMissingContact() {
        System.runAs(runner()) {
            for (
                String mode : new List<String>{
                    PW_Identity.MODE_MAGIC_LINK,
                    PW_Identity.MODE_LEAD,
                    PW_Identity.MODE_PORTAL_USER,
                    null
                }
            ) {
                try {
                    new PW_Identity(null, mode, null);
                    Assert.fail('An identity without a Contact must fail closed: ' + mode);
                } catch (PW_Exception.NotAuthorizedException error) {
                    Assert.areEqual(
                        PW_Exception.LABEL_NOT_AUTHORIZED,
                        error.getLabelKey(),
                        'It fails as not authorized'
                    );
                }
            }
        }
    }

    // A made-up Id of a Kiosk Device, for identities that never touch the database.
    private static Id deviceId() {
        String prefix = PW_Kiosk_Device__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
        return Id.valueOf(prefix + '000000000001');
    }

    // True when reading the identity's Contact fails closed as not authorized.
    private static Boolean refusedAsPerson(PW_Identity identity) {
        try {
            Id person = identity.contactId;
            return person == null;
        } catch (PW_Exception.NotAuthorizedException error) {
            return error.getLabelKey() == PW_Exception.LABEL_NOT_AUTHORIZED;
        }
    }

    // True when reading the identity's kiosk device fails closed as not authorized.
    private static Boolean refusedAsKiosk(PW_Identity identity) {
        try {
            Id device = identity.kioskDeviceId;
            return device == null;
        } catch (PW_Exception.NotAuthorizedException error) {
            return error.getLabelKey() == PW_Exception.LABEL_NOT_AUTHORIZED;
        }
    }

    @IsTest
    static void aKioskIdentityHoldsItsDeviceAndActsForNoPerson() {
        System.runAs(runner()) {
            Id sessionId =
                PW_Portal_Session__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                '000000000001';
            PW_Identity kiosk = PW_Identity.forKiosk(deviceId(), sessionId);
            Assert.isTrue(kiosk.isKiosk(), 'It is a kiosk');
            Assert.areEqual(PW_Identity.MODE_KIOSK, kiosk.mode, 'In kiosk mode');
            Assert.areEqual(deviceId(), kiosk.kioskDeviceId, 'Bound to its device');
            Assert.areEqual(sessionId, kiosk.sessionId, 'With its session');
            Assert.areEqual(new Set<String>{ PW_Identity.SCOPE_KIOSK }, kiosk.scopes, 'Kiosk pages only');
            Assert.isFalse(
                kiosk.hasScope(PW_Identity.SCOPE_SELF) || kiosk.hasScope(PW_Identity.SCOPE_LEAD),
                'Never a person or a lead'
            );
            Assert.isTrue(refusedAsPerson(kiosk), 'Reading its Contact fails closed');
        }
    }

    @IsTest
    static void aPersonIsNeverAKioskAndAKioskNeedsItsDevice() {
        System.runAs(runner()) {
            Id contactId = PW_TestDataFactory.createContacts(1)[0].Id;
            PW_Identity volunteer = new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
            Assert.isFalse(volunteer.isKiosk(), 'A person is not a kiosk');
            Assert.isTrue(refusedAsKiosk(volunteer), 'Reading a kiosk device on a person fails closed');
            Assert.isTrue(
                refusedAsKiosk(new PW_Identity(null, PW_Identity.MODE_KIOSK, null)),
                'A kiosk identity built without its device has none to use'
            );
            Boolean refused = false;
            try {
                PW_Identity.forKiosk(null, null);
            } catch (PW_Exception.NotAuthorizedException error) {
                refused = error.getLabelKey() == PW_Exception.LABEL_NOT_AUTHORIZED;
            }
            Assert.isTrue(refused, 'A kiosk identity needs its device');
        }
    }

    @IsTest
    static void scopesCannotBeAddedFromOutside() {
        System.runAs(runner()) {
            PW_Identity kiosk = PW_Identity.forKiosk(deviceId(), null);
            kiosk.scopes.add(PW_Identity.SCOPE_SELF);
            Assert.isFalse(kiosk.hasScope(PW_Identity.SCOPE_SELF), 'Changing the copy grants nothing');
            Assert.areEqual(new Set<String>{ PW_Identity.SCOPE_KIOSK }, kiosk.scopes, 'The scopes are unchanged');
        }
    }
}
