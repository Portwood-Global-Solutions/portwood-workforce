/**
 * Tests for the queries of the Wizard part of the Setup service (SET-001), run in user mode as a
 * Portwood admin.
 */
@IsTest(testFor='ApexClass:PW_SetupWizardSelector')
private class PW_SetupWizardSelectorTest {
    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    private static Id fakeSenderId() {
        String prefix = OrgWideEmailAddress.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
        return Id.valueOf(prefix + '0'.repeat(11) + '1');
    }

    @IsTest
    static void readsPortwoodSettingsWithEveryField() {
        System.runAs(admin()) {
            PW_SetupWizardSelector selector = new PW_SetupWizardSelector();
            List<String> fieldNames = selector.settingsFieldNames();
            PW_Settings__mdt cached = selector.defaultSettings();
            PW_Settings__mdt saved = selector.settingsForSave();

            Assert.isTrue(
                fieldNames.contains('PW_Org_Display_Name__c'),
                'The field list should name the settings fields'
            );
            Assert.isFalse(fieldNames.contains('MasterLabel'), 'The field list should hold only Portwood fields');
            Assert.areEqual(
                cached == null,
                saved == null,
                'The cache and the query should agree on the Default record'
            );
            if (saved != null) {
                Assert.areEqual(cached.PW_Identity_Mode__c, saved.PW_Identity_Mode__c, 'Both reads should match');
                Assert.isNotNull(saved.MasterLabel, 'The record label should be read');
            }
        }
    }

    @IsTest
    static void findsActiveProgramsWaiversAndSampleData() {
        User adminUser = admin();
        System.runAs(adminUser) {
            PW_SetupWizardSelector selector = new PW_SetupWizardSelector();
            Assert.isFalse(selector.hasActiveProgram(), 'There is no program yet');
            Assert.isFalse(selector.hasSampleData(), 'There is no sample data yet');
            Assert.isFalse(selector.hasActiveWaiver(), 'There is no waiver yet');
        }
        PW_TestDataFactoryPrograms.program().put('PW_Status__c', 'Active').insertOne();
        PW_TestDataFactoryPrograms.program()
            .put('PW_Status__c', 'Draft')
            .put('PW_Seed_Ref__c', 'sample-program-1')
            .insertOne();
        PW_TestDataFactoryCompliance.waiverTemplate().put('PW_Status__c', 'Active').insertOne();
        System.runAs(adminUser) {
            PW_SetupWizardSelector selector = new PW_SetupWizardSelector();
            Assert.isTrue(selector.hasActiveProgram(), 'The Active program should count');
            Assert.isTrue(selector.hasSampleData(), 'The sample program should count');
            Assert.isTrue(selector.hasActiveWaiver(), 'The Active waiver should count');
        }
    }

    @IsTest
    static void readsSetupRecords() {
        User adminUser = admin();
        User coordinator = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        System.runAs(adminUser) {
            PW_SetupWizardSelector selector = new PW_SetupWizardSelector();
            Assert.isNotNull(selector.hasPortalSite(), 'The portal check should answer');
            Assert.isTrue(
                selector.hasGroupAssignment(new Set<String>{ 'PW_Coordinator' }),
                'The coordinator holds a group'
            );
            Assert.isFalse(
                selector.hasSenderAddress('nobody@example.invalid'),
                'An unknown sender should not be found'
            );
            Assert.isNull(selector.senderAddress(fakeSenderId()), 'An unknown sender Id should not be found');

            List<PermissionSetGroup> groups = selector.groupsByName(new Set<String>{ 'PW_Coordinator', 'PW_Admin' });
            Assert.areEqual(2, groups.size(), 'Both groups should be found');
            Assert.areEqual(
                2,
                selector.activeStaffUsers(new Set<Id>{ adminUser.Id, coordinator.Id }).size(),
                'Both staff users are active'
            );
            Set<Id> groupIds = new Map<Id, PermissionSetGroup>(groups).keySet();
            List<PermissionSetAssignment> held = selector.groupAssignments(new Set<Id>{ coordinator.Id }, groupIds);
            Assert.areEqual(1, held.size(), 'The coordinator holds one of the groups');
            Assert.areEqual(coordinator.Id, held[0].AssigneeId, 'The assignment should be the coordinator\'s');
        }
    }
}
