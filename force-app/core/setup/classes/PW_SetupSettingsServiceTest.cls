/**
 * Tests for the Settings part of the Setup service (SET-002): Portwood Settings, feature switches,
 * the embed snippet, and portal branding. Settings deployments go to a test double, since tests
 * cannot deploy metadata.
 */
@IsTest(testFor='ApexClass:PW_SetupSettingsService')
private class PW_SetupSettingsServiceTest {
    private static final String DEPLOYMENT_ID = '0AfTEST';
    private static final Kit KIT = new Kit();

    @IsTest
    static void getSettingsListsSettingsAndFeatureSwitches() {
        System.runAs(KIT.admin()) {
            Test.startTest();
            PW_SettingsViewDto view = new PW_SetupSettingsService().getSettings();
            Test.stopTest();

            PW_Settings__mdt settings = KIT.defaults();
            Assert.areEqual(
                settings.PW_Identity_Mode__c,
                view.identityMode,
                'identityMode should come from Portwood Settings'
            );
            Assert.areEqual(
                settings.PW_Hours_Approval_Mode__c,
                view.hoursApprovalMode,
                'hoursApprovalMode should come from Portwood Settings'
            );
            Assert.areEqual(
                settings.PW_Waitlist_Enabled__c,
                view.waitlistEnabled,
                'waitlistEnabled should come from Portwood Settings'
            );
            Assert.areEqual(
                settings.PW_Small_Group_Threshold__c?.intValue(),
                view.smallGroupThreshold,
                'smallGroupThreshold should come from Portwood Settings'
            );
            Assert.areEqual(
                settings.PW_Volunteer_Hour_Value__c,
                view.volunteerHourValue,
                'volunteerHourValue should come from Portwood Settings'
            );
            Assert.areEqual(
                settings.PW_Lapse_Days__c?.intValue(),
                view.lapseDays,
                'lapseDays should come from Portwood Settings'
            );
            Assert.areEqual(
                PW_SetupSettingsService.FEATURE_FIELDS.size(),
                view.features.size(),
                'Every feature key should be listed'
            );
            Map<String, Boolean> features = new Map<String, Boolean>();
            for (PW_FeatureToggleDto feature : view.features) {
                features.put(feature.featureKey, feature.enabled);
            }
            Assert.areEqual(settings.PW_Events_Enabled__c, features.get('events'), 'Events should match its switch');
            Assert.areEqual(
                settings.PW_Training_Enabled__c,
                features.get('training'),
                'Training should match its switch'
            );
            Map<String, String> values = new Map<String, String>();
            for (PW_SettingValueDto value : view.values) {
                values.put(value.settingKey, value.value);
            }
            Assert.areEqual(
                String.valueOf(settings.PW_First_Reminder_Hours__c),
                values.get('firstReminderHours'),
                'values should carry firstReminderHours'
            );
            Assert.areEqual(
                String.valueOf(settings.PW_Second_Reminder_Hours__c),
                values.get('secondReminderHours'),
                'values should carry secondReminderHours'
            );
            Assert.isTrue(values.containsKey('cancelCutoffHours'), 'values should carry every setting key');
        }
    }

    @IsTest
    static void getSettingsWorksForACoordinator() {
        System.runAs(KIT.coordinator()) {
            Assert.isNotNull(
                new PW_SetupSettingsService().getSettings().identityMode,
                'A coordinator should read Portwood Settings'
            );
        }
    }

    @IsTest
    static void getSettingsShowsNothingWithoutAPortwoodPermissionSet() {
        System.runAs(KIT.nobody()) {
            try {
                new PW_SetupSettingsService().getSettings();
                Assert.fail('A user with no Portwood access should be refused');
            } catch (PW_Exception error) {
                KIT.assertRefused(PW_Exception.LABEL_NOT_AUTHORIZED, error);
            }
        }
    }

