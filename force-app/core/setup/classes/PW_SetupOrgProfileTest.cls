/**
 * Tests for the organization profile Set up Portwood saves (SET-001): the answers it checks, the
 * logo file, and the Portwood Settings deployment.
 */
@IsTest(testFor='ApexClass:PW_SetupOrgProfile')
private class PW_SetupOrgProfileTest {
    /** Captures the settings deployment instead of starting it. */
    private class FakeDeployer implements PW_SetupOrgProfile.Deployer {
        Metadata.DeployContainer container;

        /**
         * Keeps the container.
         * @param container the records to deploy
         * @return a stand-in deployment Id
         */
        public Id deploy(Metadata.DeployContainer container) {
            this.container = container;
            return UserInfo.getUserId();
        }
    }

    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    private static PW_OrgProfileInputDto profile() {
        PW_OrgProfileInputDto input = new PW_OrgProfileInputDto();
        input.organizationName = '  Riverside Food Bank ';
        input.timeZone = 'Europe/London';
        input.logo = new PW_FileInputDto();
        input.logo.fileName = ' Riverside.Logo.JPG ';
        input.logo.fileBase64 = EncodingUtil.base64Encode(Blob.valueOf('picture'));
        return input;
    }

    @IsTest
    static void buildsTheLogoFileAndTheSettingsRecord() {
        FakeDeployer deployer = new FakeDeployer();
        PW_SetupOrgProfile.deployer = deployer;
        PW_Settings__mdt current = new PW_Settings__mdt(MasterLabel = 'Default', PW_Identity_Mode__c = 'Large');
        System.runAs(admin()) {
            PW_SetupOrgProfile profile = new PW_SetupOrgProfile(profile());
            ContentVersion file = profile.logoFile();
            Assert.areEqual('Riverside.Logo', file.Title, 'The file title drops only the last extension');
            Assert.areEqual('Riverside.Logo.JPG', file.PathOnClient, 'The file keeps its name');
            Assert.areEqual('picture', file.VersionData.toString(), 'The file holds the picture');

            Id deploymentId = profile.deploy(
                current,
                new List<String>{ 'PW_Org_Display_Name__c', 'PW_Identity_Mode__c' }
            );
            Assert.areEqual(UserInfo.getUserId(), deploymentId, 'The deployment Id comes back');
        }
        Metadata.CustomMetadata record = (Metadata.CustomMetadata) deployer.container.getMetadata()[0];
        Assert.areEqual('Default', record.label, 'The record keeps its label');
        Assert.areEqual('Riverside Food Bank', record.values[0].value, 'The name is trimmed');
        Assert.areEqual('Large', record.values[1].value, 'A value the profile does not change is kept');
    }

    @IsTest
    static void aProfileWithNoLogoHasNoFile() {
        PW_OrgProfileInputDto input = profile();
        input.logo = null;
        System.runAs(admin()) {
            Assert.isNull(new PW_SetupOrgProfile(input).logoFile(), 'No logo, no file');
        }
    }

    @IsTest
    static void aFailedSettingsDeploymentIsLogged() {
        Metadata.DeployResult failed = new Metadata.DeployResult();
        failed.status = Metadata.DeployStatus.FAILED;
        failed.errorMessage = 'Bad value';
        Metadata.DeployResult worked = new Metadata.DeployResult();
        worked.status = Metadata.DeployStatus.SUCCEEDED;
        System.runAs(admin()) {
            Test.startTest();
            new PW_SetupOrgProfile.DeployLogger().handleResult(failed, null);
            new PW_SetupOrgProfile.DeployLogger().handleResult(worked, null);
            Test.stopTest();
        }
        Assert.areEqual(0, PW_ErrorLog.droppedCount(), 'The failed deployment should be logged, not dropped');
    }
}
