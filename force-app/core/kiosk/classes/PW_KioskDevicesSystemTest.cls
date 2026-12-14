/**
 * Guest tests for PW_KioskDevicesSystem (KSK-001): a tablet unlocks through PW_GuestKioskResource
 * as a user with no Portwood access, the session it gets is a kiosk identity bound to its device,
 * and locked, used, retired, and rate-limited tries are refused.
 */
@IsTest(testFor='ApexClass:PW_KioskDevicesSystem, ApexClass:PW_KioskDevicesService')
private class PW_KioskDevicesSystemTest {
    private static final String DEVICE_KEY = 'kiosk-device-key-for-tests-0123456789abcdef';
    private static final String CODE = '12345678';
    private static final String PATH = '/portwood/v1/kiosk/unlockKiosk';

    private static User guest() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_Kiosk_Device__c kiosk(Map<String, Object> changes) {
        PW_Location__c north = PW_TestDataFactoryPrograms.location().put('Name', 'North Warehouse').insertOne();
        PW_TestDataFactoryOperations.KioskDeviceBuilder builder = PW_TestDataFactoryOperations.kioskDevice()
            .put('Name', 'Front Desk Tablet')
            .put('PW_Location__c', north.Id)
            .put('PW_Kiosk_Mode__c', 'Check-In;Waivers')
            .put('PW_Active__c', true)
            .put('PW_Device_Digest__c', PW_Digest.sha256Hex(DEVICE_KEY))
            .put('PW_Unlock_Digest__c', PW_Digest.sha256Hex(CODE))
            .put('PW_Paired_On__c', Datetime.now().addHours(-1));
        for (String field : changes.keySet()) {
            builder.put(field, changes.get(field));
        }
        PW_KioskIdentity.kioskOnOverride = true;
        return builder.insertOne();
    }

    private static RestResponse unlock(String deviceKey, String code, String network) {
        PW_RestTestSupport.prepare(
            PATH,
            new Map<String, Object>{
                'request' => new Map<String, Object>{ 'deviceKey' => deviceKey, 'unlockCode' => code }
            }
        );
        RestContext.request.remoteAddress = network;
        PW_GuestKioskResource.handle();
        return RestContext.response;
    }

    private static Integer sessionCount() {
        return [SELECT COUNT() FROM PW_Portal_Session__c WHERE PW_Session_Digest__c != NULL WITH SYSTEM_MODE];
    }

