/**
 * Tests for kiosk sessions: PW_KioskIdentity, and how PW_IdentityResolver and PW_IdentitySystem
 * read them. A kiosk session acts for its device and no person, and every refusal fails closed
 * with NotAuthorizedException.
 */
@IsTest(testFor='ApexClass:PW_KioskIdentity, ApexClass:PW_IdentityResolver, ApexClass:PW_IdentitySystem')
private class PW_KioskIdentityTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    // Resolves a value and reports whether it failed closed as not authorized.
    private static Boolean refused(String sessionValue) {
        try {
            PW_IdentityResolver.resolve(sessionValue);
            return false;
        } catch (PW_Exception.NotAuthorizedException error) {
            return error.getLabelKey() == PW_Exception.LABEL_NOT_AUTHORIZED;
        }
    }

    // A volunteer's session; returns its session value.
    private static String personSession(Map<Schema.SObjectField, Object> extra) {
        String sessionValue = PW_Digest.randomUrlValue();
        Map<Schema.SObjectField, Object> row = new Map<Schema.SObjectField, Object>{
            PW_Portal_Session__c.PW_Contact__c => PW_TestDataFactory.createContacts(1)[0].Id,
            PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(sessionValue)
        };
        row.putAll(extra);
        PW_TestDataFactory.createPortalSessions(new List<Map<Schema.SObjectField, Object>>{ row });
        return sessionValue;
    }

    // A paired, Active kiosk device, with any other fields set.
    private static PW_Kiosk_Device__c kioskDevice(Map<String, Object> values) {
        PW_TestDataFactoryOperations.KioskDeviceBuilder builder = PW_TestDataFactoryOperations.kioskDevice()
            .put('PW_Active__c', true)
            .put('PW_Paired_On__c', Datetime.now().addMinutes(-5));
        for (String field : values.keySet()) {
            builder.put(field, values.get(field));
        }
        return builder.insertOne();
    }

    // A kiosk session for a device, with any other fields set; returns its session value.
    private static String kioskSession(Id deviceId, Map<Schema.SObjectField, Object> extra) {
        String sessionValue = PW_Digest.randomUrlValue();
        Map<Schema.SObjectField, Object> row = new Map<Schema.SObjectField, Object>{
            PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_KIOSK,
            PW_Portal_Session__c.PW_Contact__c => null,
            PW_Portal_Session__c.PW_Kiosk_Device__c => deviceId,
            PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(sessionValue)
        };
        row.putAll(extra);
        PW_TestDataFactory.createPortalSessions(new List<Map<Schema.SObjectField, Object>>{ row });
        return sessionValue;
    }

    private static PW_Portal_Session__c sessionFor(String sessionValue) {
        String digest = PW_Digest.sha256Hex(sessionValue);
        return [
            SELECT Id, PW_Contact__c, PW_Last_Used_At__c
            FROM PW_Portal_Session__c
            WHERE PW_Session_Digest__c = :digest
            WITH SYSTEM_MODE
        ];
    }

    @IsTest
    static void aKioskSessionResolvesToItsDeviceAndNoPerson() {
        System.runAs(runner()) {
            PW_Kiosk_Device__c device = kioskDevice(new Map<String, Object>());
            String sessionValue = kioskSession(device.Id, new Map<Schema.SObjectField, Object>());
            PW_Identity kiosk = PW_IdentityResolver.resolve(sessionValue);
            PW_Portal_Session__c session = sessionFor(sessionValue);
            Assert.isTrue(kiosk.isKiosk(), 'A kiosk session is a kiosk');
            Assert.areEqual(device.Id, kiosk.kioskDeviceId, 'Bound to its device');
            Assert.areEqual(session.Id, kiosk.sessionId, 'With its session');
            Assert.areEqual(new Set<String>{ PW_Identity.SCOPE_KIOSK }, kiosk.scopes, 'Kiosk pages only');
            Assert.isNull(session.PW_Contact__c, 'The session names no person');
            Assert.isNotNull(session.PW_Last_Used_At__c, 'Its last use is recorded');
            Boolean refusedAsPerson = false;
            try {
                refusedAsPerson = kiosk.contactId == null;
            } catch (PW_Exception.NotAuthorizedException error) {
                refusedAsPerson = true;
            }
            Assert.isTrue(refusedAsPerson, 'Must fail closed: a kiosk has no Contact to act for');
        }
    }

    @IsTest
    static void refusesAKioskSessionWhoseDeviceIsOffDeletedOrMissing() {
        System.runAs(runner()) {
            PW_Kiosk_Device__c inactive = kioskDevice(new Map<String, Object>{ 'PW_Active__c' => false });
            String onInactive = kioskSession(inactive.Id, new Map<Schema.SObjectField, Object>());
            PW_Kiosk_Device__c turnedOff = kioskDevice(new Map<String, Object>());
            String onTurnedOff = kioskSession(turnedOff.Id, new Map<Schema.SObjectField, Object>());
            PW_Kiosk_Device__c deleted = kioskDevice(new Map<String, Object>());
            String onDeleted = kioskSession(deleted.Id, new Map<Schema.SObjectField, Object>());
            String withoutDevice = kioskSession(null, new Map<Schema.SObjectField, Object>());
            Assert.isFalse(refused(onTurnedOff), 'The kiosk works while its device is Active');
            update as system new PW_Kiosk_Device__c(Id = turnedOff.Id, PW_Active__c = false);
            delete as system deleted;
            Assert.isTrue(refused(onInactive), 'Must fail closed: the device is not Active');
            Assert.isTrue(refused(onTurnedOff), 'Must fail closed: the device was turned off after it signed in');
            Assert.isTrue(refused(onDeleted), 'Must fail closed: the device was deleted');
            Assert.isTrue(refused(withoutDevice), 'Must fail closed: a kiosk session with no device');
        }
    }

    @IsTest
    static void refusesAKioskSessionForAnotherPairingOrAnotherDevice() {
        System.runAs(runner()) {
            PW_Kiosk_Device__c device = kioskDevice(new Map<String, Object>());
            String earlier = kioskSession(device.Id, new Map<Schema.SObjectField, Object>());
            Test.setCreatedDate(sessionFor(earlier).Id, Datetime.now().addHours(-1));
            PW_Kiosk_Device__c neverPaired = kioskDevice(new Map<String, Object>{ 'PW_Paired_On__c' => null });
            String unpaired = kioskSession(neverPaired.Id, new Map<Schema.SObjectField, Object>());
            String moved = kioskSession(device.Id, new Map<Schema.SObjectField, Object>());
            PW_Kiosk_Device__c other = kioskDevice(
                new Map<String, Object>{ 'PW_Paired_On__c' => Datetime.now().addMinutes(5) }
            );
            PW_IdentitySystem.updateSessions(
                new List<PW_Portal_Session__c>{
                    new PW_Portal_Session__c(Id = sessionFor(moved).Id, PW_Kiosk_Device__c = other.Id)
                }
            );
            Assert.isTrue(refused(earlier), 'Must fail closed: the tablet was set up again after this session');
            Assert.isTrue(refused(unpaired), 'Must fail closed: the device was never paired');
            Assert.isTrue(refused(moved), 'Must fail closed: the session now names a device paired after it');
        }
    }

    @IsTest
    static void refusesASessionThatMixesAPersonAndAKiosk() {
        System.runAs(runner()) {
            PW_Kiosk_Device__c device = kioskDevice(new Map<String, Object>());
            Id contactId = PW_TestDataFactory.createContacts(1)[0].Id;
            String kioskWithPerson = kioskSession(
                device.Id,
                new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Contact__c => contactId }
            );
            String personWithDevice = personSession(
                new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Kiosk_Device__c => device.Id }
            );
            Assert.isTrue(refused(kioskWithPerson), 'Must fail closed: a kiosk session never names a person');
            Assert.isTrue(refused(personWithDevice), 'Must fail closed: only a kiosk session names a device');
        }
    }

    @IsTest
    static void refusesExpiredOrRevokedKioskSessionsAndKiosksWhileTheyAreOff() {
        System.runAs(runner()) {
            PW_Kiosk_Device__c device = kioskDevice(new Map<String, Object>());
            String expired = kioskSession(
                device.Id,
                new Map<Schema.SObjectField, Object>{
                    PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addSeconds(-1)
                }
            );
            String revoked = kioskSession(
                device.Id,
                new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Revoked__c => true }
            );
            String live = kioskSession(device.Id, new Map<Schema.SObjectField, Object>());
            Assert.isTrue(refused(expired), 'Must fail closed: expired');
            Assert.isTrue(refused(revoked), 'Must fail closed: revoked');
            PW_KioskIdentity.kioskOnOverride = false;
            Assert.isTrue(refused(live), 'Must fail closed: Kiosk On is unchecked');
            PW_KioskIdentity.kioskOnOverride = null;
            PW_Settings__mdt settings = PW_Settings__mdt.getInstance('Default');
            Assert.areEqual(
                settings != null && settings.PW_Kiosk_Enabled__c == true,
                PW_KioskIdentity.kioskOn(),
                'Kiosk On comes from Portwood Settings'
            );
        }
    }

    @IsTest
    static void kioskSessionsWorkInEveryModeWhilePersonSessionsStayOffInLargeMode() {
        System.runAs(runner()) {
            PW_KioskIdentity.kioskOnOverride = true;
            PW_Kiosk_Device__c device = kioskDevice(new Map<String, Object>());
            String kioskValue = kioskSession(device.Id, new Map<Schema.SObjectField, Object>());
            String personValue = personSession(new Map<Schema.SObjectField, Object>());
            List<String> answers = new List<String>();
            for (
                String mode : new List<String>{
                    PW_IdentityResolver.MODE_SMALL,
                    PW_IdentityResolver.MODE_LARGE,
                    PW_IdentityResolver.MODE_BOTH
                }
            ) {
                PW_IdentityResolver.modeOverride = mode;
                answers.add(mode + ': kiosk ' + !refused(kioskValue) + ', person ' + !refused(personValue));
            }
            Assert.areEqual(
                new List<String>{
                    'Small: kiosk true, person true',
                    'Large: kiosk true, person false',
                    'Both: kiosk true, person true'
                },
                answers,
                'A tablet never logs in, so its session works in every mode; sessions for people are off in large org mode'
            );
        }
    }

    @IsTest
    static void aKioskSessionIsRefusedOnEveryEndpointThatIsNotForKiosks() {
        System.runAs(runner()) {
            PW_KioskIdentity.kioskOnOverride = true;
            String kioskValue = kioskSession(
                kioskDevice(new Map<String, Object>()).Id,
                new Map<Schema.SObjectField, Object>()
            );
            String personValue = personSession(new Map<Schema.SObjectField, Object>());
            // Every scope set the portal endpoints accept.
            Map<String, Set<String>> endpoints = new Map<String, Set<String>>{
                'self' => new Set<String>{ PW_Identity.SCOPE_SELF },
                'lead' => new Set<String>{ PW_Identity.SCOPE_LEAD },
                'self or lead' => new Set<String>{ PW_Identity.SCOPE_SELF, PW_Identity.SCOPE_LEAD },
                'kiosk' => new Set<String>{ PW_Identity.SCOPE_KIOSK },
                'lead or kiosk' => new Set<String>{ PW_Identity.SCOPE_LEAD, PW_Identity.SCOPE_KIOSK },
                'self or kiosk' => new Set<String>{ PW_Identity.SCOPE_SELF, PW_Identity.SCOPE_KIOSK }
            };
            List<String> kioskAllowed = new List<String>();
            List<String> personAllowed = new List<String>();
            for (String endpoint : endpoints.keySet()) {
                if (allowedOn(kioskValue, endpoints.get(endpoint))) {
                    kioskAllowed.add(endpoint);
                }
                if (allowedOn(personValue, endpoints.get(endpoint))) {
                    personAllowed.add(endpoint);
                }
            }
            Assert.areEqual(
                new List<String>{ 'kiosk', 'lead or kiosk', 'self or kiosk' },
                kioskAllowed,
                'A kiosk session is refused on every endpoint that does not take kiosks'
            );
            Assert.areEqual(
                new List<String>{ 'self', 'self or lead', 'self or kiosk' },
                personAllowed,
                'A volunteer session is refused on kiosk-only and lead endpoints'
            );
        }
    }

    // True when an endpoint that accepts the scopes lets the session in.
    private static Boolean allowedOn(String sessionValue, Set<String> scopes) {
        try {
            PW_ContractSupport.resolve(sessionValue, scopes);
            return true;
        } catch (PW_Exception.NotAuthorizedException error) {
            return false;
        }
    }

    @IsTest
    static void readsTwoHundredKioskSessionsInOneQuery() {
        System.runAs(runner()) {
            Id deviceId = kioskDevice(new Map<String, Object>()).Id;
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            Set<String> digests = new Set<String>();
            for (Integer i = 0; i < 200; i++) {
                String digest = PW_Digest.sha256Hex(PW_Digest.randomUrlValue());
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_KIOSK,
                        PW_Portal_Session__c.PW_Contact__c => null,
                        PW_Portal_Session__c.PW_Kiosk_Device__c => deviceId,
                        PW_Portal_Session__c.PW_Session_Digest__c => digest
                    }
                );
                digests.add(digest);
            }
            PW_TestDataFactory.createPortalSessions(rows);
            Test.startTest();
            List<PW_Portal_Session__c> active = PW_IdentitySystem.activeSessionsByDigest(digests);
            Assert.areEqual(1, Limits.getQueries(), 'One query reads all 200 with their devices');
            Test.stopTest();
            Assert.areEqual(200, active.size(), 'All 200 kiosk sessions are active');
            Assert.isTrue(active[0].PW_Kiosk_Device__r.PW_Active__c, 'Each comes with its device');
        }
    }
}
