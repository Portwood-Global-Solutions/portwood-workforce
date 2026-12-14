/**
 * Tests for the Slots part of the Provider Slots service (PRV-001): slot statuses, picking an
 * adapter, the test request, and the Give link. Provider Adapters are custom metadata, so the
 * adapter cases use records built in memory, and saving an adapter goes to a recording deployer.
 * Gifts are tested with PW_RecordGiftAction.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsSlotsService')
private class PW_ProviderSlotsSlotsServiceTest {
    private static final String GIVE_URL = 'https://example.org/give';

    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    private static PW_Provider_Adapter__mdt adapter(String slot, String kind, String handler) {
        return new PW_Provider_Adapter__mdt(
            PW_Slot__c = slot,
            PW_Adapter_Name__c = kind,
            PW_Kind__c = kind,
            PW_Handler_Class__c = handler
        );
    }

    private static PW_SlotStatusDto status(String kind, String handler) {
        return PW_ProviderSlotsSlotsService.statusFor(
            'Payment',
            adapter('Payment', kind, handler),
            new Set<String>{ 'demo_payment_flow' }
        );
    }

    @IsTest
    static void getSlotStatusesListsEverySlot() {
        System.runAs(admin()) {
            Test.startTest();
            List<PW_SlotStatusDto> statuses = new PW_ProviderSlotsSlotsService().getSlotStatuses();
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.isTrue(queries <= 1, 'Slot statuses should use at most 1 SOQL query, used ' + queries);
            Assert.areEqual(PW_ProviderSlotsSlotsService.SLOTS.size(), statuses.size(), 'Every slot should be listed');
            for (Integer i = 0; i < statuses.size(); i++) {
                Assert.areEqual(PW_ProviderSlotsSlotsService.SLOTS[i], statuses[i].slot, 'Slots should be in order');
                if (
                    statuses[i].adapterKind == PW_ProviderSlotsSlotsService.KIND_MANUAL &&
                    statuses[i].adapterName != null
                ) {
                    Assert.isTrue(statuses[i].ready, 'An active Manual adapter is ready: ' + statuses[i].slot);
                }
            }
        }
    }

    @IsTest
    static void getSlotStatusesShowsNothingWithoutAccess() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            List<PW_SlotStatusDto> statuses = new PW_ProviderSlotsSlotsService().getSlotStatuses();
            for (PW_SlotStatusDto status : statuses) {
                Assert.isNull(status.adapterName, 'A user with no Portwood access should see no adapter');
            }
        }
    }

    @IsTest
    static void manualDemoAndEventOnlyAdaptersAreReady() {
        System.runAs(admin()) {
            for (String kind : new List<String>{ 'Manual', 'Demo', 'Event Only', '' }) {
                PW_SlotStatusDto status = status(kind, null);
                Assert.isTrue(status.ready, kind + ' should be ready');
                Assert.isNull(status.reasonKey, kind + ' should have no reason');
            }
        }
    }

    @IsTest
    static void flowAndApexAdaptersNeedTheirHandler() {
        System.runAs(admin()) {
            Assert.isTrue(status('Flow', 'Demo_Payment_Flow').ready, 'An active Flow is ready');
            Assert.areEqual(
                'Demo_Payment_Flow',
                status('Flow', ' Demo_Payment_Flow ').adapterName,
                'The adapter name is the Flow name'
            );
            Assert.areEqual(
                PW_ProviderSlotsSlotsService.LABEL_BAD_ADAPTER,
                status('Flow', 'No_Such_Flow').reasonKey,
                'A missing Flow is not ready'
            );
            Assert.isTrue(status('Apex', 'PW_ProviderSlotsSlotsService').ready, 'An existing Apex class is ready');
            Assert.areEqual(
                PW_ProviderSlotsSlotsService.LABEL_BAD_ADAPTER,
                status('Apex', 'NoSuchPaymentAdapter').reasonKey,
                'A missing class is not ready'
            );
            Assert.areEqual(
                PW_ProviderSlotsSlotsService.LABEL_NOT_READY,
                status('Apex', ' ').reasonKey,
                'A blank class is not ready'
            );
            PW_SlotStatusDto none = PW_ProviderSlotsSlotsService.statusFor('Stipend', null, new Set<String>());
            Assert.isFalse(none.ready, 'A slot with no active adapter is not ready');
            Assert.areEqual(
                PW_ProviderSlotsSlotsService.LABEL_NOT_READY,
                none.reasonKey,
                'A slot with no adapter says to finish setup'
            );
        }
    }

    @IsTest
    static void aPluggedInAdapterWinsOverManual() {
        System.runAs(admin()) {
            PW_Provider_Adapter__mdt manual = adapter('Background Check', 'Manual', null);
            PW_Provider_Adapter__mdt demo = adapter('Background Check', 'Demo', null);
            Assert.areEqual(
                'Demo',
                PW_ProviderSlotsSlotsService.activeBySlot(new List<PW_Provider_Adapter__mdt>{ manual, demo })
                    .get('Background Check')
                    .PW_Kind__c,
                'Demo should win after Manual'
            );
            Assert.areEqual(
                'Demo',
                PW_ProviderSlotsSlotsService.activeBySlot(new List<PW_Provider_Adapter__mdt>{ demo, manual })
                    .get('Background Check')
                    .PW_Kind__c,
                'Demo should win before Manual'
            );
        }
    }

    @IsTest
    static void getGiveLinkReadsTheActiveDonationAdapter() {
        String expected;
        for (PW_Provider_Adapter__mdt row : PW_Provider_Adapter__mdt.getAll().values()) {
            if (row.PW_Slot__c == 'Donation' && row.PW_Active__c && String.isNotBlank(row.PW_Give_Url__c)) {
                expected = row.PW_Give_Url__c;
            }
        }
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            Assert.areEqual(
                expected,
                new PW_ProviderSlotsSlotsService().getGiveLink(),
                'The Give link should come from the active Donation adapter'
            );
        }
    }

    private static PW_SlotConfigInputDto config(String slot, String kind, String name) {
        PW_SlotConfigInputDto input = new PW_SlotConfigInputDto();
        input.slot = slot;
        input.adapterKind = kind;
        input.adapterName = name;
        return input;
    }

    private static String configRefusal(PW_SlotConfigInputDto input) {
        try {
            new PW_ProviderSlotsSlotsService().configureSlot(input);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static String testRefusal(String slot) {
        try {
            new PW_ProviderSlotsSlotsService().sendTestRequest(slot);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void configureSlotSavesAnApexAdapter() {
        RecordingDeployer deployer = new RecordingDeployer();
        PW_ProviderSlotsSlotsSystem.deployer = deployer;
        System.runAs(admin()) {
            Test.startTest();
            PW_SlotStatusDto status = new PW_ProviderSlotsSlotsService()
                .configureSlot(config('Payment', 'Apex', ' PW_ProviderSlotsSlotsService '));
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.isTrue(queries <= 2, 'Configure slot should use at most 2 SOQL queries, used ' + queries);
            Assert.areEqual('Apex', status.adapterKind, 'The slot uses the Apex adapter');
            Assert.areEqual('PW_ProviderSlotsSlotsService', status.adapterName, 'Named by its class');
            Assert.isTrue(status.ready, 'An existing class is ready');
            Assert.areEqual(
                'PW_Provider_Adapter__mdt.PW_Payment_Plugged_In',
                deployer.fullNames[0],
                'The plugged-in Payment adapter is saved'
            );
            Assert.areEqual(true, deployer.values[0].get('PW_Active__c'), 'And turned on');
            Assert.areEqual(
                'PW_ProviderSlotsSlotsService',
                deployer.values[0].get('PW_Handler_Class__c'),
                'With its class'
            );
        }
    }

    @IsTest
    static void configureSlotSavesTheDonationLinkOnManual() {
        RecordingDeployer deployer = new RecordingDeployer();
        PW_ProviderSlotsSlotsSystem.deployer = deployer;
        System.runAs(admin()) {
            PW_SlotConfigInputDto input = config('Donation', 'Manual', null);
            input.giveUrl = ' ' + GIVE_URL + ' ';
            PW_SlotStatusDto status = new PW_ProviderSlotsSlotsService().configureSlot(input);

            Assert.areEqual('Manual', status.adapterName, 'Manual is named Manual');
            Assert.areEqual(
                'PW_Provider_Adapter__mdt.PW_Donation_Manual',
                deployer.fullNames[0],
                'Choosing Manual saves the slot\'s Manual adapter'
            );
            Assert.areEqual(GIVE_URL, deployer.values[0].get('PW_Give_Url__c'), 'With the Give link');
        }
    }

    @IsTest
    static void configureSlotRefusesMissingOrWrongAnswers() {
        RecordingDeployer deployer = new RecordingDeployer();
        PW_ProviderSlotsSlotsSystem.deployer = deployer;
        PW_SlotConfigInputDto linkOnPayment = config('Payment', 'Manual', null);
        linkOnPayment.giveUrl = GIVE_URL;
        PW_SlotConfigInputDto plainLink = config('Donation', 'Manual', null);
        plainLink.giveUrl = 'http://example.org/give';
        List<PW_SlotConfigInputDto> cases = new List<PW_SlotConfigInputDto>{
            null,
            config('Background Check', 'Flow', ''),
            config('Payment', 'Apex', null),
            config('Coffee', 'Manual', null),
            config('Stipend', 'Telepathy', null),
            config('Payment', 'Apex', 'A'.repeat(81)),
            linkOnPayment,
            plainLink
        };
        System.runAs(admin()) {
            for (PW_SlotConfigInputDto input : cases) {
                Assert.areEqual(PW_Exception.LABEL_VALIDATION, configRefusal(input), 'Refused: ' + input);
            }
        }
        Assert.isTrue(deployer.fullNames.isEmpty(), 'No refused answer saves anything');
    }

    @IsTest
    static void configureSlotRefusesAMissingFlowOrClass() {
        RecordingDeployer deployer = new RecordingDeployer();
        PW_ProviderSlotsSlotsSystem.deployer = deployer;
        System.runAs(admin()) {
            for (
                PW_SlotConfigInputDto input : new List<PW_SlotConfigInputDto>{
                    config('Payment', 'Apex', 'NoSuchPaymentAdapter'),
                    config('Payment', 'Apex', 'not a class!'),
                    config('Background Check', 'Flow', 'No_Such_Background_Check_Flow')
                }
            ) {
                Assert.areEqual(
                    PW_ProviderSlotsSlotsService.LABEL_BAD_ADAPTER,
                    configRefusal(input),
                    'Refused: ' + input.adapterName
                );
            }
        }
        Assert.isTrue(deployer.fullNames.isEmpty(), 'The slot keeps its adapter');
    }

    @IsTest
    static void configureSlotIsForAdminsOnly() {
        RecordingDeployer deployer = new RecordingDeployer();
        PW_ProviderSlotsSlotsSystem.deployer = deployer;
        User coordinator = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        System.runAs(coordinator) {
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                configRefusal(config('Payment', 'Demo', null)),
                'A coordinator cannot pick adapters'
            );
        }
        Assert.isTrue(deployer.fullNames.isEmpty(), 'Nothing is saved');
    }

    private static Integer savedTests() {
        return [SELECT COUNT() FROM PW_Provider_Outbox__c WHERE PW_Action__c = 'Test' WITH SYSTEM_MODE];
    }

    @IsTest
    static void sendTestRequestSavesOneOutgoingRequestThroughAReadySlot() {
        System.runAs(admin()) {
            PW_SlotStatusDto before = new PW_ProviderSlotsSlotsService().getSlotStatuses()[0];
            Test.startTest();
            String refusal = testRefusal(before.slot);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Assert.isTrue(queries <= 2, 'A test request should use at most 2 SOQL queries, used ' + queries);
            Assert.isTrue(statements <= 1, 'A test request should use at most 1 DML statement, used ' + statements);
            Map<Boolean, String> expected = new Map<Boolean, String>{
                true => null,
                false => PW_ProviderSlotsSlotsService.LABEL_NOT_READY
            };
            Assert.areEqual(
                expected.get(before.ready),
                refusal,
                'A ready slot takes a test request; a slot that is not ready refuses it'
            );
            Assert.areEqual(before.ready, savedTests() == 1, 'One Outgoing Provider Request for a ready slot');
        }
    }

    @IsTest
    static void sendTestRequestReportsWhenItWasSaved() {
        System.runAs(admin()) {
            PW_SlotStatusDto status;
            for (PW_SlotStatusDto row : new PW_ProviderSlotsSlotsService().getSlotStatuses()) {
                if (row.ready) {
                    status = new PW_ProviderSlotsSlotsService().sendTestRequest(row.slot);
                }
            }
            Boolean sent = status != null;
            Assert.areEqual(sent, status?.lastTestAt != null, 'A saved test says when it was saved');
            Assert.areEqual(sent, status?.ready == true, 'And that the slot is ready');
        }
    }

    private static void assertRefusedFor(User person) {
        System.runAs(person) {
            Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, testRefusal('Background Check'), 'Refused');
            Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, testRefusal('Coffee'), 'Refused before anything else');
        }
    }

    @IsTest
    static void sendTestRequestIsForAdminsOnly() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            assertRefusedFor(PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne());
            assertRefusedFor(PW_TestDataFactory.user().withPermissionSetGroup('PW_Safety_Officer').insertOne());
            assertRefusedFor(PW_TestDataFactory.user().withPermissionSetGroup('PW_Event_Staff').insertOne());
            assertRefusedFor(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>()));
            Assert.areEqual(0, savedTests(), 'Nothing is saved');
        }
    }

    @IsTest
    static void sendTestRequestRefusesAnUnknownSlot() {
        System.runAs(admin()) {
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, testRefusal('Coffee'), 'An unknown slot is refused');
        }
        Assert.areEqual(0, savedTests(), 'Nothing is saved');
    }

    /** Records adapter deployments instead of starting them, since tests cannot deploy metadata. */
    private class RecordingDeployer implements PW_ProviderSlotsSlotsSystem.Deployer {
        public List<String> fullNames = new List<String>();
        public List<Map<String, Object>> values = new List<Map<String, Object>>();

        /**
         * Records each adapter record in the deployment.
         * @param container the metadata to deploy
         * @return a pretend deployment Id
         */
        public String enqueue(Metadata.DeployContainer container) {
            for (Metadata.Metadata item : container.getMetadata()) {
                Metadata.CustomMetadata record = (Metadata.CustomMetadata) item;
                Map<String, Object> fields = new Map<String, Object>();
                for (Metadata.CustomMetadataValue value : record.values) {
                    fields.put(value.field, value.value);
                }
                fullNames.add(record.fullName);
                values.add(fields);
            }
            return '0AfTEST';
        }
    }
}
