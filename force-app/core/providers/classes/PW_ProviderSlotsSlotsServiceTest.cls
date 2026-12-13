/**
 * Tests for the Slots part of the Provider Slots service (PRV-001): slot statuses and the Give
 * link. Provider Adapters are custom metadata, so the adapter cases use records built in memory.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsSlotsService')
private class PW_ProviderSlotsSlotsServiceTest {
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

    @IsTest
    static void operationsNotBuiltYetSayso() {
        System.runAs(admin()) {
            PW_ProviderSlotsSlotsService service = new PW_ProviderSlotsSlotsService();
            List<String> refused = new List<String>();
            try {
                service.configureSlot(null);
            } catch (PW_Exception error) {
                refused.add(error.getLabelKey());
            }
            try {
                service.sendTestRequest('Payment');
            } catch (PW_Exception error) {
                refused.add(error.getLabelKey());
            }
            try {
                service.recordGifts(null);
            } catch (PW_Exception error) {
                refused.add(error.getLabelKey());
            }
            Assert.areEqual(
                new List<String>{ 'PW_Error_Not_Implemented', 'PW_Error_Not_Implemented', 'PW_Error_Not_Implemented' },
                refused,
                'Unbuilt operations should say not built yet'
            );
        }
    }
}
