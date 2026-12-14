/**
 * Tests for the Wizard part of the Setup service (SET-001): where Set up Portwood stands, the
 * organization profile, step checks, Portwood permission set groups, and sample data.
 */
@IsTest(testFor='ApexClass:PW_SetupWizardService')
private class PW_SetupWizardServiceTest {
    private static final String TIME_ZONE = 'America/Chicago';
    private static final String SENDER = 'volunteer@example.org';
    private static final String PNG_BASE64 = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';

    /** Stands in for setup records a test cannot create: settings values, the site, and senders. */
    private class FakeSelector extends PW_SetupWizardSelector {
        PW_Settings__mdt settings;
        Boolean portal = false;
        PW_Settings__mdt saved;
        OrgWideEmailAddress sender;

        public override PW_Settings__mdt defaultSettings() {
            return settings;
        }
        public override PW_Settings__mdt settingsForSave() {
            return saved;
        }
        public override Boolean hasPortalSite() {
            return portal;
        }
        public override OrgWideEmailAddress senderAddress(Id addressId) {
            return sender;
        }
        public override Boolean hasSenderAddress(String address) {
            return sender?.Address == address;
        }
    }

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

    /**
     * Stands in for the Chapters sharing service: keeps the chapters, or fails with a label. Tests
     * about assignments use it too, because the live service enqueues a members job from the
     * wizard's own Queueable, and tests allow only one level of Queueables.
     */
    private class FakeSharing implements PW_IChaptersSharingService {
        List<Id> chapterIds;

        /**
         * Keeps the chapters.
         * @param chapterIds the chapters
         * @return how many chapters
         */
        public Integer recalculateSharing(List<Id> chapterIds) {
            this.chapterIds = chapterIds;
            return chapterIds.size();
        }

        /**
         * Not used here.
         * @param recordIds the records
         * @return nothing
         */
        public Integer shareChapterRecords(List<Id> recordIds) {
            return null;
        }

        /**
         * Not used here.
         * @param recordIds the records
         * @return nothing
         */
        public Integer queueSharing(List<Id> recordIds) {
            return null;
        }
    }