    @IsTest
    static void aTabletUnlocksIntoAKioskSessionBoundToItsDevice() {
        PW_Kiosk_Device__c device = kiosk(new Map<String, Object>());
        RestResponse response;
        System.runAs(guest()) {
            response = unlock(DEVICE_KEY, CODE, '203.0.113.5');
        }
        Assert.areEqual(200, response.statusCode, response.responseBody.toString());
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(response.responseBody.toString());
        Assert.areEqual(
            new Set<String>{ 'sessionKey', 'deviceName', 'locationName', 'modes', 'expiresAt' },
            body.keySet(),
            'Only the KioskSessionInfo fields'
        );
        Assert.areEqual('Front Desk Tablet', body.get('deviceName'), 'The kiosk');
        Assert.areEqual('North Warehouse', body.get('locationName'), 'Its place');
        String sessionKey = (String) body.get('sessionKey');

        PW_Portal_Session__c session = [
            SELECT PW_Mode__c, PW_Kiosk_Device__c, PW_Contact__c, PW_Session_Digest__c, PW_Expires_At__c
            FROM PW_Portal_Session__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(PW_Identity.MODE_KIOSK, session.PW_Mode__c, 'Sign-In Type Kiosk');
        Assert.areEqual(device.Id, session.PW_Kiosk_Device__c, 'Bound to the device');
        Assert.isNull(session.PW_Contact__c, 'No person');
        Assert.areEqual(PW_Digest.sha256Hex(sessionKey), session.PW_Session_Digest__c, 'Only the digest');
        Assert.isTrue(session.PW_Expires_At__c > Datetime.now(), 'It expires later');
        PW_Kiosk_Device__c used = [
            SELECT PW_Unlocked_On__c, PW_Last_Seen_At__c
            FROM PW_Kiosk_Device__c
            WHERE Id = :device.Id
            WITH SYSTEM_MODE
        ];
        Assert.isNotNull(used.PW_Unlocked_On__c, 'The code is used up');
        Assert.isNotNull(used.PW_Last_Seen_At__c, 'Last Seen At is now');

        PW_Identity identity = PW_IdentityResolver.resolve(sessionKey);
        Assert.isTrue(identity.isKiosk(), 'A kiosk identity');
        Assert.areEqual(device.Id, identity.kioskDeviceId, 'For this device');
        try {
            PW_ContractSupport.resolve(sessionKey, new Set<String>{ PW_Identity.SCOPE_SELF });
            Assert.fail('A kiosk cannot act for a person');
        } catch (PW_Exception.NotAuthorizedException error) {
            Assert.isNotNull(error.getMessage(), 'Refused');
        }
    }

    @IsTest
    static void wrongUnknownAndUsedCodesAllAnswerLocked() {
        kiosk(new Map<String, Object>());
        Id usedDevice = kiosk(
                new Map<String, Object>{
                    'PW_Device_Digest__c' => PW_Digest.sha256Hex('used-key'),
                    'PW_Unlocked_On__c' => Datetime.now()
                }
            )
            .Id;
        System.runAs(guest()) {
            List<RestResponse> answers = new List<RestResponse>{
                unlock(DEVICE_KEY, '000000', '203.0.113.1'),
                unlock('no-such-device-key', CODE, '203.0.113.2'),
                unlock('used-key', CODE, '203.0.113.3'),
                unlock(null, null, '203.0.113.4')
            };
            for (RestResponse answer : answers) {
                Assert.areEqual(400, answer.statusCode, 'Refused');
                Assert.areEqual('PW_Error_Ksk_Locked', PW_RestTestSupport.labelOf(answer), 'Locked, the same way');
            }
        }
        Assert.areEqual(0, sessionCount(), 'No session is saved');
        Assert.isNotNull(usedDevice, 'The used kiosk exists');
    }

    @IsTest
    static void kiosksTurnedOffInSettingsStayLocked() {
        kiosk(new Map<String, Object>());
        PW_KioskIdentity.kioskOnOverride = false;
        System.runAs(guest()) {
            RestResponse answer = unlock(DEVICE_KEY, CODE, '203.0.113.9');
            Assert.areEqual('PW_Error_Ksk_Locked', PW_RestTestSupport.labelOf(answer), 'Locked');
        }
        Assert.areEqual(0, sessionCount(), 'No session is saved');
    }

    @IsTest
    static void aRetiredKioskAnswersRetiredOnlyWithTheRightCode() {
        kiosk(new Map<String, Object>{ 'PW_Active__c' => false });
        System.runAs(guest()) {
            Assert.areEqual(
                'PW_Error_Ksk_Retired',
                PW_RestTestSupport.labelOf(unlock(DEVICE_KEY, CODE, '203.0.113.6')),
                'Turned off'
            );
            Assert.areEqual(
                'PW_Error_Ksk_Locked',
                PW_RestTestSupport.labelOf(unlock(DEVICE_KEY, '000000', '203.0.113.7')),
                'A wrong code says nothing more'
            );
        }
        Assert.areEqual(0, sessionCount(), 'No session is saved');
    }

    @IsTest
    static void tooManyTriesAnswer429AndKeepOnlyDigests() {
        kiosk(new Map<String, Object>());
        System.runAs(guest()) {
            for (Integer index = 0; index < 5; index++) {
                unlock(DEVICE_KEY, '0000000' + index, '198.51.100.' + index);
            }
            RestResponse answer = unlock(DEVICE_KEY, CODE, '198.51.100.9');
            Assert.areEqual(429, answer.statusCode, 'Rate limited per device key');
            Assert.areEqual('PW_Error_Rate_Limited', PW_RestTestSupport.labelOf(answer), 'Too many tries');
        }
        Assert.areEqual(0, sessionCount(), 'No session is saved');
        String buckets = JSON.serialize([SELECT PW_Bucket_Digest__c FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE]);
        Assert.isFalse(buckets.contains(DEVICE_KEY), 'No device key');
        Assert.isFalse(buckets.contains('198.51.100'), 'No address');
    }

    @IsTest
    static void retiringAKioskEndsItsSession() {
        User staff = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
        PW_Kiosk_Device__c device;
        System.runAs(staff) {
            device = kiosk(new Map<String, Object>());
        }
        String sessionKey;
        System.runAs(guest()) {
            RestResponse response = unlock(DEVICE_KEY, CODE, '203.0.113.8');
            sessionKey = (String) ((Map<String, Object>) JSON.deserializeUntyped(response.responseBody.toString()))
                .get('sessionKey');
        }
        System.runAs(staff) {
            PW_KioskServices.devices().retireDevice(device.Id);
        }
        try {
            PW_IdentityResolver.resolve(sessionKey);
            Assert.fail('A retired kiosk session no longer works');
        } catch (PW_Exception.NotAuthorizedException error) {
            Assert.isNotNull(error.getMessage(), 'Refused');
        }
    }
}