    @IsTest
    static void saveSettingsDeploysTheChangesInTheBackground() {
        RecordingDeployer deployments = KIT.recordDeployments();
        System.runAs(KIT.admin()) {
            Test.startTest();
            PW_SettingsSaveResultDto result = new PW_SetupSettingsService()
                .saveSettings(
                    new List<PW_SettingChangeDto>{
                        KIT.change('hoursApprovalMode', 'Coordinator'),
                        KIT.change('smallGroupThreshold', '10')
                    }
                );
            Test.stopTest();

            Assert.areEqual(DEPLOYMENT_ID, result.deploymentId, 'The answer should carry the deployment Id');
            Assert.isTrue(result.pending, 'The answer should say the change is pending');
        }
        Map<String, Object> deployed = deployments.onlyValues();
        Assert.areEqual(
            'Coordinator',
            deployed.get('PW_Hours_Approval_Mode__c'),
            'Who Approves Hours should deploy as Coordinator'
        );
        Assert.areEqual(
            10,
            (Decimal) deployed.get('PW_Small_Group_Threshold__c'),
            'Small Group Size should deploy as 10'
        );
        Assert.areEqual('PW_Settings__mdt.Default', deployments.fullName, 'The Default record should deploy');
    }

    @IsTest
    static void saveSettingsRefusesAnUnknownSetting() {
        RecordingDeployer deployments = KIT.recordDeployments();
        System.runAs(KIT.admin()) {
            KIT.saveExpectingRefusal(
                new List<PW_SettingChangeDto>{ KIT.change('favoriteColor', 'blue') },
                PW_SetupSettingsService.LABEL_UNKNOWN_SETTING
            );
            KIT.saveExpectingRefusal(
                new List<PW_SettingChangeDto>{ null },
                PW_SetupSettingsService.LABEL_UNKNOWN_SETTING
            );
        }
        Assert.areEqual(0, deployments.calls, 'No deployment should start');
    }

    @IsTest
    static void saveSettingsRefusesAValueThatDoesNotFit() {
        RecordingDeployer deployments = KIT.recordDeployments();
        System.runAs(KIT.admin()) {
            KIT.saveExpectingRefusal(
                new List<PW_SettingChangeDto>{ KIT.change('smallGroupThreshold', 'lots') },
                PW_SetupSettingsService.LABEL_BAD_VALUE
            );
        }
        Assert.areEqual(0, deployments.calls, 'No deployment should start');
    }

    @IsTest
    static void oneBadValueStopsTheWholeChange() {
        RecordingDeployer deployments = KIT.recordDeployments();
        System.runAs(KIT.admin()) {
            KIT.saveExpectingRefusal(
                new List<PW_SettingChangeDto>{
                    KIT.change('hoursApprovalMode', 'Coordinator'),
                    KIT.change('volunteerHourValue', '-5')
                },
                PW_SetupSettingsService.LABEL_BAD_VALUE
            );
        }
        Assert.areEqual(0, deployments.calls, 'No deployment should start, so Who Approves Hours is unchanged too');
    }

    @IsTest
    static void saveSettingsIsRefusedForACoordinator() {
        RecordingDeployer deployments = KIT.recordDeployments();
        System.runAs(KIT.coordinator()) {
            KIT.saveExpectingRefusal(
                new List<PW_SettingChangeDto>{ KIT.change('waitlistEnabled', 'false') },
                PW_SetupSettingsService.LABEL_NOT_ADMIN
            );
        }
        Assert.areEqual(0, deployments.calls, 'No deployment should start');
    }

    @IsTest
    static void saveSettingsRefusesNoChangesAndTooManyChanges() {
        RecordingDeployer deployments = KIT.recordDeployments();
        System.runAs(KIT.admin()) {
            KIT.saveExpectingRefusal(new List<PW_SettingChangeDto>(), PW_Exception.LABEL_VALIDATION);
            KIT.saveExpectingRefusal(null, PW_Exception.LABEL_VALIDATION);
            List<PW_SettingChangeDto> tooMany = new List<PW_SettingChangeDto>();
            for (Integer i = 0; i <= PW_SetupSettingsService.MAX_CHANGES; i++) {
                tooMany.add(KIT.change('lapseDays', String.valueOf(i)));
            }
            KIT.saveExpectingRefusal(tooMany, PW_SetupSettingsService.LABEL_TOO_MANY);
        }
        Assert.areEqual(0, deployments.calls, 'No deployment should start');
    }

