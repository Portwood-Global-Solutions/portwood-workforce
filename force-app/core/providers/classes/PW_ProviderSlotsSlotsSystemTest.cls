/**
 * Tests for PW_ProviderSlotsSlotsSystem (PRV-001): the Give link, the active Flow check, the admin
 * check, gift references, the test request, and the adapter records a slot change deploys.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsSlotsSystem')
private class PW_ProviderSlotsSlotsSystemTest {
    @IsTest
    static void activeFlowsFindsOnlyActiveFlows() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            Test.startTest();
            Set<String> none = PW_ProviderSlotsSlotsSystem.activeFlows(new Set<String>());
            Integer queriesForNone = Limits.getQueries();
            Set<String> missing = PW_ProviderSlotsSlotsSystem.activeFlows(new Set<String>{ 'No_Such_Portwood_Flow' });
            Test.stopTest();
            Assert.isTrue(none.isEmpty(), 'No names finds no Flows');
            Assert.areEqual(0, queriesForNone, 'No names needs no query');
            Assert.isTrue(missing.isEmpty(), 'A missing Flow is not active');
        }
    }

    @IsTest
    static void giveLinkWorksWithNoPortwoodAccess() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            String link = PW_ProviderSlotsSlotsSystem.giveLink();
            Assert.isTrue(link == null || link.startsWith('http'), 'The Give link is blank or a web address');
        }
    }

    @IsTest
    static void giveLinkComesFromAnActiveDonationAdapter() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            PW_Provider_Adapter__mdt off = new PW_Provider_Adapter__mdt(
                PW_Slot__c = 'Donation',
                PW_Active__c = false,
                PW_Give_Url__c = 'https://example.org/off'
            );
            PW_Provider_Adapter__mdt payment = new PW_Provider_Adapter__mdt(
                PW_Slot__c = 'Payment',
                PW_Active__c = true,
                PW_Give_Url__c = 'https://example.org/pay'
            );
            PW_Provider_Adapter__mdt give = new PW_Provider_Adapter__mdt(
                PW_Slot__c = 'Donation',
                PW_Active__c = true,
                PW_Give_Url__c = 'https://example.org/give'
            );
            Assert.areEqual(
                'https://example.org/give',
                PW_ProviderSlotsSlotsSystem.giveLinkFrom(new List<PW_Provider_Adapter__mdt>{ off, payment, give }),
                'Only an active Donation adapter gives the link'
            );
            Assert.isNull(
                PW_ProviderSlotsSlotsSystem.giveLinkFrom(new List<PW_Provider_Adapter__mdt>{ off, payment }),
                'No active Donation adapter means no link'
            );
        }
    }

    @IsTest
    static void activeFlowsFindsAnActiveFlow() {
        List<FlowDefinitionView> flows = [
            SELECT ApiName
            FROM FlowDefinitionView
            WHERE IsActive = TRUE
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            Set<String> names = new Set<String>();
            for (FlowDefinitionView flow : flows) {
                names.add(flow.ApiName);
            }
            Assert.areEqual(
                names.size(),
                PW_ProviderSlotsSlotsSystem.activeFlows(names).size(),
                'Every active Flow named should be found'
            );
        }
    }

    private static PW_Provider_Adapter__mdt adapter(String name, String slot, String kind) {
        return new PW_Provider_Adapter__mdt(
            DeveloperName = name,
            MasterLabel = name,
            PW_Slot__c = slot,
            PW_Adapter_Name__c = kind,
            PW_Kind__c = kind,
            PW_Active__c = true
        );
    }

    private static List<String> fullNames(List<Metadata.CustomMetadata> records) {
        List<String> names = new List<String>();
        for (Metadata.CustomMetadata record : records) {
            names.add(record.fullName.substringAfter('.'));
        }
        return names;
    }

    @IsTest
    static void aSlotChangeTurnsOffTheSlotsOtherPluggedInAdapters() {
        PW_SlotConfigInputDto input = new PW_SlotConfigInputDto();
        input.slot = 'Payment';
        input.adapterKind = 'Demo';
        List<PW_Provider_Adapter__mdt> existing = new List<PW_Provider_Adapter__mdt>{
            adapter('PW_Payment_Manual', 'Payment', 'Manual'),
            adapter('PW_Payment_Old_Flow', 'Payment', 'Flow'),
            adapter('PW_Payment_Plugged_In', 'Payment', 'Apex'),
            adapter('PW_Donation_Demo', 'Donation', 'Demo')
        };
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            List<Metadata.CustomMetadata> records = PW_ProviderSlotsSlotsSystem.adapterRecords(input, null, existing);
            Assert.areEqual(
                new List<String>{ 'PW_Payment_Plugged_In', 'PW_Payment_Old_Flow' },
                fullNames(records),
                'The chosen adapter is saved and the slot\'s other plugged-in adapter is turned off'
            );
            for (Metadata.CustomMetadataValue value : records[1].values) {
                if (value.field == 'PW_Active__c') {
                    Assert.areEqual(false, value.value, 'The old adapter is off');
                }
            }
        }
    }

    @IsTest
    static void saveAdapterStartsOneDeployment() {
        Recorder recorder = new Recorder();
        PW_ProviderSlotsSlotsSystem.deployer = recorder;
        PW_SlotConfigInputDto input = new PW_SlotConfigInputDto();
        input.slot = 'Stipend';
        input.adapterKind = 'Event Only';
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            Assert.areEqual('0AfTEST', PW_ProviderSlotsSlotsSystem.saveAdapter(input, null), 'The deployment Id');
            Assert.areEqual(1, recorder.calls, 'One deployment starts');
        }
    }

    @IsTest
    static void aFailedDeploymentIsLogged() {
        Metadata.DeployResult result = new Metadata.DeployResult();
        result.status = Metadata.DeployStatus.FAILED;
        result.errorMessage = 'Test failure';
        // An admin may publish Provider Request and error log events.
        User admin = PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
        System.runAs(admin) {
            Test.startTest();
            new PW_ProviderSlotsSlotsSystem.MetadataDeployer().handleResult(result, null);
            Integer published = Limits.getPublishImmediateDML();
            Test.stopTest();
            Assert.isTrue(published > 0, 'A failed deployment is logged');
        }
    }

    @IsTest
    static void adminsArePortwoodAdmins() {
        User admin = PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            Assert.isTrue(
                PW_ProviderSlotsSlotsSystem.isPortwoodAdmin(admin.Id),
                'The Portwood Admin group is an admin'
            );
            Assert.isFalse(PW_ProviderSlotsSlotsSystem.isPortwoodAdmin(nobody.Id), 'Someone with no access is not');
        }
    }

    @IsTest
    static void usedGiftReferencesFindsGiftsTheUserCannotSee() {
        PW_TestDataFactoryProviderSlots.gift()
            .put('PW_Contact__c', PW_TestDataFactory.createContacts(1)[0].Id)
            .put('PW_Provider_Ref__c', 'DEMO-GIFT-0001')
            .insertOne();
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            Assert.areEqual(
                new Set<String>{ 'demo-gift-0001' },
                PW_ProviderSlotsSlotsSystem.usedGiftReferences(new Set<String>{ 'demo-gift-0001', 'demo-gift-0002' }),
                'Only the reference already used comes back, in lower case'
            );
            Assert.isTrue(PW_ProviderSlotsSlotsSystem.usedGiftReferences(new Set<String>()).isEmpty(), 'None asked');
        }
    }

    @IsTest
    static void saveTestSavesATestRequestAndPublishesNothing() {
        // With Change Data Capture on for the outbox, its change-event trigger would send the request
        // when events are delivered; hold it so the test sees what saveTest itself does.
        PW_TriggerHandler.bypass('PW_Provider_Outbox__ChangeEvent');
        User admin = PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
        System.runAs(admin) {
            String correlationId = PW_ProviderSlotsSlotsSystem.saveTest('Donation');
            PW_Provider_Outbox__c saved = [
                SELECT PW_Slot__c, PW_Action__c, PW_Record_Id__c, PW_Correlation_Id__c, PW_Sent_On__c
                FROM PW_Provider_Outbox__c
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Donation', saved.PW_Slot__c, 'Slot');
            Assert.areEqual('Test', saved.PW_Action__c, 'A test');
            Assert.isNull(saved.PW_Record_Id__c, 'Names no record');
            Assert.areEqual(correlationId, saved.PW_Correlation_Id__c, 'Answers its Correlation ID');
            Assert.isNull(saved.PW_Sent_On__c, 'Waits to be sent');
        }
    }

    @IsTest
    static void donationAdapterNamePrefersAPluggedInAdapter() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            Assert.areEqual(
                'Demo',
                PW_ProviderSlotsSlotsSystem.donationAdapterNameFrom(
                    new List<PW_Provider_Adapter__mdt>{
                        adapter('PW_Donation_Manual', 'Donation', 'Manual'),
                        adapter('PW_Donation_Demo', 'Donation', 'Demo')
                    }
                ),
                'A plugged-in Donation adapter names the gifts'
            );
            Assert.areEqual(
                'Manual',
                PW_ProviderSlotsSlotsSystem.donationAdapterNameFrom(new List<PW_Provider_Adapter__mdt>()),
                'Manual when nothing is plugged in'
            );
            Assert.isNotNull(PW_ProviderSlotsSlotsSystem.donationAdapterName(), 'The org always has a name');
        }
    }

    /** Counts adapter deployments instead of starting them. */
    private class Recorder implements PW_ProviderSlotsSlotsSystem.Deployer {
        public Integer calls = 0;

        /**
         * Counts the deployment.
         * @param container the metadata to deploy
         * @return a pretend deployment Id
         */
        public String enqueue(Metadata.DeployContainer container) {
            calls++;
            return '0AfTEST';
        }
    }
}
