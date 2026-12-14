/**
 * Tests for gifts from the donation slot: ProviderSlots.recordGifts needs the PW_Provider_Intake
 * custom permission, then stores gifts through the System class, refuses a reference already
 * recorded, an incomplete gift, and more than 200, and fits its budget; the PW_RecordGiftAction
 * Flow action refuses a user without the permission before any query, passes gifts on 200 at a
 * time, and turns a refused batch into one outcome per gift.
 */
@IsTest(testFor='ApexClass:PW_RecordGiftAction, ApexClass:PW_ProviderSlotsSlotsService')
private class PW_RecordGiftActionTest {
    // An admin holds the PW_Provider_Intake custom permission.
    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    private static String refusalFor(List<PW_GiftInputDto> rows) {
        try {
            new PW_ProviderSlotsSlotsService().recordGifts(rows);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_RecordGiftAction.Request request(Id contactId, String reference) {
        PW_RecordGiftAction.Request request = new PW_RecordGiftAction.Request();
        request.contactId = contactId;
        request.amount = 50;
        request.giftDate = Date.today();
        request.providerReference = reference;
        return request;
    }

    private static PW_GiftInputDto gift(Id contactId, String reference) {
        PW_GiftInputDto gift = new PW_GiftInputDto();
        gift.contactId = contactId;
        gift.amount = 50;
        gift.giftDate = Date.today();
        gift.providerReference = reference;
        return gift;
    }

    private static List<PW_GiftInputDto> gifts(List<Contact> donors, String prefix) {
        List<PW_GiftInputDto> rows = new List<PW_GiftInputDto>();
        for (Integer i = 0; i < donors.size(); i++) {
            rows.add(gift(donors[i].Id, prefix + i));
        }
        return rows;
    }

    private static Integer giftCount() {
        return [SELECT COUNT() FROM PW_Gift__c WITH SYSTEM_MODE LIMIT 10000];
    }

    @IsTest
    static void recordGiftsStoresAGift() {
        System.runAs(admin()) {
            Contact ava = PW_TestDataFactory.createContacts(1)[0];
            List<PW_RecordResultDto> results = new PW_ProviderSlotsSlotsService()
                .recordGifts(new List<PW_GiftInputDto>{ gift(ava.Id, ' DEMO-GIFT-0001 ') });

            Assert.areEqual(1, results.size(), 'One result per gift');
            Assert.isTrue(results[0].success, 'The gift is stored: ' + results[0].errorKey);
            PW_Gift__c saved = [
                SELECT PW_Contact__c, PW_Amount__c, PW_Gift_Date__c, PW_Status__c, PW_Provider_Ref__c, PW_Provider__c
                FROM PW_Gift__c
                WHERE Id = :results[0].recordId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(ava.Id, saved.PW_Contact__c, 'From Ava');
            Assert.areEqual(50, saved.PW_Amount__c, 'For 50');
            Assert.areEqual(Date.today(), saved.PW_Gift_Date__c, 'Given today');
            Assert.areEqual('Received', saved.PW_Status__c, 'Received');
            Assert.areEqual('DEMO-GIFT-0001', saved.PW_Provider_Ref__c, 'With its trimmed reference');
            Assert.isNotNull(saved.PW_Provider__c, 'Naming the adapter that recorded it');
        }
    }

    @IsTest
    static void recordGiftsRefusesAGiftAlreadyRecorded() {
        System.runAs(admin()) {
            Contact ava = PW_TestDataFactory.createContacts(1)[0];
            PW_TestDataFactoryProviderSlots.gift()
                .put('PW_Contact__c', ava.Id)
                .put('PW_Provider_Ref__c', 'DEMO-GIFT-0001')
                .insertOne();
            List<PW_RecordResultDto> results = new PW_ProviderSlotsSlotsService()
                .recordGifts(
                    new List<PW_GiftInputDto>{
                        gift(ava.Id, 'demo-gift-0001'),
                        gift(ava.Id, 'DEMO-GIFT-0002'),
                        gift(ava.Id, 'DEMO-GIFT-0002')
                    }
                );

            Assert.areEqual(PW_ProviderSlotsSlotsService.LABEL_REPLAYED, results[0].errorKey, 'Already recorded');
            Assert.isFalse(results[0].success, 'Not stored again');
            Assert.isTrue(results[1].success, 'A new reference is stored');
            Assert.areEqual(
                PW_ProviderSlotsSlotsService.LABEL_REPLAYED,
                results[2].errorKey,
                'The same reference twice in one call is stored once'
            );
            Assert.areEqual(2, giftCount(), 'Ava has the first gift and one new one');
        }
    }

    @IsTest
    static void recordGiftsRefusesIncompleteGifts() {
        System.runAs(admin()) {
            Contact ava = PW_TestDataFactory.createContacts(1)[0];
            PW_GiftInputDto free = gift(ava.Id, 'FREE');
            free.amount = 0;
            PW_GiftInputDto undated = gift(ava.Id, 'UNDATED');
            undated.giftDate = null;
            PW_GiftInputDto huge = gift(ava.Id, 'HUGE');
            huge.amount = 1000000000000.00;
            List<PW_RecordResultDto> results = new PW_ProviderSlotsSlotsService()
                .recordGifts(
                    new List<PW_GiftInputDto>{
                        null,
                        gift(null, 'NO-DONOR'),
                        gift(UserInfo.getUserId(), 'NOT-A-CONTACT'),
                        gift(ava.Id, ' '),
                        gift(ava.Id, 'R'.repeat(256)),
                        free,
                        undated,
                        huge
                    }
                );

            for (PW_RecordResultDto result : results) {
                Assert.isFalse(result.success, 'An incomplete gift is not stored');
                Assert.areEqual(PW_Exception.LABEL_VALIDATION, result.errorKey, 'It needs a fix');
            }
            Assert.areEqual(0, giftCount(), 'No gift is saved');
            Assert.isTrue(new PW_ProviderSlotsSlotsService().recordGifts(null).isEmpty(), 'No gifts, no results');
        }
    }

    @IsTest
    static void recordGiftsRefusesMoreThan200() {
        System.runAs(admin()) {
            List<PW_GiftInputDto> rows = new List<PW_GiftInputDto>();
            for (Integer i = 0; i <= PW_ProviderSlotsSlotsService.MAX_GIFTS; i++) {
                rows.add(gift(null, 'GIFT-' + i));
            }
            String refusal;
            try {
                new PW_ProviderSlotsSlotsService().recordGifts(rows);
            } catch (PW_Exception error) {
                refusal = error.getLabelKey();
            }
            Assert.areEqual(PW_ProviderSlotsSlotsService.LABEL_TOO_MANY, refusal, '201 gifts are refused');
            Assert.areEqual(0, giftCount(), 'No gift is saved');
        }
    }

    @IsTest
    static void aGiftNeedsTheProviderIntakePermission() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        PW_TestDataFactoryProviderSlots.gift()
            .put('PW_Contact__c', ava.Id)
            .put('PW_Provider_Ref__c', 'OLD')
            .insertOne();
        List<PW_GiftInputDto> rows = new List<PW_GiftInputDto>{ gift(ava.Id, 'DEMO-GIFT-0001'), gift(ava.Id, 'OLD') };
        rows[0].amount = 20.00;
        User coordinator = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        );
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        User adapter = admin();
        String coordinatorRefusal;
        String nobodyRefusal;
        List<PW_RecordResultDto> results;
        System.runAs(coordinator) {
            coordinatorRefusal = refusalFor(rows);
        }
        System.runAs(nobody) {
            nobodyRefusal = refusalFor(rows);
        }
        Integer giftsBefore = giftCount();
        System.runAs(adapter) {
            results = new PW_ProviderSlotsSlotsService().recordGifts(rows);
        }

        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, coordinatorRefusal, 'A coordinator is refused');
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, nobodyRefusal, 'A user with no access is refused');
        Assert.areEqual(1, giftsBefore, 'No gift is saved for them');
        Assert.isTrue(results[0].success, 'A user with the permission stores it: ' + results[0].errorKey);
        PW_Gift__c saved = [
            SELECT PW_Contact__c, PW_Amount__c
            FROM PW_Gift__c
            WHERE Id = :results[0].recordId
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(ava.Id, saved.PW_Contact__c, 'For Ava');
        Assert.areEqual(20.00, saved.PW_Amount__c, 'For 20.00');
        Assert.areEqual(
            PW_ProviderSlotsSlotsService.LABEL_REPLAYED,
            results[1].errorKey,
            'A reference already recorded is still refused'
        );
    }