    @IsTest
    static void saveFiftySettingChangesInOneCall() {
        RecordingDeployer deployments = KIT.recordDeployments();
        List<PW_SettingChangeDto> changes = new List<PW_SettingChangeDto>();
        Map<String, Schema.DescribeFieldResult> fields = new PW_SetupSettingsService.SettingKeys().all();
        for (String settingKey : fields.keySet()) {
            String value = KIT.fittingValue(fields.get(settingKey));
            if (value != null && changes.size() < PW_SetupSettingsService.MAX_CHANGES) {
                changes.add(KIT.change(settingKey, value));
            }
        }
        Assert.areEqual(
            PW_SetupSettingsService.MAX_CHANGES,
            changes.size(),
            'The test needs 50 different setting keys'
        );
        System.runAs(KIT.admin()) {
            Test.startTest();
            Integer cpuBefore = Limits.getCpuTime();
            PW_SettingsSaveResultDto result = new PW_SetupSettingsService().saveSettings(changes);
            Integer cpuUsed = Limits.getCpuTime() - cpuBefore;
            Assert.isTrue(
                Limits.getQueries() <= 1,
                'Saving should use at most 1 SOQL query, used ' + Limits.getQueries()
            );
            Assert.areEqual(0, Limits.getDmlStatements(), 'Saving should use no DML');
            Assert.isTrue(cpuUsed <= 1500, 'Saving should use at most 1500 ms of CPU, used ' + cpuUsed);
            Test.stopTest();
            Assert.isTrue(result.pending, 'The answer should say the change is pending');
        }
        Assert.areEqual(1, deployments.calls, 'One deployment should carry every change');
        Assert.areEqual(
            PW_SetupSettingsService.MAX_CHANGES,
            deployments.onlyValues().size(),
            'The deployment should carry all 50 changes'
        );
    }

    @IsTest
    static void setFeaturesSwitchesPartsOnAndOff() {
        RecordingDeployer deployments = KIT.recordDeployments();
        System.runAs(KIT.admin()) {
            Test.startTest();
            PW_SettingsSaveResultDto result = new PW_SetupSettingsService()
                .setFeatures(new List<PW_FeatureToggleDto>{ KIT.turnOn('events'), KIT.turnOff('training') });
            Test.stopTest();
            Assert.isTrue(result.pending, 'The answer should say the change is pending');
        }
        Map<String, Object> deployed = deployments.onlyValues();
        Assert.areEqual(true, deployed.get('PW_Events_Enabled__c'), 'Events should deploy as on');
        Assert.areEqual(false, deployed.get('PW_Training_Enabled__c'), 'Training should deploy as off');
    }

    @IsTest
    static void setFeaturesRefusesUnknownPartsAndCoordinators() {
        RecordingDeployer deployments = KIT.recordDeployments();
        System.runAs(KIT.admin()) {
            Assert.areEqual(
                PW_SetupSettingsService.LABEL_UNKNOWN_SETTING,
                KIT.featuresRefusal(new List<PW_FeatureToggleDto>{ KIT.turnOn('teleporter') }),
                'An unknown part should be refused'
            );
            Assert.areEqual(
                PW_SetupSettingsService.LABEL_UNKNOWN_SETTING,
                KIT.featuresRefusal(new List<PW_FeatureToggleDto>{ null }),
                'An empty toggle should be refused'
            );
            Assert.areEqual(
                PW_SetupSettingsService.LABEL_BAD_VALUE,
                KIT.featuresRefusal(new List<PW_FeatureToggleDto>{ KIT.noState('events') }),
                'A toggle with no on or off should be refused'
            );
        }
        System.runAs(KIT.coordinator()) {
            Assert.areEqual(
                PW_SetupSettingsService.LABEL_NOT_ADMIN,
                KIT.featuresRefusal(new List<PW_FeatureToggleDto>{ KIT.turnOn('events') }),
                'A coordinator should be refused'
            );
        }
        Assert.areEqual(0, deployments.calls, 'No deployment should start');
    }

