/**
 * Tests for PW_KioskDevicesService (KSK-001): staff register, list, and retire kiosks in user mode,
 * with the refusals and the 200-kiosk bulk case.
 */
@IsTest(testFor='ApexClass:PW_KioskDevicesService')
private class PW_KioskDevicesServiceTest {
    private static PW_IKioskDevicesService service() {
        return PW_KioskServices.devices();
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_KioskDeviceDraftDto draft(String name, Id locationId) {
        PW_KioskDeviceDraftDto result = new PW_KioskDeviceDraftDto();
        result.name = name;
        result.locationId = locationId;
        result.modes = new List<String>{ 'Check-In', 'Waivers', 'Walk-Ins' };
        return result;
    }

    private static Integer deviceCount() {
        return [SELECT COUNT() FROM PW_Kiosk_Device__c WHERE Name != NULL WITH SYSTEM_MODE];
    }

    @IsTest
    static void registerSavesOnlyDigestsAndMakesALink() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_Location__c north = PW_TestDataFactoryPrograms.location().put('Name', 'North Warehouse').insertOne();
            PW_KioskSetupResultDto result = service().registerDevice(draft(' Front Desk Tablet ', north.Id));

            String deviceKey = result.kioskUrl.substringAfter('#');
            Assert.isTrue(result.kioskUrl.contains(PW_KioskDevicesService.KIOSK_PATH), 'The key follows the #');
            Assert.areEqual(PW_KioskDevicesService.UNLOCK_DIGITS, result.unlockCode.length(), 'An 8-digit code');
            PW_Kiosk_Device__c saved = [
                SELECT
                    Name,
                    PW_Location__c,
                    PW_Kiosk_Mode__c,
                    PW_Active__c,
                    PW_Paired_By__c,
                    PW_Paired_On__c,
                    PW_Device_Digest__c,
                    PW_Unlock_Digest__c,
                    PW_Unlocked_On__c
                FROM PW_Kiosk_Device__c
                WHERE Id = :result.deviceId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Front Desk Tablet', saved.Name, 'The name, trimmed');
            Assert.areEqual(north.Id, saved.PW_Location__c, 'At North Warehouse');
            Assert.areEqual('Check-In;Waivers;Walk-Ins', saved.PW_Kiosk_Mode__c, 'With its modes');
            Assert.isTrue(saved.PW_Active__c, 'Active');
            Assert.areEqual(staff.Id, saved.PW_Paired_By__c, 'Paired by the coordinator');
            Assert.isNotNull(saved.PW_Paired_On__c, 'Paired On is stamped');
            Assert.isNull(saved.PW_Unlocked_On__c, 'Not unlocked yet');
            Assert.areEqual(PW_Digest.sha256Hex(deviceKey), saved.PW_Device_Digest__c, 'The device key digest');
            Assert.areEqual(PW_Digest.sha256Hex(result.unlockCode), saved.PW_Unlock_Digest__c, 'The code digest');
            String stored = JSON.serialize(saved);
            Assert.isFalse(stored.contains(deviceKey), 'The device key is not stored');
            Assert.isFalse(stored.contains('"' + result.unlockCode + '"'), 'The code is not stored');
        }
    }