    /**
     * Makes a staff user with one Portwood group, or with none.
     * @param groupName the group's API name, or null
     * @return the saved user
     */
    private static User user(String groupName) {
        Set<String> groups = new Set<String>{ groupName };
        groups.remove(null);
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>(groups));
    }

    private static Id fakeSenderId() {
        String prefix = OrgWideEmailAddress.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
        return Id.valueOf(prefix + '0'.repeat(11) + '1');
    }

    private static FakeSelector riverside() {
        FakeSelector selector = new FakeSelector();
        selector.settings = new PW_Settings__mdt(
            PW_Org_Display_Name__c = 'Riverside Food Bank',
            PW_Identity_Mode__c = 'Small'
        );
        return selector;
    }

    private static FakeDeployer fakeDeployer() {
        FakeDeployer deployer = new FakeDeployer();
        PW_SetupOrgProfile.deployer = deployer;
        return deployer;
    }

    private static PW_OrgProfileInputDto profile() {
        PW_OrgProfileInputDto input = new PW_OrgProfileInputDto();
        input.organizationName = 'Riverside Food Bank';
        input.identityMode = 'Small';
        input.timeZone = TIME_ZONE;
        return input;
    }

    private static PW_OrgProfileInputDto profileWithLogo(String fileName, String base64) {
        PW_OrgProfileInputDto input = profile();
        input.logo = new PW_FileInputDto();
        input.logo.fileName = fileName;
        input.logo.fileBase64 = base64;
        return input;
    }

    private static PW_PermissionAssignmentDto assignment(Id userId, String groupName) {
        PW_PermissionAssignmentDto item = new PW_PermissionAssignmentDto();
        item.userId = userId;
        item.groupName = groupName;
        return item;
    }

    private static Map<String, Object> deployedValues(FakeDeployer deployer) {
        Metadata.CustomMetadata record = (Metadata.CustomMetadata) deployer.container.getMetadata()[0];
        Map<String, Object> values = new Map<String, Object>{ 'fullName' => record.fullName, 'label' => record.label };
        for (Metadata.CustomMetadataValue value : record.values) {
            values.put(value.field, value.value);
        }
        return values;
    }

    private static Integer groupAssignments(Id userId) {
        return [
            SELECT COUNT()
            FROM PermissionSetAssignment
            WHERE AssigneeId = :userId AND PermissionSetGroupId != NULL
            WITH SYSTEM_MODE
        ];
    }

    /**
     * Calls one operation and answers the error it threw, or null.
     * @param service the service
     * @param operation the operation's name
     * @param input its input
     * @return the error, or null when the call returned
     */
    private static Exception attempt(PW_SetupWizardService service, String operation, Object input) {
        try {
            switch on operation {
                when 'getSetupStatus' {
                    service.getSetupStatus();
                }
                when 'saveOrgProfile' {
                    service.saveOrgProfile((PW_OrgProfileInputDto) input);
                }
                when 'verifySetupStep' {
                    service.verifySetupStep((String) input);
                }
                when 'listStaffUsers' {
                    service.listStaffUsers();
                }
                when 'assignPermissions' {
                    service.assignPermissions((List<PW_PermissionAssignmentDto>) input);
                }
                when else {
                    service.loadSampleData((String) input);
                }
            }
        } catch (Exception error) {
            return error;
        }
        return null;
    }

    private static void assertRefused(String labelKey, Exception error) {
        Assert.isInstanceOfType(
            error,
            PW_Exception.class,
            'The call should be refused with a Portwood error: ' + error
        );
        Assert.areEqual(labelKey, ((PW_Exception) error).getLabelKey(), 'The refusal should carry ' + labelKey);
    }

    private static PW_SetupStepStatusDto step(PW_SetupStatusDto status, String stepKey) {
        return status.steps[PW_SetupWizardService.STEPS.indexOf(stepKey)];
    }

    @IsTest
    static void getSetupStatusShowsWhereSetupStands() {
        PW_TestDataFactoryPrograms.program().put('Name', 'Food Rescue').put('PW_Status__c', 'Active').insertOne();
        PW_TestDataFactoryCompliance.waiverTemplate()
            .put('Name', 'Adult Waiver')
            .put('PW_Status__c', 'Active')
            .insertOne();
        System.runAs(user('PW_Admin')) {
            Test.startTest();
            PW_SetupStatusDto status = new PW_SetupWizardService(riverside()).getSetupStatus();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual('Small', status.identityMode, 'The status should carry the sign-in mode');
            Assert.areEqual(
                PW_SetupWizardService.STEPS.size(),
                status.steps.size(),
                'There should be one entry per step'
            );
            Integer done = JSON.serialize(status.steps).countMatches('"done":true');
            for (Integer i = 0; i < status.steps.size(); i++) {
                Assert.areEqual(PW_SetupWizardService.STEPS[i], status.steps[i].stepKey, 'Steps should come in order');
                Assert.isTrue(
                    status.steps[i].labelKey.startsWith('setupWizard.step.'),
                    'Each step should carry a labelKey'
                );
                Assert.isNotNull(status.steps[i].checkedAt, 'Each step should say when it was checked');
            }
            Assert.isTrue(step(status, 'Organization').done, 'The organization step should be done');
            Assert.isTrue(step(status, 'FirstProgram').done, 'The first program step should be done');
            Assert.isTrue(step(status, 'FirstWaiver').done, 'The first waiver step should be done');
            Assert.isFalse(step(status, 'Portal').done, 'The portal step should not be done');
            Assert.isFalse(step(status, 'Sender').done, 'The sender step should not be done');
            Assert.areEqual(
                '/lightning/setup/NetworkSettings/home',
                step(status, 'Portal').setupUrl,
                'Portal should open Digital Experiences'
            );
            Assert.isNull(step(status, 'Organization').setupUrl, 'A done step needs no Setup link');
            Assert.areEqual(
                (done * 100) / 10,
                status.percentComplete,
                'percentComplete should be the share of done steps, rounded down'
            );
            Assert.isNull(status.portalUrl, 'There is no portal address without a portal site');
            Assert.isTrue(queries <= 7, 'getSetupStatus should stay within 7 queries, used ' + queries);
            Assert.areEqual(0, dml, 'getSetupStatus should change nothing');
        }
    }

    @IsTest
    static void getSetupStatusCountsThePortalAndSampleData() {
        PW_TestDataFactoryPrograms.program()
            .put('PW_Status__c', 'Draft')
            .put('PW_Seed_Ref__c', 'sample-program-1')
            .insertOne();
        FakeSelector selector = riverside();
        selector.portal = true;
        selector.settings.PW_Sender_Email__c = SENDER;
        PW_SetupWizardService.docGenClass = 'PW_SetupWizardService';
        System.runAs(user('PW_Admin')) {
            PW_SetupStatusDto status = new PW_SetupWizardService(selector).getSetupStatus();

            Assert.isTrue(step(status, 'Portal').done, 'The portal step should be done once the site is there');
            Assert.isNull(step(status, 'Portal').setupUrl, 'A done step needs no Setup link');
            Assert.isTrue(step(status, 'Sender').done, 'The sender step should be done once an address is saved');
            Assert.isTrue(step(status, 'SampleData').done, 'The sample data step should be done once it is loaded');
            Assert.isTrue(step(status, 'Documents').done, 'The documents step should be done when DocGen is there');
            Assert.isFalse(step(status, 'FirstProgram').done, 'A draft program is not a first program');
            Assert.areEqual(PW_PortalAddress.baseUrl(), status.portalUrl, 'The status should carry the portal address');
        }
    }

    @IsTest
    static void getSetupStatusWithNoSettingsHasNothingDone() {
        System.runAs(user('PW_Admin')) {
            PW_SetupStatusDto status = new PW_SetupWizardService(new FakeSelector()).getSetupStatus();

            Assert.isNull(status.identityMode, 'There is no sign-in mode without settings');
            Assert.isFalse(step(status, 'Organization').done, 'The organization step should not be done');
            Assert.isFalse(step(status, 'SignIn').done, 'The sign-in step should not be done');
            Assert.isFalse(step(status, 'Features').done, 'The features step should not be done');
        }
    }

    @IsTest
    static void setupIsRefusedForACoordinator() {
        User dev = user(null);
        FakeDeployer deployer = fakeDeployer();
        System.runAs(user('PW_Coordinator')) {
            PW_SetupWizardService service = new PW_SetupWizardService(riverside());
            assertRefused(PW_SetupWizardService.LABEL_NOT_ADMIN, attempt(service, 'getSetupStatus', null));
            assertRefused(
                PW_SetupWizardService.LABEL_NOT_ADMIN,
                attempt(service, 'saveOrgProfile', profileWithLogo('logo.png', PNG_BASE64))
            );
            assertRefused(
                PW_SetupWizardService.LABEL_NOT_ADMIN,
                attempt(
                    service,
                    'assignPermissions',
                    new List<PW_PermissionAssignmentDto>{ assignment(dev.Id, 'PW_Admin') }
                )
            );
            assertRefused(PW_SetupWizardService.LABEL_NOT_ADMIN, attempt(service, 'loadSampleData', 'Small'));
            assertRefused(PW_SetupWizardService.LABEL_NOT_ADMIN, attempt(service, 'listStaffUsers', null));
        }
        Assert.isNull(deployer.container, 'No deployment should start');
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion WITH SYSTEM_MODE LIMIT 1000], 'No file should be saved');
        Assert.areEqual(0, groupAssignments(dev.Id), 'Dev should get no group');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Program__c WITH SYSTEM_MODE], 'No program should be made');
    }

    @IsTest
    static void getSetupStatusIsRefusedWithoutAPortwoodPermissionSet() {
        System.runAs(user(null)) {
            Test.startTest();
            Exception error = attempt(new PW_SetupWizardService(), 'getSetupStatus', null);
            Integer queries = Limits.getQueries();
            Test.stopTest();

            assertRefused(PW_SetupWizardService.LABEL_NOT_ADMIN, error);
            Assert.areEqual(0, queries, 'No record should be read');
        }
    }

    @IsTest
    static void saveOrgProfileSavesTheLogoAndDeploysTheSettings() {
        FakeSelector selector = riverside();
        selector.sender = new OrgWideEmailAddress(Id = fakeSenderId(), Address = SENDER);
        FakeDeployer deployer = fakeDeployer();
        PW_OrgProfileInputDto input = profileWithLogo('logo.png', PNG_BASE64);
        input.senderAddressId = selector.sender.Id;
        PW_Settings__mdt before;
        ContentVersion file;
        System.runAs(user('PW_Admin')) {
            before = new PW_SetupWizardSelector().settingsForSave();
            selector.saved = before;
            Test.startTest();
            PW_SettingsSaveResultDto result = new PW_SetupWizardService(selector).saveOrgProfile(input);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(UserInfo.getUserId(), result.deploymentId, 'The answer should carry the deployment Id');
            Assert.isTrue(result.pending, 'The deployment should still be pending');
            Assert.isTrue(queries <= 3, 'saveOrgProfile should stay within 3 queries, used ' + queries);
            Assert.isTrue(dml <= 1, 'saveOrgProfile should stay within 1 DML statement, used ' + dml);
            file = [SELECT Id, Title, PathOnClient FROM ContentVersion WITH USER_MODE LIMIT 1];
        }
        Assert.areEqual('logo', file.Title, 'The logo file should be titled logo');
        Assert.areEqual('logo.png', file.PathOnClient, 'The logo file should keep its name');
        Map<String, Object> values = deployedValues(deployer);
        Assert.areEqual('PW_Settings__mdt.Default', values.get('fullName'), 'The Default record should be deployed');
        Assert.areEqual('Riverside Food Bank', values.get('PW_Org_Display_Name__c'), 'The name should be deployed');
        Assert.areEqual('Small', values.get('PW_Identity_Mode__c'), 'The sign-in mode should be deployed');
        Assert.areEqual(TIME_ZONE, values.get('PW_Default_Time_Zone__c'), 'The time zone should be deployed');
        Assert.areEqual(SENDER, values.get('PW_Sender_Email__c'), 'The sender should be deployed');
        Assert.areEqual(String.valueOf(file.Id), values.get('PW_Logo_File__c'), 'The new file should be the logo');
        Assert.areEqual(
            before?.PW_Hours_Approval_Mode__c,
            values.get('PW_Hours_Approval_Mode__c'),
            'Other settings should keep their values'
        );
    }

    @IsTest
    static void saveOrgProfileWithNoSettingsRecordMakesOne() {
        FakeSelector selector = riverside();
        FakeDeployer deployer = fakeDeployer();
        PW_OrgProfileInputDto input = profile();
        input.identityMode = null;
        System.runAs(user('PW_Admin')) {
            new PW_SetupWizardService(selector).saveOrgProfile(input);
        }
        Map<String, Object> values = deployedValues(deployer);
        Assert.areEqual('Default', values.get('label'), 'A new record should be labeled Default');
        Assert.isNull(values.get('PW_Identity_Mode__c'), 'A blank sign-in mode should not be set');
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion WITH SYSTEM_MODE LIMIT 1000], 'No logo, no file');
    }

    @IsTest
    static void saveOrgProfileRefusesAnswersThatNeedAFix() {
        PW_OrgProfileInputDto blankName = profile();
        blankName.organizationName = ' ';
        PW_OrgProfileInputDto longName = profile();
        longName.organizationName = 'x'.repeat(81);
        PW_OrgProfileInputDto mars = profile();
        mars.timeZone = 'Mars/Olympus';
        PW_OrgProfileInputDto noZone = profile();
        noZone.timeZone = null;
        PW_OrgProfileInputDto badMode = profile();
        badMode.identityMode = 'Everyone';
        PW_OrgProfileInputDto unknownSender = profile();
        unknownSender.senderAddressId = fakeSenderId();
        String tooBig = EncodingUtil.base64Encode(Blob.valueOf('x'.repeat(PW_SetupOrgProfile.MAX_LOGO_BYTES + 1)));
        List<PW_OrgProfileInputDto> inputs = new List<PW_OrgProfileInputDto>{
            null,
            blankName,
            longName,
            mars,
            noZone,
            badMode,
            unknownSender,
            profileWithLogo('logo.svg', PNG_BASE64),
            profileWithLogo(null, PNG_BASE64),
            profileWithLogo('logo.png', null),
            profileWithLogo('logo.png', tooBig)
        };
        FakeDeployer deployer = fakeDeployer();
        System.runAs(user('PW_Admin')) {
            PW_SetupWizardService service = new PW_SetupWizardService(riverside());
            for (PW_OrgProfileInputDto input : inputs) {
                assertRefused(PW_Exception.LABEL_VALIDATION, attempt(service, 'saveOrgProfile', input));
            }
        }
        Assert.isNull(deployer.container, 'No deployment should start');
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion WITH SYSTEM_MODE LIMIT 1000], 'No file should be saved');
    }

    @IsTest
    static void verifySetupStepSaysThePortalWorked() {
        FakeSelector selector = riverside();
        selector.portal = true;
        System.runAs(user('PW_Admin')) {
            Test.startTest();
            PW_SetupCheckResultDto result = new PW_SetupWizardService(selector).verifySetupStep('Portal');
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual('Portal', result.stepKey, 'The answer should name the step');
            Assert.isTrue(result.passed, 'The portal check should pass');
            Assert.areEqual(PW_SetupWizardService.CHECK_PASSED, result.messageKey, 'The message should say it worked');
            Assert.isTrue(queries <= 3, 'verifySetupStep should stay within 3 queries, used ' + queries);
            selector.portal = false;
            PW_SetupCheckResultDto failed = new PW_SetupWizardService(selector).verifySetupStep('Portal');
            Assert.isFalse(failed.passed, 'With no site the portal check should not pass');
            Assert.areEqual(
                'setupWizard.check.portal',
                failed.messageKey,
                'The message should say to turn on Digital Experiences'
            );
        }
    }

    @IsTest
    static void verifySetupStepLooksUpTheSender() {
        FakeSelector selector = riverside();
        selector.settings.PW_Sender_Email__c = SENDER;
        System.runAs(user('PW_Admin')) {
            PW_SetupWizardService service = new PW_SetupWizardService(selector);
            Assert.isFalse(
                service.verifySetupStep('Sender').passed,
                'A sender with no org-wide address should not pass'
            );
            selector.sender = new OrgWideEmailAddress(Address = SENDER);
            Assert.isTrue(service.verifySetupStep('Sender').passed, 'A sender with an org-wide address should pass');
        }
    }

    @IsTest
    static void verifySetupStepRefusesAStepThatDoesNotExist() {
        System.runAs(user('PW_Admin')) {
            PW_SetupWizardService service = new PW_SetupWizardService(riverside());
            assertRefused(PW_Exception.LABEL_VALIDATION, attempt(service, 'verifySetupStep', 'Bogus'));
            Exception noStep = attempt(service, 'verifySetupStep', null);
            Assert.isNotNull(noStep, 'A blank step should be refused');
            assertRefused(PW_Exception.LABEL_VALIDATION, noStep);
        }
    }

    @IsTest
    static void listStaffUsersShowsEachPersonsPortwoodGroups() {
        User devUser = user(null);
        User caraUser = user('PW_Coordinator');
        User inaUser = user(null);
        devUser.FirstName = 'Dev';
        devUser.LastName = 'Shah';
        caraUser.FirstName = 'Cara';
        caraUser.LastName = 'Diaz';
        inaUser.IsActive = false;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            update new List<User>{ devUser, caraUser, inaUser };
        }
        List<PW_StaffUserViewDto> staff;
        Integer queries;
        System.runAs(user('PW_Admin')) {
            Test.startTest();
            staff = new PW_SetupWizardService().listStaffUsers();
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.isTrue(queries <= 2, 'listStaffUsers should stay within 2 SOQL queries, used ' + queries);
        Assert.isTrue(staff.size() <= 200, 'At most 200 people should come back');
        String cara = JSON.serialize(staff).substringAfter('"userId":"' + caraUser.Id + '"').substringBefore('}');
        Assert.isTrue(cara.contains('"groups":["PW_Coordinator"]'), 'Cara should be listed with her group: ' + cara);
        Assert.isTrue(cara.contains('"email":"'), 'Cara should show her email: ' + cara);
        String json = JSON.serialize(staff);
        Assert.isTrue(json.indexOf(caraUser.Id) < json.indexOf(devUser.Id), 'Cara Diaz should come before Dev Shah');
        Assert.isTrue(
            json.substringAfter('"userId":"' + devUser.Id + '"').substringBefore('}').contains('"groups":[]'),
            'Dev should have no Portwood group'
        );
        Assert.isFalse(json.contains(inaUser.Id), 'An inactive user should not be listed');
    }

    @IsTest
    static void assignPermissionsGivesUsersPortwoodGroups() {
        PW_ServiceRegistry.setOverride('PW_ChaptersSharingService', new FakeSharing());
        User cara = user(null);
        User dev = user(null);
        System.runAs(user('PW_Admin')) {
            Test.startTest();
            List<PW_RecordResultDto> results = new PW_SetupWizardService()
                .assignPermissions(
                    new List<PW_PermissionAssignmentDto>{
                        assignment(cara.Id, 'PW_Coordinator'),
                        assignment(dev.Id, 'PW_Shift_Lead')
                    }
                );
            Test.stopTest();

            Assert.areEqual(2, results.size(), 'There should be one result per assignment');
            Assert.isTrue(results[0].success, 'Cara should save: ' + results[0]);
            Assert.isTrue(results[1].success, 'Dev should save: ' + results[1]);
            Assert.areEqual(cara.Id, results[0].recordId, 'Results should name the user, in order');
        }
        Assert.areEqual(
            1,
            [
                SELECT COUNT()
                FROM PermissionSetAssignment
                WHERE AssigneeId = :cara.Id AND PermissionSetGroup.DeveloperName = 'PW_Coordinator'
                WITH SYSTEM_MODE
            ],
            'Cara should have the Coordinator group'
        );
        Assert.areEqual(
            1,
            [
                SELECT COUNT()
                FROM PermissionSetAssignment
                WHERE AssigneeId = :dev.Id AND PermissionSetGroup.DeveloperName = 'PW_Shift_Lead'
                WITH SYSTEM_MODE
            ],
            'Dev should have the Shift Lead group'
        );
    }

    @IsTest
    static void oneUserWhoCannotBeFoundDoesNotStopTheOthers() {
        PW_ServiceRegistry.setOverride('PW_ChaptersSharingService', new FakeSharing());
        User cara = user(null);
        User dev = user(null);
        dev.IsActive = false;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Database.update(dev, AccessLevel.SYSTEM_MODE);
        }
        User held = user('PW_Coordinator');
        System.runAs(user('PW_Admin')) {
            List<PW_RecordResultDto> results = new PW_SetupWizardService()
                .assignPermissions(
                    new List<PW_PermissionAssignmentDto>{
                        assignment(cara.Id, 'PW_Coordinator'),
                        assignment(dev.Id, 'PW_Coordinator'),
                        assignment(null, 'PW_Coordinator'),
                        assignment(held.Id, 'PW_Coordinator'),
                        assignment(cara.Id, 'PW_Coordinator')
                    }
                );

            Assert.isTrue(results[0].success, 'Cara should save');
            Assert.isFalse(results[1].success, 'Dev is inactive');
            Assert.areEqual(
                PW_SetupWizardService.LABEL_NOT_FOUND,
                results[1].errorKey,
                'Dev should fail with Not Found'
            );
            Assert.areEqual(
                PW_SetupWizardService.LABEL_NOT_FOUND,
                results[2].errorKey,
                'A missing user should fail with Not Found'
            );
            Assert.isTrue(results[3].success, 'Someone who already has the group should count as saved');
            Assert.isTrue(results[4].success, 'The same pair twice should count as saved');
        }
        Assert.areEqual(1, groupAssignments(cara.Id), 'Cara should get the group once');
        Assert.areEqual(0, groupAssignments(dev.Id), 'Dev should get no group');
        Assert.areEqual(1, groupAssignments(held.Id), 'The coordinator should keep one group');
    }

    @IsTest
    static void aGroupOutsideThePortwoodGroupsOrTooManyAreRefused() {
        User cara = user(null);
        System.runAs(user('PW_Admin')) {
            PW_SetupWizardService service = new PW_SetupWizardService();
            assertRefused(
                PW_Exception.LABEL_VALIDATION,
                attempt(
                    service,
                    'assignPermissions',
                    new List<PW_PermissionAssignmentDto>{ assignment(cara.Id, 'System_Admin_Everything') }
                )
            );
            assertRefused(
                PW_Exception.LABEL_VALIDATION,
                attempt(service, 'assignPermissions', new List<PW_PermissionAssignmentDto>{ null })
            );
            Assert.areEqual(0, service.assignPermissions(null).size(), 'Nothing in, nothing out');
            List<PW_PermissionAssignmentDto> items = new List<PW_PermissionAssignmentDto>();
            for (Integer i = 0; i <= PW_SetupWizardService.MAX_ASSIGNMENTS; i++) {
                items.add(assignment(cara.Id, 'PW_Coordinator'));
            }
            assertRefused(PW_SetupWizardService.LABEL_TOO_MANY, attempt(service, 'assignPermissions', items));
        }
        Assert.areEqual(0, groupAssignments(cara.Id), 'Cara should get no group');
    }

    @IsTest
    static void give200AssignmentsInOneCall() {
        PW_ServiceRegistry.setOverride('PW_ChaptersSharingService', new FakeSharing());
        List<String> groupNames = new List<String>(PW_SetupWizardService.GROUPS);
        List<User> users = new List<User>();
        for (Integer i = 0; i < 30; i++) {
            users.add(user(null));
        }
        Test.startTest();
        users.addAll(new List<User>{ user(null), user(null), user(null), user(null) });
        User adminUser = user('PW_Admin');
        List<PW_PermissionAssignmentDto> items = new List<PW_PermissionAssignmentDto>();
        for (Integer i = 0; i < PW_SetupWizardService.MAX_ASSIGNMENTS; i++) {
            items.add(assignment(users[i / groupNames.size()].Id, groupNames[Math.mod(i, groupNames.size())]));
        }
        System.runAs(adminUser) {
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            Integer cpuBefore = Limits.getCpuTime();
            List<PW_RecordResultDto> results = new PW_SetupWizardService().assignPermissions(items);
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Integer cpu = Limits.getCpuTime() - cpuBefore;

            Assert.areEqual(200, results.size(), 'There should be 200 results');
            Assert.isFalse(JSON.serialize(results).contains('"success":false'), 'Every assignment should save');
            Assert.isTrue(queries <= 3, 'assignPermissions should stay within 3 queries, used ' + queries);
            Assert.isTrue(dml <= 1, 'assignPermissions should stay within 1 DML statement, used ' + dml);
            Assert.isTrue(cpu <= 800, 'assignPermissions should stay within 800 ms of CPU, used ' + cpu);
        }
        Test.stopTest();
        Assert.areEqual(
            200,
            [
                SELECT COUNT()
                FROM PermissionSetAssignment
                WHERE AssigneeId IN :users AND PermissionSetGroupId != NULL
                WITH SYSTEM_MODE
            ],
            'Each of the 200 assignments should be saved'
        );
    }

    @IsTest
    static void aFailedSaveSaysWhy() {
        System.runAs(user('PW_Admin')) {
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                PW_SetupWizardService.errorKeyOf(StatusCode.INSUFFICIENT_ACCESS_OR_READONLY, 'no'),
                'No access should say so'
            );
            Assert.areEqual(
                PW_Exception.LABEL_UNEXPECTED,
                PW_SetupWizardService.errorKeyOf(StatusCode.DUPLICATE_VALUE, 'twice'),
                'Anything else is unexpected'
            );
        }
    }

    @IsTest
    static void loadSampleDataWaitsForTheSampleDataJob() {
        System.runAs(user('PW_Admin')) {
            PW_SetupWizardService service = new PW_SetupWizardService();
            assertRefused(PW_ContractSupport.LABEL_NOT_IMPLEMENTED, attempt(service, 'loadSampleData', 'Small'));
            assertRefused(PW_Exception.LABEL_VALIDATION, attempt(service, 'loadSampleData', 'Huge'));
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Program__c WITH SYSTEM_MODE], 'No program should be made');
    }

    @IsTest
    static void newGroupHoldersGetChapterSharingRecalculated() {
        User lead = user(null);
        PW_Chapter__c chapter = PW_TestDataFactoryPrograms.chapter().put('PW_Coordinator__c', lead.Id).insertOne();
        FakeSharing sharing = new FakeSharing();
        PW_ServiceRegistry.setOverride('PW_ChaptersSharingService', sharing);
        System.runAs(user('PW_Admin')) {
            Test.startTest();
            List<PW_RecordResultDto> results = new PW_SetupWizardService()
                .assignPermissions(
                    new List<PW_PermissionAssignmentDto>{ assignment(lead.Id, 'PW_Chapter_Coordinator') }
                );
            Test.stopTest();
            Assert.isTrue(results[0].success, 'The chapter coordinator should save');
        }
        Assert.areEqual(new List<Id>{ chapter.Id }, sharing.chapterIds, 'The lead\'s chapter should be recalculated');
    }

    @IsTest
    static void sharingThatIsNotBuiltYetDoesNotFailTheAssignment() {
        User lead = user(null);
        PW_TestDataFactoryPrograms.chapter().put('PW_Coordinator__c', lead.Id).insertOne();
        PW_ServiceRegistry.setOverride('PW_ChaptersSharingService', new PW_ChaptersSharingServiceStub());
        System.runAs(user('PW_Admin')) {
            Test.startTest();
            System.enqueueJob(new PW_SetupWizardService.SharingRecalc(new Set<Id>{ lead.Id }));
            Test.stopTest();
        }
        Assert.areEqual(0, PW_ErrorLog.droppedCount(), 'A Not Implemented answer should pass quietly');
    }
}