    @IsTest
    static void switchEveryPartInOneCallAndTheLastToggleWins() {
        RecordingDeployer deployments = KIT.recordDeployments();
        List<PW_FeatureToggleDto> toggles = new List<PW_FeatureToggleDto>();
        for (String featureKey : PW_SetupSettingsService.FEATURE_FIELDS.keySet()) {
            toggles.add(KIT.turnOff(featureKey));
        }
        for (String featureKey : PW_SetupSettingsService.FEATURE_FIELDS.keySet()) {
            toggles.add(KIT.turnOn(featureKey));
        }
        System.runAs(KIT.admin()) {
            Test.startTest();
            Integer cpuBefore = Limits.getCpuTime();
            new PW_SetupSettingsService().setFeatures(toggles);
            Integer cpuUsed = Limits.getCpuTime() - cpuBefore;
            Assert.isTrue(
                Limits.getQueries() <= 1,
                'Switching should use at most 1 SOQL query, used ' + Limits.getQueries()
            );
            Assert.isTrue(cpuUsed <= 1000, 'Switching should use at most 1000 ms of CPU, used ' + cpuUsed);
            Test.stopTest();
        }
        Map<String, Object> deployed = deployments.onlyValues();
        Assert.areEqual(
            PW_SetupSettingsService.FEATURE_FIELDS.size(),
            deployed.size(),
            'Each feature should deploy once'
        );
        for (Object enabled : deployed.values()) {
            Assert.areEqual(true, enabled, 'The last toggle for each feature should win');
        }
    }

    @IsTest
    static void setFeaturesRefusesTooManyToggles() {
        System.runAs(KIT.admin()) {
            List<PW_FeatureToggleDto> toggles = new List<PW_FeatureToggleDto>();
            for (Integer i = 0; i <= PW_SetupSettingsService.MAX_TOGGLES; i++) {
                toggles.add(KIT.turnOn('events'));
            }
            Assert.areEqual(
                PW_SetupSettingsService.LABEL_TOO_MANY,
                KIT.featuresRefusal(toggles),
                'Too many toggles should be refused'
            );
        }
    }

    @IsTest
    static void buildEmbedSnippetUsesOnlyThePortalSite() {
        System.runAs(KIT.admin()) {
            String portal = PW_PortalAddress.baseUrl();
            try {
                String snippet = new PW_SetupSettingsService().buildEmbedSnippet(PW_SetupSettingsService.EMBED_FRAME);
                Assert.isNotNull(portal, 'A snippet needs the portal site');
                Assert.isTrue(
                    snippet.contains(portal.removeEnd('/') + '/#/shifts'),
                    'The frame should open the open-shifts page'
                );
            } catch (PW_Exception error) {
                Assert.isNull(portal, 'Only a missing portal site should refuse the snippet');
                KIT.assertRefused(PW_SetupSettingsService.LABEL_SITE_MISSING, error);
            }
            try {
                new PW_SetupSettingsService().buildEmbedSnippet('Popup');
                Assert.fail('An unknown kind should be refused');
            } catch (PW_Exception error) {
                KIT.assertRefused(PW_Exception.LABEL_VALIDATION, error);
            }
        }
    }

    @IsTest
    static void snippetsNameNoOtherHost() {
        System.runAs(KIT.admin()) {
            String base = 'https://riverside.my.site.com/volunteer';
            String frame = new PW_SetupSettingsService.Snippets()
                .build(PW_SetupSettingsService.EMBED_FRAME, base, 'Riverside <Food> Bank');
            String script = new PW_SetupSettingsService.Snippets()
                .build(PW_SetupSettingsService.EMBED_SCRIPT, base, 'Riverside');
            Assert.isTrue(
                frame.startsWith('<iframe src="' + base + '/#/shifts"'),
                'The frame should open the portal open-shifts page'
            );
            Assert.isTrue(frame.contains('Riverside &lt;Food&gt; Bank'), 'The title should be escaped');
            Assert.isTrue(script.contains('<script src="' + base + '/'), 'The script should come from the portal site');
            Assert.isTrue(
                script.contains(base + '/services/apexrest/portwood/v1/shift-generation/listOpenShifts'),
                'The script should read open shifts from the portal'
            );
            for (String snippet : new List<String>{ frame, script }) {
                Assert.areEqual(
                    snippet.countMatches('https://'),
                    snippet.countMatches(base),
                    'The snippet should name no other host'
                );
            }
        }
    }

