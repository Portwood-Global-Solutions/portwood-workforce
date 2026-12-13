/**
 * Tests for PW_IdentityResolver and the session reads in PW_IdentitySystem, in both identity
 * modes. Every failure must fail closed with NotAuthorizedException.
 */
@IsTest(testFor='ApexClass:PW_IdentityResolver, ApexClass:PW_IdentitySystem')
private class PW_IdentityResolverTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Map<Schema.SObjectField, Object> sessionRow(Id contactId, String sessionValue) {
        return new Map<Schema.SObjectField, Object>{
            PW_Portal_Session__c.PW_Contact__c => contactId,
            PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(sessionValue)
        };
    }

    private static PW_Portal_Session__c createSession(String sessionValue, Map<Schema.SObjectField, Object> extra) {
        Id contactId = PW_TestDataFactory.createContacts(1)[0].Id;
        Map<Schema.SObjectField, Object> row = sessionRow(contactId, sessionValue);
        row.putAll(extra);
        return PW_TestDataFactory.createPortalSessions(new List<Map<Schema.SObjectField, Object>>{ row })[0];
    }

    /**
     * Resolves a value and reports whether it failed closed.
     * @param sessionValue the value to resolve
     * @return true when resolving fails closed as not authorized
     */
    private static Boolean refused(String sessionValue) {
        try {
            PW_IdentityResolver.resolve(sessionValue);
            return false;
        } catch (PW_Exception.NotAuthorizedException error) {
            return error.getLabelKey() == PW_Exception.LABEL_NOT_AUTHORIZED;
        }
    }

    @IsTest
    static void resolvesAnActiveSessionForAUserWithNoObjectAccess() {
        User guestLike = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        String sessionValue = PW_Digest.randomUrlValue();
        PW_Portal_Session__c session;
        System.runAs(runner()) {
            session = createSession(sessionValue, new Map<Schema.SObjectField, Object>());
        }
        System.runAs(guestLike) {
            PW_Identity identity = PW_IdentityResolver.resolve(sessionValue);
            Assert.areEqual(session.PW_Contact__c, identity.contactId, 'The session Contact is returned');
            Assert.areEqual(PW_Identity.MODE_MAGIC_LINK, identity.mode, 'The session mode is returned');
            Assert.areEqual(session.Id, identity.sessionId, 'The session Id is returned');
        }
        PW_Portal_Session__c touched = [
            SELECT PW_Last_Used_At__c
            FROM PW_Portal_Session__c
            WHERE Id = :session.Id
            WITH SYSTEM_MODE
        ];
        Assert.isNotNull(touched.PW_Last_Used_At__c, 'The last-used time is recorded');
    }

    @IsTest
    static void leadSessionsCarryTheLeadScope() {
        System.runAs(runner()) {
            String sessionValue = PW_Digest.randomUrlValue();
            createSession(
                sessionValue,
                new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Mode__c => 'Lead' }
            );
            Assert.isTrue(
                PW_IdentityResolver.resolve(sessionValue).hasScope(PW_Identity.SCOPE_LEAD),
                'Lead sessions hold the lead scope'
            );
            String blankMode = PW_Digest.randomUrlValue();
            createSession(blankMode, new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Mode__c => null });
            Assert.areEqual(
                PW_Identity.MODE_MAGIC_LINK,
                PW_IdentityResolver.resolve(blankMode).mode,
                'A blank mode is a magic link'
            );
        }
    }

    @IsTest
    static void refusesExpiredRevokedOrContactlessSessions() {
        System.runAs(runner()) {
            String expired = PW_Digest.randomUrlValue();
            createSession(
                expired,
                new Map<Schema.SObjectField, Object>{
                    PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addSeconds(-1)
                }
            );
            String revoked = PW_Digest.randomUrlValue();
            createSession(revoked, new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Revoked__c => true });
            String noContact = PW_Digest.randomUrlValue();
            createSession(
                noContact,
                new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Contact__c => null }
            );
            Assert.isTrue(refused(expired), 'Must fail closed: expired');
            Assert.isTrue(refused(revoked), 'Must fail closed: revoked');
            Assert.isTrue(refused(noContact), 'Must fail closed: deleted Contact');
        }
    }

    @IsTest
    static void refusesMissingMalformedAndUnknownValues() {
        System.runAs(runner()) {
            Assert.isTrue(refused(null), 'Must fail closed: no value in small org mode');
            Assert.isTrue(refused('   '), 'Must fail closed: blank value');
            Assert.isTrue(refused('not-a-session'), 'Must fail closed: malformed value');
            Assert.isTrue(refused('\' OR Id != null'), 'Must fail closed: injection attempt');
            Assert.isTrue(refused(PW_Digest.randomUrlValue()), 'Must fail closed: unknown value');
            String sessionValue = PW_Digest.randomUrlValue();
            createSession(sessionValue, new Map<Schema.SObjectField, Object>());
            Assert.isTrue(refused(PW_Digest.sha256Hex(sessionValue)), 'Must fail closed: the stored digest itself');
        }
    }

    @IsTest
    static void touchesOnlyWhenStale() {
        System.runAs(runner()) {
            Datetime recent = Datetime.now().addMinutes(-1);
            Datetime old = Datetime.now().addMinutes(-30);
            String fresh = PW_Digest.randomUrlValue();
            PW_Portal_Session__c freshSession = createSession(
                fresh,
                new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Last_Used_At__c => recent }
            );
            String stale = PW_Digest.randomUrlValue();
            PW_Portal_Session__c staleSession = createSession(
                stale,
                new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Last_Used_At__c => old }
            );
            PW_IdentityResolver.resolve(fresh);
            PW_IdentityResolver.resolve(stale);
            Set<Id> ids = new Set<Id>{ freshSession.Id, staleSession.Id };
            Map<Id, PW_Portal_Session__c> after = new Map<Id, PW_Portal_Session__c>(
                [SELECT PW_Last_Used_At__c FROM PW_Portal_Session__c WHERE Id IN :ids WITH SYSTEM_MODE]
            );
            Assert.areEqual(
                recent,
                after.get(freshSession.Id).PW_Last_Used_At__c,
                'A recently used session is not written'
            );
            Assert.isTrue(
                after.get(staleSession.Id).PW_Last_Used_At__c > old,
                'A stale session gets a new last-used time'
            );
        }
    }

    @IsTest
    static void largeModeUsesThePortalUsersContact() {
        System.runAs(runner()) {
            Id contactId = PW_TestDataFactory.createContacts(1)[0].Id;
            PW_IdentityResolver.modeOverride = PW_IdentityResolver.MODE_LARGE;
            PW_IdentityResolver.portalContactOverride = contactId;
            PW_Identity identity = PW_IdentityResolver.resolve(null);
            Assert.areEqual(contactId, identity.contactId, 'The logged-in user Contact is returned');
            Assert.areEqual(PW_Identity.MODE_PORTAL_USER, identity.mode, 'The mode is portal user');
            Assert.isNull(identity.sessionId, 'Large org mode has no session');
            Assert.isTrue(
                refused(PW_Digest.randomUrlValue()),
                'Must fail closed: session values are off in large org mode'
            );
        }
    }

    @IsTest
    static void largeModeRefusesUsersWithoutAContact() {
        System.runAs(runner()) {
            PW_IdentityResolver.modeOverride = PW_IdentityResolver.MODE_LARGE;
            Assert.isNull(PW_IdentitySystem.contactIdForUser(UserInfo.getUserId()), 'An internal user has no Contact');
            Assert.isTrue(refused(null), 'Must fail closed: an internal user has no Contact');
        }
    }

    @IsTest
    static void bothModeAcceptsEitherWay() {
        System.runAs(runner()) {
            String sessionValue = PW_Digest.randomUrlValue();
            PW_Portal_Session__c session = createSession(sessionValue, new Map<Schema.SObjectField, Object>());
            Id portalContactId = PW_TestDataFactory.createContacts(1)[0].Id;
            PW_IdentityResolver.modeOverride = PW_IdentityResolver.MODE_BOTH;
            PW_IdentityResolver.portalContactOverride = portalContactId;
            Assert.areEqual(
                portalContactId,
                PW_IdentityResolver.resolve('').contactId,
                'No value uses the logged-in user'
            );
            Assert.areEqual(
                session.PW_Contact__c,
                PW_IdentityResolver.resolve(sessionValue).contactId,
                'A value uses its session'
            );
            Assert.isTrue(
                refused(PW_Digest.randomUrlValue()),
                'Must fail closed: a bad value never falls back to the user'
            );
        }
    }

    @IsTest
    static void identityModeReadsSettingsAndDefaultsToSmall() {
        System.runAs(runner()) {
            PW_Settings__mdt settings = PW_Settings__mdt.getInstance('Default');
            String expected = settings == null || String.isBlank(settings.PW_Identity_Mode__c)
                ? 'Small'
                : settings.PW_Identity_Mode__c;
            Assert.areEqual(expected, PW_IdentityResolver.identityMode(), 'The mode comes from Portwood Settings');
            PW_IdentityResolver.modeOverride = 'Something else';
            Assert.areEqual('Something else', PW_IdentityResolver.identityMode(), 'The test override wins');
        }
    }

    @IsTest
    static void readsTwoHundredSessionsInOneQuery() {
        System.runAs(runner()) {
            List<Contact> contacts = PW_TestDataFactory.createContacts(200);
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            Set<String> digests = new Set<String>();
            for (Contact person : contacts) {
                String sessionValue = PW_Digest.randomUrlValue();
                rows.add(sessionRow(person.Id, sessionValue));
                digests.add(PW_Digest.sha256Hex(sessionValue));
            }
            PW_TestDataFactory.createPortalSessions(rows);
            Test.startTest();
            List<PW_Portal_Session__c> active = PW_IdentitySystem.activeSessionsByDigest(digests);
            Assert.areEqual(1, Limits.getQueries(), 'One query reads all 200');
            Test.stopTest();
            Assert.areEqual(200, active.size(), 'All 200 sessions are active');
        }
    }

    @IsTest
    static void refusesASessionMovedToAnotherContact() {
        System.runAs(runner()) {
            String sessionValue = PW_Digest.randomUrlValue();
            PW_Portal_Session__c session = createSession(sessionValue, new Map<Schema.SObjectField, Object>());
            Assert.isFalse(refused(sessionValue), 'The session works for its own Contact');
            Contact other = PW_TestDataFactory.createContacts(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{ Contact.Email => 'other.person@example.org' }
                }
            )[0];
            PW_IdentitySystem.updateSessions(
                new List<PW_Portal_Session__c>{ new PW_Portal_Session__c(Id = session.Id, PW_Contact__c = other.Id) }
            );
            Assert.isTrue(refused(sessionValue), 'Must fail closed: the session now points at someone else');
        }
    }

    @IsTest
    static void refusesASessionAfterAnEmailChangeEvenWithTriggersBypassed() {
        System.runAs(runner()) {
            String sessionValue = PW_Digest.randomUrlValue();
            PW_Portal_Session__c session = createSession(sessionValue, new Map<Schema.SObjectField, Object>());
            PW_TriggerHandler.bypass('Contact');
            update as system new Contact(Id = session.PW_Contact__c, Email = 'changed.address@example.org');
            PW_TriggerHandler.clearBypass('Contact');
            Assert.isTrue(refused(sessionValue), 'Must fail closed: the address it was made for is gone');
        }
    }

    @IsTest
    static void refusesASessionSavedWithoutItsBinding() {
        System.runAs(runner()) {
            String sessionValue = PW_Digest.randomUrlValue();
            PW_TriggerHandler.bypass('PW_Portal_Session__c');
            createSession(sessionValue, new Map<Schema.SObjectField, Object>());
            PW_TriggerHandler.clearBypass('PW_Portal_Session__c');
            Assert.isTrue(refused(sessionValue), 'Must fail closed: no Contact or address was recorded');
        }
    }

    @IsTest
    static void pepperIsMadeOnceAndAParallelSaveIsReused() {
        System.runAs(runner()) {
            String first = PW_IdentitySystem.pepper();
            Assert.isTrue(Pattern.matches('[0-9a-f]{64}', first), 'The pepper is 32 random bytes in hex');
            Assert.areEqual(first, PW_IdentitySystem.pepper(), 'The same pepper for the rest of the transaction');
            Assert.areEqual(
                first,
                PW_IdentitySystem.makePepper(null),
                'When another request saved the org default first, its pepper is used'
            );
            Id orgId = UserInfo.getOrganizationId();
            Id settingId = [SELECT Id FROM PW_Identity_Setting__c WHERE SetupOwnerId = :orgId WITH SYSTEM_MODE].Id;
            String replaced = PW_IdentitySystem.makePepper(settingId);
            Assert.areNotEqual(first, replaced, 'A setting saved with no pepper gets one');
            Assert.areEqual(
                replaced,
                [SELECT PW_Pepper__c FROM PW_Identity_Setting__c WHERE Id = :settingId WITH SYSTEM_MODE].PW_Pepper__c,
                'And it is saved'
            );
        }
    }
}
