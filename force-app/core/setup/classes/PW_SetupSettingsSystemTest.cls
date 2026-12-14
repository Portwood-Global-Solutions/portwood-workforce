/**
 * Tests for PW_SetupSettingsSystem (SET-002): the admin check and the public branding reads.
 */
@IsTest(testFor='ApexClass:PW_SetupSettingsSystem')
private class PW_SetupSettingsSystemTest {
    @IsTest
    static void isPortwoodAdminKnowsAdminsFromCoordinators() {
        User admin = PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
        User coordinator = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        Boolean adminAnswer;
        Boolean coordinatorAnswer;
        System.runAs(coordinator) {
            Test.startTest();
            adminAnswer = PW_SetupSettingsSystem.isPortwoodAdmin(admin.Id);
            coordinatorAnswer = PW_SetupSettingsSystem.isPortwoodAdmin(coordinator.Id);
            Test.stopTest();
        }
        Assert.isTrue(adminAnswer, 'A PW_Admin user is a Portwood admin');
        Assert.isFalse(coordinatorAnswer, 'A coordinator is not a Portwood admin');
    }

    @IsTest
    static void logoPathFindsTheNewestVersionOfTheFile() {
        ContentVersion logo = (ContentVersion) new PW_TestDataFactoryEngine(ContentVersion.SObjectType)
            .setField('Title', 'Logo')
            .setField('PathOnClient', 'logo.png')
            .setField('VersionData', Blob.valueOf('logo'))
            .insertRecords(1)[0];
        Id documentId = [SELECT ContentDocumentId FROM ContentVersion WHERE Id = :logo.Id WITH SYSTEM_MODE]
        .ContentDocumentId;
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            Test.startTest();
            String byDocument = PW_SetupSettingsSystem.logoPath(documentId);
            String byVersion = PW_SetupSettingsSystem.logoPath(logo.Id);
            Test.stopTest();
            Assert.areEqual(
                '/sfc/servlet.shepherd/version/download/' + logo.Id,
                byDocument,
                'The file Id should give its newest version'
            );
            Assert.areEqual(byDocument, byVersion, 'A version Id should give the same path');
        }
        Assert.isNull(PW_SetupSettingsSystem.logoPath(null), 'No logo gives no path');
        Assert.isNull(PW_SetupSettingsSystem.logoPath('not an id'), 'A bad Id gives no path');
        Assert.isNull(PW_SetupSettingsSystem.logoPath(UserInfo.getUserId()), 'An Id that is not a file gives no path');
    }

    @IsTest
    static void giveEnabledNeedsAnActiveNonManualDonationAdapter() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Boolean expected = false;
            for (PW_Provider_Adapter__mdt adapter : PW_Provider_Adapter__mdt.getAll().values()) {
                expected =
                    expected ||
                    (adapter.PW_Slot__c == 'Donation' &&
                    adapter.PW_Active__c &&
                    adapter.PW_Kind__c != 'Manual');
            }
            Assert.areEqual(
                expected,
                PW_SetupSettingsSystem.giveEnabled(),
                'Give should be on only for an active non-manual Donation adapter'
            );
            Assert.isNotNull(
                PW_SetupSettingsSystem.defaultSettings(),
                'The Default Portwood Settings record should be there'
            );
        }
    }
}