    @IsTest
    static void anIncompleteDraftIsRefused() {
        System.runAs(coordinator()) {
            PW_Location__c north = PW_TestDataFactoryPrograms.location().insertOne();
            List<PW_KioskDeviceDraftDto> drafts = new List<PW_KioskDeviceDraftDto>{ null };
            for (Integer index = 0; index < 6; index++) {
                drafts.add(draft('Tablet', north.Id));
            }
            drafts[1].name = ' ';
            drafts[2].locationId = null;
            drafts[3].modes = new List<String>();
            drafts[4].modes = new List<String>{ 'Sell Snacks' };
            drafts[5].name = 'x'.repeat(81);
            drafts[6].deviceId = north.Id;
            for (PW_KioskDeviceDraftDto item : drafts) {
                try {
                    service().registerDevice(item);
                    Assert.fail('Refused: ' + JSON.serialize(item));
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'Refused as a validation error');
                }
            }
            Assert.areEqual(0, deviceCount(), 'No kiosk is saved');
        }
    }

    @IsTest
    static void aUserWithoutPortwoodAccessRegistersNothing() {
        PW_Location__c north = PW_TestDataFactoryPrograms.location().insertOne();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            try {
                service().registerDevice(draft('Back Door Tablet', north.Id));
                Assert.fail('Refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'The save is refused');
            }
        }
        Assert.areEqual(0, deviceCount(), 'No kiosk is saved');
    }

    @IsTest
    static void registeringWith200KiosksOnFileStaysInsideItsBudget() {
        System.runAs(coordinator()) {
            PW_Location__c north = PW_TestDataFactoryPrograms.location().insertOne();
            PW_TestDataFactoryOperations.kioskDevice().put('PW_Location__c', north.Id).insertMany(200);
            Test.startTest();
            service().registerDevice(draft('Tablet 201', north.Id));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.isTrue(queries <= 2, 'At most 2 queries, used ' + queries);
            Assert.areEqual(2, statements, 'The user-mode save and the pairing stamp');
            Assert.areEqual(201, deviceCount(), 'Tablet 201 is saved');
        }
    }

    @IsTest
    static void settingAKioskUpAgainMakesANewCodeThatWorks() {
        System.runAs(coordinator()) {
            PW_Location__c north = PW_TestDataFactoryPrograms.location().insertOne();
            PW_KioskSetupResultDto first = service().registerDevice(draft('Tablet', north.Id));
            Database.update(
                new PW_Kiosk_Device__c(Id = first.deviceId, PW_Unlocked_On__c = Datetime.now()),
                AccessLevel.SYSTEM_MODE
            );
            PW_KioskDeviceDraftDto again = draft('Tablet', north.Id);
            again.deviceId = first.deviceId;
            PW_KioskSetupResultDto second = service().registerDevice(again);
            PW_Kiosk_Device__c saved = [
                SELECT PW_Unlocked_On__c, PW_Unlock_Digest__c
                FROM PW_Kiosk_Device__c
                WHERE Id = :first.deviceId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(first.deviceId, second.deviceId, 'The same kiosk');
            Assert.isNull(saved.PW_Unlocked_On__c, 'The new code is unused');
            Assert.areEqual(PW_Digest.sha256Hex(second.unlockCode), saved.PW_Unlock_Digest__c, 'The new code');
            Assert.areEqual(1, deviceCount(), 'No second kiosk');
        }
    }

    @IsTest
    static void listDevicesShowsEachKioskWithoutSecrets() {
        System.runAs(coordinator()) {
            PW_Location__c north = PW_TestDataFactoryPrograms.location().put('Name', 'North Warehouse').insertOne();
            PW_Location__c south = PW_TestDataFactoryPrograms.location().put('Name', 'South Pantry').insertOne();
            Datetime seen = Datetime.now().addMinutes(-10);
            PW_TestDataFactoryOperations.kioskDevice()
                .put('Name', 'Front Desk Tablet')
                .put('PW_Location__c', north.Id)
                .put('PW_Last_Seen_At__c', seen)
                .put('PW_Device_Digest__c', PW_Digest.sha256Hex('front'))
                .insertOne();
            PW_TestDataFactoryOperations.kioskDevice()
                .put('Name', 'Old Tablet')
                .put('PW_Location__c', south.Id)
                .put('PW_Active__c', false)
                .insertOne();

            List<PW_KioskDeviceViewDto> views = service().listDevices();
            Assert.areEqual(2, views.size(), 'Both kiosks');
            Assert.areEqual('Front Desk Tablet', views[0].name, 'By name');
            Assert.areEqual('North Warehouse', views[0].locationName, 'With its place');
            Assert.areEqual('Active', views[0].status, 'Active');
            Assert.areEqual(seen, views[0].lastUsedAt, 'Last seen');
            Assert.areEqual('Retired', views[1].status, 'Retired');
            Assert.areEqual('South Pantry', views[1].locationName, 'With its place');
            Assert.isFalse(JSON.serialize(views).contains(PW_Digest.sha256Hex('front')), 'No digest');
        }
    }

    @IsTest
    static void retireTurnsAKioskOffAndRevokesItsSessions() {
        System.runAs(coordinator()) {
            PW_Kiosk_Device__c device = PW_TestDataFactoryOperations.kioskDevice()
                .put('PW_Location__c', PW_TestDataFactoryPrograms.location().insertOne().Id)
                .insertOne();
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Integer index = 0; index < 2; index++) {
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Portal_Session__c.PW_Contact__c => null,
                        PW_Portal_Session__c.PW_Kiosk_Device__c => device.Id,
                        PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_KIOSK
                    }
                );
            }
            PW_TestDataFactory.createPortalSessions(rows);

            Test.startTest();
            PW_KioskDeviceViewDto view = service().retireDevice(device.Id);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual('Retired', view.status, 'Answered as Retired');
            Assert.isFalse(
                [SELECT PW_Active__c FROM PW_Kiosk_Device__c WHERE Id = :device.Id WITH SYSTEM_MODE].PW_Active__c,
                'Turned off'
            );
            Assert.areEqual(
                2,
                [SELECT COUNT() FROM PW_Portal_Session__c WHERE PW_Revoked__c = TRUE WITH SYSTEM_MODE],
                'Both sessions are revoked'
            );
            Assert.isTrue(queries <= 2, 'At most 2 queries, used ' + queries);
            Assert.isTrue(statements <= 2, 'At most 2 DML statements, used ' + statements);
        }
    }

    @IsTest
    static void retireRefusesAnIdThatIsNotAKiosk() {
        System.runAs(coordinator()) {
            for (Id deviceId : new List<Id>{ PW_RestTestSupport.ids(1)[0], null }) {
                try {
                    service().retireDevice(deviceId);
                    Assert.fail('Refused');
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Not_Found', error.getLabelKey(), 'Refused as not found');
                }
            }
        }
    }

    @IsTest
    static void aCoordinatorRetiresAKioskSomeoneElseMade() {
        User maker = coordinator();
        User other = coordinator();
        PW_Kiosk_Device__c device;
        System.runAs(maker) {
            device = PW_TestDataFactoryOperations.kioskDevice()
                .put('PW_Location__c', PW_TestDataFactoryPrograms.location().insertOne().Id)
                .insertOne();
        }
        System.runAs(other) {
            Test.startTest();
            PW_KioskDeviceViewDto view = service().retireDevice(device.Id);
            Test.stopTest();
            Assert.areEqual('Retired', view.status, 'Answered as Retired');
        }
        PW_Kiosk_Device__c saved = [
            SELECT OwnerId, PW_Active__c
            FROM PW_Kiosk_Device__c
            WHERE Id = :device.Id
            WITH SYSTEM_MODE
        ];
        Assert.isFalse(saved.PW_Active__c, 'Turned off, though another coordinator made it');
        Assert.areEqual(maker.Id, saved.OwnerId, 'Still owned by its maker: nothing was shared');
    }

    @IsTest
    static void retireRefusesAUserWhoCannotEditKiosks() {
        User lead = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Shift_Lead' });
        PW_Kiosk_Device__c device;
        System.runAs(coordinator()) {
            device = PW_TestDataFactoryOperations.kioskDevice()
                .put('PW_Location__c', PW_TestDataFactoryPrograms.location().insertOne().Id)
                .insertOne();
        }
        System.runAs(lead) {
            try {
                service().retireDevice(device.Id);
                Assert.fail('Refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Not_Found', error.getLabelKey(), 'Refused as not found');
            }
        }
        Assert.isTrue(
            [SELECT PW_Active__c FROM PW_Kiosk_Device__c WHERE Id = :device.Id WITH SYSTEM_MODE].PW_Active__c,
            'Still on'
        );
    }

    @IsTest
    static void eventStaffCannotRetireAKioskTheyDoNotOwn() {
        User staff = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Event_Staff' });
        PW_Kiosk_Device__c device;
        System.runAs(coordinator()) {
            device = PW_TestDataFactoryOperations.kioskDevice()
                .put('PW_Location__c', PW_TestDataFactoryPrograms.location().insertOne().Id)
                .insertOne();
        }
        System.runAs(staff) {
            try {
                service().retireDevice(device.Id);
                Assert.fail('Refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Not_Found', error.getLabelKey(), 'Not found: not theirs to read');
            }
        }
    }
}