    @IsTest
    static void recordGiftsStores200WithinBudget() {
        System.runAs(admin()) {
            List<PW_GiftInputDto> rows = gifts(PW_TestDataFactory.createContacts(200), 'BULK-');
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            Integer cpuBefore = Limits.getCpuTime();
            List<PW_RecordResultDto> results = new PW_ProviderSlotsSlotsService().recordGifts(rows);
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Integer cpu = Limits.getCpuTime() - cpuBefore;
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'One result per gift');
            for (PW_RecordResultDto result : results) {
                Assert.isTrue(result.success, 'Every gift is stored: ' + result.errorKey);
            }
            Assert.areEqual(200, giftCount(), '200 gifts are saved');
            Assert.isTrue(queries <= 2, 'At most 2 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 1, 'At most 1 DML statement, used ' + dml);
            Assert.isTrue(cpu <= 1000, 'At most 1000 ms of CPU, used ' + cpu);
        }
    }

    @IsTest
    static void storesAGiftFromAFlow() {
        System.runAs(admin()) {
            Contact ava = PW_TestDataFactory.createContacts(1)[0];
            List<PW_RecordGiftAction.Result> outcomes = PW_RecordGiftAction.record(
                new List<PW_RecordGiftAction.Request>{
                    request(ava.Id, 'DEMO-GIFT-0001'),
                    request(ava.Id, 'DEMO-GIFT-0001')
                }
            );
            Assert.isTrue(outcomes[0].success, 'Stored: ' + outcomes[0].errorKey);
            Assert.isNotNull(outcomes[0].recordId, 'With the new Gift');
            Assert.isFalse(outcomes[1].success, 'The same reference again is refused');
            Assert.areEqual(PW_ProviderSlotsSlotsService.LABEL_REPLAYED, outcomes[1].errorKey, 'As already recorded');
        }
    }