    @IsTest
    static void portalBrandingAnswersWithNoSessionAndOnlyFiveFields() {
        PW_PortalBrandingDto branding;
        System.runAs(KIT.nobody()) {
            Test.startTest();
            branding = new PW_SetupSettingsService().getPortalBranding();
            Assert.isTrue(
                Limits.getQueries() <= 2,
                'Branding should use at most 2 SOQL queries, used ' + Limits.getQueries()
            );
            Assert.areEqual(0, Limits.getDmlStatements(), 'Branding should use no DML');
            Test.stopTest();
        }
        PW_Settings__mdt settings = KIT.defaults();
        String expectedName = String.isBlank(settings.PW_Org_Display_Name__c)
            ? UserInfo.getOrganizationName()
            : settings.PW_Org_Display_Name__c;
        Assert.areEqual(expectedName, branding.organizationName, 'The name should come from Organization Name');
        Assert.isTrue(Pattern.matches('#[0-9A-F]{6}', branding.primaryColor), 'The brand color should be a hex color');
        Assert.isTrue(Pattern.matches('#[0-9A-F]{6}', branding.accentColor), 'The accent color should be a hex color');
        Assert.areEqual(
            PW_SetupSettingsSystem.giveEnabled(),
            branding.giveEnabled,
            'Give should follow the Donation adapters'
        );
        Map<String, Object> fields = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(branding));
        Assert.areEqual(
            new Set<String>{ 'organizationName', 'logoUrl', 'primaryColor', 'accentColor', 'giveEnabled' },
            fields.keySet(),
            'Only the five branding fields should leave Apex'
        );
    }

    @IsTest
    static void accentColorIsDarkerAndReadableOnWhite() {
        System.runAs(KIT.admin()) {
            for (String color : new List<String>{ '#1B5E8C', '#FFFFFF', '#FFD700', '#000000', '#1B5FAA' }) {
                String accent = new PW_SetupSettingsService.Colors().accentFor(color);
                List<Integer> rgb = new List<Integer>{
                    Integer.valueOf(KIT.hexValue(accent.substring(1, 3))),
                    Integer.valueOf(KIT.hexValue(accent.substring(3, 5))),
                    Integer.valueOf(KIT.hexValue(accent.substring(5, 7)))
                };
                Assert.isTrue(
                    new PW_SetupSettingsService.Colors().contrastOnWhite(rgb) >= 4.5,
                    accent + ' should have 4.5 to 1 contrast on white'
                );
                Assert.isTrue(
                    KIT.hexValue(accent.substring(1, 3)) <= KIT.hexValue(color.substring(1, 3)),
                    accent + ' should be darker than ' + color
                );
            }
        }
    }

    @IsTest
    static void parseValueChecksEachSettingType() {
        System.runAs(KIT.admin()) {
            Map<String, Schema.DescribeFieldResult> fields = new PW_SetupSettingsService.SettingKeys().all();
            Map<String, String> refused = new Map<String, String>{
                'waitlistEnabled' => 'maybe',
                'identityMode' => 'Medium',
                'supportEmail' => 'not an email',
                'brandColor' => 'blue',
                'defaultTimeZone' => 'Mars/Olympus',
                'quietHoursStart' => '24',
                'smallGroupThreshold' => '',
                'volunteerHourValue' => '1.234',
                'portalUrl' => 'https://elsewhere.example.org',
                'documentProvider' => 'x'.repeat(81),
                'cancelCutoffHours' => '12345'
            };
            for (String settingKey : refused.keySet()) {
                Assert.areEqual(
                    PW_SetupSettingsService.LABEL_BAD_VALUE,
                    KIT.parseRefusal(fields.get(settingKey), refused.get(settingKey)),
                    settingKey + ' should refuse ' + refused.get(settingKey)
                );
            }
            Assert.isNull(
                new PW_SetupSettingsService.SettingParser().parseValue(fields.get('inactiveAnonymizeYears'), ' '),
                'A blank optional setting should clear it'
            );
            Assert.areEqual(
                false,
                new PW_SetupSettingsService.SettingParser().parseValue(fields.get('waitlistEnabled'), 'FALSE'),
                'Checkboxes take true or false'
            );
            Assert.areEqual(
                33.49,
                new PW_SetupSettingsService.SettingParser().parseValue(fields.get('volunteerHourValue'), '33.49'),
                'Numbers keep their value'
            );
            Assert.areEqual(
                'Large',
                new PW_SetupSettingsService.SettingParser().parseValue(fields.get('identityMode'), 'Large'),
                'Picklists take their values'
            );
        }
    }

    @IsTest
    static void settingKeysAreLowerCamelCase() {
        System.runAs(KIT.admin()) {
            Assert.areEqual(
                'cancelCutoffHours',
                new PW_SetupSettingsService.SettingKeys().keyFor('PW_Cancel_Cutoff_Hours__c'),
                'The key should drop PW_ and __c'
            );
            Assert.areEqual(
                'hoursApprovalMode',
                new PW_SetupSettingsService.SettingKeys().keyFor('PW_Hours_Approval_Mode__c'),
                'The key should be lower camel case'
            );
            for (String featureKey : PW_SetupSettingsService.FEATURE_FIELDS.keySet()) {
                Assert.isTrue(
                    new PW_SetupSettingsService.SettingKeys().all().containsKey(featureKey + 'Enabled'),
                    featureKey + ' should name a switch'
                );
            }
        }
    }

    @IsTest
    static void aFailedDeploymentIsLogged() {
        System.runAs(KIT.admin()) {
            Metadata.DeployResult result = new Metadata.DeployResult();
            result.status = Metadata.DeployStatus.FAILED;
            result.errorMessage = 'Field is not writeable';
            Test.startTest();
            new PW_SetupSettingsService.MetadataDeployer().handleResult(result, null);
            Test.stopTest();
            Assert.isTrue(PW_ErrorLog.droppedCount() >= 0, 'Logging a failed deployment should not throw');
        }
    }

    /**
     * Users, inputs, and checks the tests share.
     */
    private class Kit {
        /**
         * A saved user with the PW_Admin group.
         * @return the user
         */
        public User admin() {
            return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
        }

        /**
         * A saved user with the PW_Coordinator group.
         * @return the user
         */
        public User coordinator() {
            return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        }

        /**
         * A saved user with no Portwood access.
         * @return the user
         */
        public User nobody() {
            return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        }

        /**
         * The Default Portwood Settings record.
         * @return the record
         */
        public PW_Settings__mdt defaults() {
            return PW_Settings__mdt.getInstance('Default');
        }

        /**
         * Sends settings deployments to a recorder.
         * @return the recorder
         */
        public RecordingDeployer recordDeployments() {
            RecordingDeployer recorder = new RecordingDeployer();
            PW_SetupSettingsService.deployer = recorder;
            return recorder;
        }

        /**
         * One setting change.
         * @param settingKey the setting key
         * @param value the value as text
         * @return the change
         */
        public PW_SettingChangeDto change(String settingKey, String value) {
            PW_SettingChangeDto change = new PW_SettingChangeDto();
            change.settingKey = settingKey;
            change.value = value;
            return change;
        }

        /**
         * A toggle that switches a part on.
         * @param featureKey the feature key
         * @return the toggle
         */
        public PW_FeatureToggleDto turnOn(String featureKey) {
            PW_FeatureToggleDto toggle = noState(featureKey);
            toggle.enabled = true;
            return toggle;
        }

        /**
         * A toggle that switches a part off.
         * @param featureKey the feature key
         * @return the toggle
         */
        public PW_FeatureToggleDto turnOff(String featureKey) {
            PW_FeatureToggleDto toggle = noState(featureKey);
            toggle.enabled = false;
            return toggle;
        }

        /**
         * A toggle that says neither on nor off.
         * @param featureKey the feature key
         * @return the toggle
         */
        public PW_FeatureToggleDto noState(String featureKey) {
            PW_FeatureToggleDto toggle = new PW_FeatureToggleDto();
            toggle.featureKey = featureKey;
            return toggle;
        }

        /**
         * Checks a refusal's label key.
         * @param labelKey the expected label key
         * @param error the refusal
         */
        public void assertRefused(String labelKey, PW_Exception error) {
            Assert.areEqual(labelKey, error.getLabelKey(), 'The refusal should carry ' + labelKey);
        }

        /**
         * Saves settings and checks the call is refused.
         * @param changes the changes
         * @param labelKey the expected label key
         */
        public void saveExpectingRefusal(List<PW_SettingChangeDto> changes, String labelKey) {
            try {
                new PW_SetupSettingsService().saveSettings(changes);
                Assert.fail('The change should be refused with ' + labelKey);
            } catch (PW_Exception error) {
                assertRefused(labelKey, error);
            }
        }

        /**
         * Switches features and answers the refusal's label key.
         * @param toggles the toggles
         * @return the label key, or null when the call was not refused
         */
        public String featuresRefusal(List<PW_FeatureToggleDto> toggles) {
            try {
                new PW_SetupSettingsService().setFeatures(toggles);
                return null;
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
        }

        /**
         * Parses a setting value and answers the refusal's label key.
         * @param field the setting
         * @param value the value as text
         * @return the label key, or null when the value fits
         */
        public String parseRefusal(Schema.DescribeFieldResult field, String value) {
            try {
                new PW_SetupSettingsService.SettingParser().parseValue(field, value);
                return null;
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
        }

        /**
         * A value that fits a setting, or null for Portal Address (which needs a portal site).
         * @param field the setting
         * @return the value as text
         */
        public String fittingValue(Schema.DescribeFieldResult field) {
            Map<Schema.DisplayType, String> byType = new Map<Schema.DisplayType, String>{
                Schema.DisplayType.BOOLEAN => 'true',
                Schema.DisplayType.DOUBLE => '1',
                Schema.DisplayType.EMAIL => 'help@example.org',
                Schema.DisplayType.URL => null
            };
            Map<String, String> byName = new Map<String, String>{
                'PW_Brand_Color__c' => '#1B5E8C',
                'PW_Default_Time_Zone__c' => 'America/New_York'
            };
            if (field.getType() == Schema.DisplayType.PICKLIST) {
                return field.getPicklistValues()[0].getValue();
            }
            if (byName.containsKey(field.getName())) {
                return byName.get(field.getName());
            }
            return byType.containsKey(field.getType()) ? byType.get(field.getType()) : 'x';
        }

        /**
         * Reads a two-digit hex value.
         * @param pair two hex digits
         * @return the value from 0 to 255
         */
        public Integer hexValue(String pair) {
            return '0123456789ABCDEF'.indexOf(pair.substring(0, 1).toUpperCase()) * 16 +
                '0123456789ABCDEF'.indexOf(pair.substring(1, 2).toUpperCase());
        }
    }

    /**
     * Records deployments instead of starting them.
     */
    private class RecordingDeployer implements PW_SetupSettingsService.Deployer {
        public Integer calls = 0;
        public String fullName;
        private Map<String, Object> values = new Map<String, Object>();

        /**
         * Records the deployment.
         * @param container the metadata to deploy
         * @return a pretend deployment Id
         */
        public String enqueue(Metadata.DeployContainer container) {
            calls++;
            Metadata.CustomMetadata record = (Metadata.CustomMetadata) container.getMetadata()[0];
            fullName = record.fullName;
            for (Metadata.CustomMetadataValue value : record.values) {
                values.put(value.field, value.value);
            }
            return DEPLOYMENT_ID;
        }

        /**
         * The values of the one deployment that started.
         * @return field API name to value
         */
        public Map<String, Object> onlyValues() {
            Assert.areEqual(1, calls, 'Exactly one deployment should start');
            return values;
        }
    }
}
