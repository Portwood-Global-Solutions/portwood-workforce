/**
 * Tests for PW_ProviderRequestOutbox: each saved request gets its own 128-bit random Correlation
 * ID and the slot's active adapter, keeps its record and details, and waits unsent.
 */
@IsTest(testFor='ApexClass:PW_ProviderRequestOutbox, ApexClass:PW_ProviderSlotsRequestsSystem')
private class PW_ProviderRequestOutboxTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static List<PW_Provider_Outbox__c> saved() {
        return [
            SELECT
                PW_Slot__c,
                PW_Adapter_Name__c,
                PW_Action__c,
                PW_Record_Id__c,
                PW_Correlation_Id__c,
                PW_Payload_Json__c,
                PW_Sent_On__c
            FROM PW_Provider_Outbox__c
            WITH SYSTEM_MODE
            ORDER BY PW_Correlation_Id__c
            LIMIT 1000
        ];
    }

    @IsTest
    static void savesOneRequestAndAnswersItsCorrelationId() {
        System.runAs(runner()) {
            Id payoutId = PW_TestDataFactoryProviderSlots.payout().insertOne().Id;
            String correlationId = PW_ProviderRequestOutbox.save(
                PW_ProviderRequestOutbox.request('Stipend', 'Send', new Map<String, Object>{ 'amount' => 25 })
                    .about(payoutId)
            );
            List<PW_Provider_Outbox__c> rows = saved();
            Assert.areEqual(1, rows.size(), 'One saved');
            Assert.areEqual(correlationId, rows[0].PW_Correlation_Id__c, 'Answers its Correlation ID');
            Assert.isTrue(Pattern.matches('[0-9a-f]{32}', correlationId), '128 random bits in hex');
            Assert.areEqual('Stipend', rows[0].PW_Slot__c, 'Slot');
            Assert.areEqual('Send', rows[0].PW_Action__c, 'Action');
            Assert.areEqual(String.valueOf(payoutId), rows[0].PW_Record_Id__c, 'Record');
            Assert.areEqual('{"amount":25}', rows[0].PW_Payload_Json__c, 'Details as JSON');
            Assert.areEqual(
                PW_ProviderRequestOutbox.adapterFor('Stipend'),
                rows[0].PW_Adapter_Name__c,
                'The active adapter'
            );
            Assert.isNull(rows[0].PW_Sent_On__c, 'Not sent yet');
        }
    }

    @IsTest
    static void eachRequestGetsItsOwnCorrelationIdBeforeItIsSaved() {
        System.runAs(runner()) {
            List<PW_ProviderRequestOutbox.Request> requests = new List<PW_ProviderRequestOutbox.Request>();
            Set<String> ids = new Set<String>();
            for (Integer i = 0; i < 200; i++) {
                PW_ProviderRequestOutbox.Request request = PW_ProviderRequestOutbox.request(
                    'Payment',
                    'Checkout',
                    null
                );
                ids.add(request.correlationId);
                requests.add(request);
            }
            Assert.areEqual(200, ids.size(), 'All different before saving');
            Test.startTest();
            List<String> answered = PW_ProviderRequestOutbox.save(requests);
            Assert.areEqual(1, Limits.getDmlStatements(), 'One save for 200');
            Test.stopTest();
            Assert.areEqual(200, new Set<String>(answered).size(), 'Answered in order, all different');
            Assert.areEqual(requests[7].correlationId, answered[7], 'In order');
            Assert.areEqual(200, saved().size(), 'All saved');
            Assert.isNull(saved()[0].PW_Payload_Json__c, 'No details');
        }
    }

    private static PW_Provider_Adapter__mdt adapter(String name, String kind, Boolean active) {
        return new PW_Provider_Adapter__mdt(
            DeveloperName = name,
            PW_Slot__c = 'Background Check',
            PW_Kind__c = kind,
            PW_Adapter_Name__c = kind == 'Manual' ? 'Manual' : 'Checkr',
            PW_Active__c = active
        );
    }

    @IsTest
    static void aPluggedInAdapterWinsOverTheShippedManualOne() {
        System.runAs(runner()) {
            PW_Provider_Adapter__mdt manual = adapter('PW_Background_Check_Manual', 'Manual', true);
            PW_Provider_Adapter__mdt pluggedIn = adapter('PW_Background_Check_Plugged_In', 'Demo', true);
            Assert.areEqual(
                'Checkr',
                PW_ProviderRequestOutbox.adapterFrom(
                    'Background Check',
                    new List<PW_Provider_Adapter__mdt>{ manual, pluggedIn }
                ),
                'The plugged-in adapter, as Set up Portwood shows it'
            );
            Assert.areEqual(
                'Checkr',
                PW_ProviderRequestOutbox.adapterFrom(
                    'Background Check',
                    new List<PW_Provider_Adapter__mdt>{ pluggedIn, manual }
                ),
                'Whatever the order'
            );
            pluggedIn.PW_Active__c = false;
            Assert.areEqual(
                'Manual',
                PW_ProviderRequestOutbox.adapterFrom(
                    'Background Check',
                    new List<PW_Provider_Adapter__mdt>{ manual, pluggedIn }
                ),
                'Manual once the plugged-in adapter is off'
            );
            pluggedIn.PW_Active__c = true;
            pluggedIn.PW_Handler_Class__c = ' PW_CheckrAdapter ';
            Assert.areEqual(
                'PW_CheckrAdapter',
                PW_ProviderRequestOutbox.adapterFrom(
                    'Background Check',
                    new List<PW_Provider_Adapter__mdt>{ manual, pluggedIn }
                ),
                'Its class, when it names one'
            );
        }
    }

    @IsTest
    static void aSlotWithNoActiveAdapterNamesManual() {
        System.runAs(runner()) {
            Assert.areEqual(
                'Manual',
                PW_ProviderRequestOutbox.adapterFor('No Such Slot'),
                'Manual when none is active'
            );
            for (String slot : new List<String>{ 'Background Check', 'Payment', 'Donation', 'Stipend' }) {
                Assert.isTrue(String.isNotBlank(PW_ProviderRequestOutbox.adapterFor(slot)), 'Named for ' + slot);
            }
        }
    }
}