    @IsTest
    static void passesGiftsOn200AtATime() {
        System.runAs(admin()) {
            Contact ava = PW_TestDataFactory.createContacts(1)[0];
            List<PW_RecordGiftAction.Request> requests = new List<PW_RecordGiftAction.Request>();
            for (Integer i = 0; i <= PW_ProviderSlotsSlotsService.MAX_GIFTS; i++) {
                requests.add(request(ava.Id, 'BULK-' + i));
            }
            Test.startTest();
            List<PW_RecordGiftAction.Result> outcomes = PW_RecordGiftAction.record(requests);
            Test.stopTest();
            Assert.areEqual(201, outcomes.size(), 'One outcome per gift');
            for (PW_RecordGiftAction.Result outcome : outcomes) {
                Assert.isTrue(outcome.success, 'Every gift is stored: ' + outcome.errorKey);
            }
        }
    }

    @IsTest
    static void aUserWithoutTheIntakePermissionIsRefusedBeforeAnyQuery() {
        User coordinator = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        );
        List<PW_RecordGiftAction.Result> outcomes;
        Integer queries;
        System.runAs(coordinator) {
            Integer queriesBefore = Limits.getQueries();
            outcomes = PW_RecordGiftAction.record(
                new List<PW_RecordGiftAction.Request>{ request(null, 'A'), request(null, 'B') }
            );
            queries = Limits.getQueries() - queriesBefore;
        }
        Assert.areEqual(2, outcomes.size(), 'One outcome per gift');
        for (PW_RecordGiftAction.Result outcome : outcomes) {
            Assert.isFalse(outcome.success, 'Not stored');
            Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, outcome.errorKey, 'Without the intake permission');
        }
        Assert.areEqual(0, queries, 'Refused before any query');
        Assert.areEqual(0, giftCount(), 'No gift is saved');
    }

    @IsTest
    static void aRefusedBatchRefusesEachGift() {
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsSlotsService', new RefusingSlots());
        List<PW_RecordGiftAction.Result> outcomes;
        System.runAs(admin()) {
            outcomes = PW_RecordGiftAction.record(
                new List<PW_RecordGiftAction.Request>{ request(null, 'A'), request(null, 'B') }
            );
        }
        Assert.areEqual(2, outcomes.size(), 'One outcome per gift');
        for (PW_RecordGiftAction.Result outcome : outcomes) {
            Assert.isFalse(outcome.success, 'Not stored');
            Assert.areEqual(PW_ProviderSlotsSlotsService.LABEL_TOO_MANY, outcome.errorKey, 'With the batch refusal');
        }
    }

    /**
     * A Slots service that refuses every batch of gifts.
     */
    private class RefusingSlots implements PW_IProviderSlotsSlotsService {
        /**
         * Not used.
         * @return nothing
         */
        public List<PW_SlotStatusDto> getSlotStatuses() {
            return null;
        }

        /**
         * Not used.
         * @param input the answers
         * @return nothing
         */
        public PW_SlotStatusDto configureSlot(PW_SlotConfigInputDto input) {
            return null;
        }

        /**
         * Not used.
         * @param slot the slot
         * @return nothing
         */
        public PW_SlotStatusDto sendTestRequest(String slot) {
            return null;
        }

        /**
         * Refuses the batch.
         * @param gifts the gifts
         * @return never returns
         */
        public List<PW_RecordResultDto> recordGifts(List<PW_GiftInputDto> gifts) {
            throw PW_Exception.validation(PW_ProviderSlotsSlotsService.LABEL_TOO_MANY, 'Refused');
        }

        /**
         * Not used.
         * @return nothing
         */
        public String getGiveLink() {
            return null;
        }
    }
}
