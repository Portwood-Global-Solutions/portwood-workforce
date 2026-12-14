/**
 * Tests for PW_KioskDevicesSelector: reads run in user mode.
 */
@IsTest(testFor='ApexClass:PW_KioskDevicesSelector')
private class PW_KioskDevicesSelectorTest {
    @IsTest
    static void aCoordinatorReadsKiosks() {
        User staff = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
        System.runAs(staff) {
            PW_Kiosk_Device__c device = PW_TestDataFactoryOperations.kioskDevice()
                .put('PW_Location__c', PW_TestDataFactoryPrograms.location().insertOne().Id)
                .insertOne();
            PW_KioskDevicesSelector selector = new PW_KioskDevicesSelector();
            Assert.areEqual(1, selector.allDevices().size(), 'The kiosk');
            Assert.areEqual(device.Id, selector.deviceById(device.Id).Id, 'By Id');
            Assert.isNull(selector.deviceById(PW_RestTestSupport.ids(1)[0]), 'No such kiosk');
        }
    }

    @IsTest
    static void aUserWithoutAccessReadsNothing() {
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            try {
                new PW_KioskDevicesSelector().allDevices();
                Assert.fail('User mode refuses an object the user cannot read');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'The query is refused');
            }
        }
    }
}
