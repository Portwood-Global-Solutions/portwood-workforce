/**
 * Tests for PW_ProviderSlotsStipendsService: a volunteer's own claims, on their own assignments
 * only, the staff review with the Yearly Stipend Limit, payout batches with their requests and CSV,
 * and payout results stored only against the Correlation ID of an open Payout, as an allowed next
 * step, by a holder of the PW_Provider_Intake custom permission. The Slots part and Messaging are
 * test doubles.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsStipendsService')
private class PW_ProviderSlotsStipendsServiceTest {
    private static final List<PW_TemplatedSendDto> MAIL = new List<PW_TemplatedSendDto>();
    private static final PW_IProviderSlotsStipendsService SERVICE = new PW_ProviderSlotsStipendsService();
    private static Boolean stipendSlotOn = true;

    private static void stubOut(Boolean stipendsOn, Decimal yearlyLimit) {
        PW_ProviderSlotsStipendsService.settingsOverride = (PW_Settings__mdt) JSON.deserialize(
            JSON.serialize(
                new Map<String, Object>{
                    'PW_Stipends_Enabled__c' => stipendsOn,
                    'PW_Stipend_Year_Limit__c' => yearlyLimit
                }
            ),
            PW_Settings__mdt.class
        );
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsSlotsService', new StipendSlot());
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', new Mailbox());
    }

    private static User staff(String permissionSetGroup) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ permissionSetGroup });
    }

    private static PW_ExpenseClaimInputDto mileage(Decimal miles) {
        PW_ExpenseClaimInputDto claim = new PW_ExpenseClaimInputDto();
        claim.kind = 'Mileage';
        claim.claimDate = Date.today().addDays(-1);
        claim.miles = miles;
        claim.description = 'Food delivery route';
        claim.receipt = new PW_FileInputDto();
        claim.receipt.fileName = 'odometer.jpg';
        claim.receipt.fileBase64 = EncodingUtil.base64Encode(Blob.valueOf('a small jpeg'));
        return claim;
    }

    private static List<PW_Expense_Claim__c> claims(List<Contact> people, String status, Date spentOn) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Expense_Claim__c.PW_Contact__c => person.Id,
                    PW_Expense_Claim__c.PW_Category__c => 'Supplies',
                    PW_Expense_Claim__c.PW_Amount__c => 20,
                    PW_Expense_Claim__c.PW_Spent_On__c => spentOn,
                    PW_Expense_Claim__c.PW_Status__c => status
                }
            );
        }
        return PW_TestDataFactoryProviderSlots.expenseClaim().insertRows(rows);
    }

    // A Sent batch with one payout per person, Request IDs key-0, key-1, ...
    private static List<PW_Payout__c> sentPayouts(List<Contact> people, Decimal amount) {
        PW_Payout_Batch__c batch = PW_TestDataFactoryProviderSlots.payoutBatch()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Payout_Batch__c.PW_Status__c => 'Sent',
                        PW_Payout_Batch__c.PW_Period_Start__c => Date.today(),
                        PW_Payout_Batch__c.PW_Period_End__c => Date.today()
                    }
                }
            )[0];
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < people.size(); i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Payout__c.PW_Payout_Batch__c => batch.Id,
                    PW_Payout__c.PW_Contact__c => people[i].Id,
                    PW_Payout__c.PW_Amount__c => amount,
                    PW_Payout__c.PW_Status__c => 'Sent',
                    PW_Payout__c.PW_Request_Id__c => 'key-' + i
                }
            );
        }
        return PW_TestDataFactoryProviderSlots.payout().insertRows(rows);
    }

    private static PW_PayoutResultDto payoutResult(String key, String status) {
        PW_PayoutResultDto result = new PW_PayoutResultDto();
        result.requestKey = key;
        result.status = status;
        result.providerReference = 'DEMO-PO-' + key;
        return result;
    }

    private static String submitRefusal(PW_Identity identity, PW_ExpenseClaimInputDto claim) {
        try {
            SERVICE.submitMyExpenseClaim(identity, claim);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_DateRangeDto lastMonth() {
        PW_DateRangeDto range = new PW_DateRangeDto();
        range.startDate = Date.today().toStartOfMonth().addMonths(-1);
        range.endDate = Date.today().toStartOfMonth().addDays(-1);
        return range;
    }

    @IsTest
    static void aVolunteerClaimsMileageWithAReceipt() {
        stubOut(true, null);
        PW_TestDataFactoryProviderSlots.stipendRule()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Mile',
                        PW_Stipend_Rule__c.PW_Rate__c => 0.50
                    }
                }
            );
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        PW_ExpenseClaimInputDto claim = mileage(24);
        claim.assignmentId = PW_TestDataFactoryScheduling.assignment().withContact(ava.Id).insertOne().Id;
        PW_ExpenseClaimViewDto view;
        Integer queries;
        Integer statements;
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            Test.startTest();
            view = SERVICE.submitMyExpenseClaim(new PW_Identity(ava.Id, PW_Identity.MODE_MAGIC_LINK, null), claim);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.isTrue(queries <= 3, 'At most 3 queries: ' + queries);
        Assert.isTrue(statements <= 3, 'At most 3 DML statements: ' + statements);
        Assert.areEqual('Mileage', view.kind, 'Mileage');
        Assert.areEqual('Submitted', view.status, 'Waiting for approval');
        PW_Expense_Claim__c saved = [
            SELECT PW_Contact__c, PW_Miles__c, PW_Amount__c, PW_Description__c, PW_Receipt_File_Id__c, PW_Booking__c
            FROM PW_Expense_Claim__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(ava.Id, saved.PW_Contact__c, 'For the signed-in volunteer');
        Assert.areEqual(claim.assignmentId, saved.PW_Booking__c, 'On the volunteer\'s own assignment');
        Assert.areEqual(24, saved.PW_Miles__c, 'The miles');
        Assert.areEqual(12.00, saved.PW_Amount__c, 'Miles times the rate');
        Assert.areEqual(
            'odometer.jpg',
            [SELECT Title FROM ContentDocument WHERE Id = :saved.PW_Receipt_File_Id__c WITH SYSTEM_MODE].Title,
            'The receipt photo'
        );
    }

    @IsTest
    static void badClaimsAreRefused() {
        stubOut(true, null);
        PW_Identity ava = new PW_Identity(
            PW_TestDataFactory.createContacts(1)[0].Id,
            PW_Identity.MODE_MAGIC_LINK,
            null
        );
        List<PW_ExpenseClaimInputDto> bad = new List<PW_ExpenseClaimInputDto>{ null, mileage(null), mileage(-1) };
        for (Integer i = 0; i < 6; i++) {
            PW_ExpenseClaimInputDto supplies = mileage(null);
            supplies.kind = 'Supplies';
            supplies.amount = 30;
            bad.add(supplies);
        }
        bad[3].receipt = null;
        bad[4].amount = null;
        bad[5].amount = -10;
        bad[6].claimDate = Date.today().addDays(5);
        bad[7].receipt.fileBase64 = 'a'.repeat(2796205);
        bad[8].receipt.fileName = 'receipt.exe';
        PW_ExpenseClaimInputDto notMine = mileage(null);
        notMine.kind = 'Supplies';
        notMine.amount = 30;
        notMine.assignmentId = PW_TestDataFactoryScheduling.assignment().insertOne().Id;
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            for (Integer i = 0; i < bad.size(); i++) {
                Assert.areEqual('PW_Error_Validation', submitRefusal(ava, bad[i]), 'Case ' + i);
            }
            Assert.areEqual('PW_Error_Validation', submitRefusal(ava, mileage(10)), 'No mileage rule and no amount');
            Assert.areEqual(
                'PW_Error_Not_Authorized',
                submitRefusal(new PW_Identity(ava.contactId, PW_Identity.MODE_KIOSK, null), mileage(10)),
                'A kiosk is not a volunteer'
            );
            Assert.areEqual('PW_Error_Not_Authorized', submitRefusal(null, mileage(10)), 'No identity');
            Assert.areEqual('PW_Error_Not_Found', submitRefusal(ava, notMine), 'Someone else\'s assignment');
            stubOut(false, null);
            Assert.areEqual('PW_Error_Feature_Off', submitRefusal(ava, mileage(10)), 'Stipends off');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Expense_Claim__c WITH SYSTEM_MODE], 'Nothing saved');
    }

    @IsTest
    static void aSuppliesClaimKeepsItsAmount() {
        stubOut(true, null);
        PW_ExpenseClaimInputDto supplies = mileage(null);
        supplies.kind = 'Supplies';
        supplies.amount = 30;
        PW_ExpenseClaimViewDto view;
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            view = SERVICE
                .submitMyExpenseClaim(
                    new PW_Identity(PW_TestDataFactory.createContacts(1)[0].Id, PW_Identity.MODE_MAGIC_LINK, null),
                    supplies
                );
        }
        Assert.areEqual(30, view.amount, 'The amount given');
    }

    @IsTest
    static void staffListClaimsByStatus() {
        stubOut(true, null);
        List<Contact> people = PW_TestDataFactory.createContacts(3);
        claims(new List<Contact>{ people[0], people[1] }, 'Submitted', Date.today());
        claims(new List<Contact>{ people[2] }, 'Approved', Date.today());
        User casey = staff('PW_Coordinator');
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(casey) {
            Assert.areEqual(2, SERVICE.listExpenseClaims(new List<String>{ 'Submitted' }).size(), 'Submitted');
            List<PW_ExpenseClaimViewDto> all = SERVICE.listExpenseClaims(null);
            Assert.areEqual(3, all.size(), 'All of them');
            Assert.isNotNull(all[0].contactName, 'With the name');
            String refused;
            try {
                SERVICE.listExpenseClaims(new List<String>{ 'Lost' });
            } catch (PW_Exception error) {
                refused = error.getLabelKey();
            }
            Assert.areEqual('PW_Error_Validation', refused, 'Not a status');
        }
        System.runAs(una) {
            Assert.areEqual(0, SERVICE.listExpenseClaims(null).size(), 'No access, no rows');
        }
    }

    @IsTest
    static void twoHundredClaimsAreListedAndDecidedWithinBudget() {
        stubOut(true, null);
        User casey = staff('PW_Coordinator');
        List<Id> claimIds = new List<Id>();
        System.runAs(casey) {
            for (
                PW_Expense_Claim__c claim : claims(PW_TestDataFactory.createContacts(200), 'Submitted', Date.today())
            ) {
                claimIds.add(claim.Id);
            }
            Test.startTest();
            Assert.areEqual(200, SERVICE.listExpenseClaims(new List<String>{ 'Submitted' }).size(), 'All listed');
            Assert.areEqual(1, Limits.getQueries(), 'One query to list');
            List<PW_RecordResultDto> outcomes = SERVICE.decideExpenseClaims(claimIds, 'Approved', null);
            Assert.isTrue(Limits.getQueries() <= 3, 'Two queries to decide');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'At most 2 DML statements');
            Test.stopTest();
            Assert.isTrue(outcomes[199].success, 'All approved');
        }
        Assert.areEqual(200, MAIL.size(), 'Each person told');
        Assert.areEqual('PW_Claim_Approved', MAIL[0].templateKey, 'Approved');
    }

    @IsTest
    static void approvingAndRejectingClaims() {
        stubOut(true, null);
        User casey = staff('PW_Coordinator');
        System.runAs(casey) {
            List<PW_Expense_Claim__c> given = claims(PW_TestDataFactory.createContacts(2), 'Submitted', Date.today());
            List<Contact> other = PW_TestDataFactory.createContacts(1);
            List<PW_RecordResultDto> outcomes = SERVICE
                .decideExpenseClaims(new List<Id>{ given[0].Id, other[0].Id }, 'Approved', null);
            Assert.isTrue(outcomes[0].success, 'Approved');
            Assert.areEqual('PW_Error_Not_Found', outcomes[1].errorKey, 'Not a claim');
            outcomes = SERVICE.decideExpenseClaims(new List<Id>{ given[1].Id, given[0].Id }, 'Declined', 'No receipt');
            Assert.isTrue(outcomes[0].success, 'Rejected');
            Assert.areEqual('PW_Error_Validation', outcomes[1].errorKey, 'Already decided');
        }
        Map<String, PW_Expense_Claim__c> byStatus = new Map<String, PW_Expense_Claim__c>();
        for (PW_Expense_Claim__c claim : [
            SELECT PW_Status__c, PW_Approved_By__c, PW_Decision_Note__c
            FROM PW_Expense_Claim__c
            WITH SYSTEM_MODE
        ]) {
            byStatus.put(claim.PW_Status__c, claim);
        }
        Assert.areEqual(casey.Id, byStatus.get('Approved').PW_Approved_By__c, 'Approved by the coordinator');
        Assert.areEqual('No receipt', byStatus.get('Rejected').PW_Decision_Note__c, 'With the reason');
        Assert.areEqual('PW_Claim_Rejected', MAIL[1].templateKey, 'Rejection email');
        Assert.areEqual('No receipt', MAIL[1].mergeValues.get('reason'), 'With the reason');
    }

    @IsTest
    static void badDecisionCallsAreRefused() {
        stubOut(true, null);
        List<Id> tooMany = new Id[201];
        List<String> refusals = new List<String>();
        System.runAs(staff('PW_Coordinator')) {
            for (
                List<Object> call : new List<List<Object>>{
                    new List<Object>{ tooMany, 'Approved', null },
                    new List<Object>{ new List<Id>(), 'Maybe', null },
                    new List<Object>{ null, 'Approved', null },
                    new List<Object>{ new List<Id>(), 'Declined', 'x'.repeat(256) }
                }
            ) {
                try {
                    SERVICE.decideExpenseClaims((List<Id>) call[0], (String) call[1], (String) call[2]);
                } catch (PW_Exception error) {
                    refusals.add(error.getLabelKey());
                }
            }
        }
        Assert.areEqual(
            new List<String>{
                'PW_Error_Too_Many',
                'PW_Error_Validation',
                'PW_Error_Validation',
                'PW_Error_Validation'
            },
            refusals,
            'Each refused'
        );
    }

    @IsTest
    static void approvingPastTheYearlyLimitNeedsANote() {
        stubOut(true, 600);
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        sentPayouts(new List<Contact>{ ava }, 590);
        User casey = staff('PW_Coordinator');
        System.runAs(casey) {
            PW_Expense_Claim__c claim = claims(new List<Contact>{ ava }, 'Submitted', Date.today())[0];
            List<Id> ids = new List<Id>{ claim.Id };
            Assert.areEqual(
                'PW_Error_Prv_Needs_Note',
                SERVICE.decideExpenseClaims(ids, 'Approved', null)[0].errorKey,
                'Over the limit without a note'
            );
            Assert.isTrue(SERVICE.decideExpenseClaims(ids, 'Approved', 'Board approved')[0].success, 'With a note');
        }
        PW_Expense_Claim__c after = [
            SELECT PW_Status__c, PW_Decision_Note__c
            FROM PW_Expense_Claim__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Approved', after.PW_Status__c, 'Approved');
        Assert.areEqual('Board approved', after.PW_Decision_Note__c, 'The note is kept');
    }

    @IsTest
    static void aBatchGathersLastMonthsApprovedClaims() {
        stubOut(true, null);
        List<Contact> people = PW_TestDataFactory.createContacts(3);
        Date lastMonth = Date.today().toStartOfMonth().addMonths(-1);
        claims(new List<Contact>{ people[0], people[0], people[1] }, 'Approved', lastMonth.addDays(3));
        PW_Expense_Claim__c thisMonth = claims(new List<Contact>{ people[2] }, 'Approved', Date.today())[0];
        PW_PayoutBatchViewDto view;
        Integer statements;
        System.runAs(staff('PW_Admin')) {
            Test.startTest();
            view = SERVICE.buildPayoutBatch(lastMonth());
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.isTrue(statements <= 4, 'Batch, payouts, publish, claims: ' + statements);
        Assert.areEqual(2, view.payouts, 'One payout per person');
        Assert.areEqual(60, view.total, 'The total');
        Assert.areEqual('Draft', view.status, 'A draft');
        Assert.areEqual(0, view.overYearLimit, 'No limit set');
        List<PW_Payout__c> payouts = [
            SELECT PW_Contact__c, PW_Amount__c, PW_Request_Id__c, PW_Over_Year_Limit__c
            FROM PW_Payout__c
            WHERE PW_Contact__c = :people[0].Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(40, payouts[0].PW_Amount__c, 'Two claims for one person');
        Assert.isNotNull(payouts[0].PW_Request_Id__c, 'With a Correlation ID');
        Assert.areEqual(
            3,
            [SELECT COUNT() FROM PW_Expense_Claim__c WHERE PW_Payout__c != NULL WITH SYSTEM_MODE],
            'Last month claims point at payouts'
        );
        Assert.isNull(
            [SELECT PW_Payout__c FROM PW_Expense_Claim__c WHERE Id = :thisMonth.Id WITH SYSTEM_MODE].PW_Payout__c,
            'This month waits'
        );
    }

    @IsTest
    static void aBatchFlagsPayoutsPastTheYearlyLimit() {
        stubOut(true, 30);
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        claims(people, 'Approved', Date.today().toStartOfMonth().addMonths(-1));
        PW_Payout_Batch__c earlier = PW_TestDataFactoryProviderSlots.payoutBatch()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Payout_Batch__c.PW_Period_Start__c => lastMonth().startDate,
                        PW_Payout_Batch__c.PW_Period_End__c => lastMonth().endDate
                    }
                }
            )[0];
        PW_TestDataFactoryProviderSlots.payout()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Payout__c.PW_Payout_Batch__c => earlier.Id,
                        PW_Payout__c.PW_Contact__c => people[0].Id,
                        PW_Payout__c.PW_Amount__c => 15,
                        PW_Payout__c.PW_Status__c => 'Paid'
                    }
                }
            );
        PW_PayoutBatchViewDto view;
        System.runAs(staff('PW_Admin')) {
            view = SERVICE.buildPayoutBatch(lastMonth());
        }
        Assert.areEqual(1, view.overYearLimit, 'Only the person already paid this year goes over');
    }

    private static String batchRefusal(PW_DateRangeDto range) {
        try {
            SERVICE.buildPayoutBatch(range);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void badBatchCallsAreRefused() {
        stubOut(true, null);
        PW_DateRangeDto backwards = lastMonth();
        backwards.endDate = backwards.startDate.addDays(-1);
        List<String> refusals = new List<String>();
        System.runAs(staff('PW_Admin')) {
            refusals.add(batchRefusal(backwards));
            refusals.add(batchRefusal(null));
            refusals.add(batchRefusal(new PW_DateRangeDto()));
            stipendSlotOn = false;
            refusals.add(batchRefusal(lastMonth()));
        }
        Assert.areEqual(
            new List<String>{
                'PW_Error_Validation',
                'PW_Error_Validation',
                'PW_Error_Validation',
                'PW_Error_Prv_Slot_Not_Ready'
            },
            refusals,
            'Each refused'
        );
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Payout_Batch__c WITH SYSTEM_MODE], 'No batch saved');
    }

    @IsTest
    static void aBatchExportsAsCsv() {
        stubOut(true, null);
        List<Contact> people = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{ Contact.LastName => 'Reed' },
                new Map<SObjectField, Object>{ Contact.FirstName => null, Contact.LastName => '=SUM(A1)' }
            }
        );
        Id batchId = sentPayouts(people, 30)[0].PW_Payout_Batch__c;
        PW_FileLinkDto link;
        String refused;
        System.runAs(staff('PW_Admin')) {
            link = SERVICE.exportPayoutCsv(batchId);
            try {
                SERVICE.exportPayoutCsv(people[0].Id);
            } catch (PW_Exception error) {
                refused = error.getLabelKey();
            }
        }
        Assert.isTrue(link.fileName.endsWith('.csv'), 'A CSV');
        String csv = [SELECT VersionData FROM ContentVersion WHERE Id = :link.contentVersionId WITH SYSTEM_MODE]
            .VersionData.toString();
        List<String> lines = csv.trim().split('\r\n');
        Assert.areEqual(3, lines.size(), 'A header and two payouts');
        Assert.isTrue(csv.contains('"30.00"'), 'With the amounts');
        Assert.isTrue(csv.contains('\'=SUM(A1)'), 'A formula is kept as text');
        Assert.areEqual('PW_Error_Not_Found', refused, 'Not a batch');
    }

    @IsTest
    static void paidResultsCompleteTheBatch() {
        stubOut(true, null);
        List<PW_Payout__c> payouts = sentPayouts(PW_TestDataFactory.createContacts(2), 30);
        PW_PayoutResultDto first = payoutResult('key-0', 'Paid');
        first.payoutId = payouts[0].Id;
        List<PW_RecordResultDto> outcomes;
        System.runAs(staff('PW_Admin')) {
            outcomes = SERVICE
                .recordPayoutResults(new List<PW_PayoutResultDto>{ first, payoutResult('key-1', 'Paid') });
        }
        Assert.isTrue(outcomes[0].success, 'The first stored');
        Assert.isTrue(outcomes[1].success, 'The second stored');
        PW_Payout__c paid = [
            SELECT PW_Status__c, PW_Provider_Ref__c, PW_Paid_On__c
            FROM PW_Payout__c
            WHERE Id = :payouts[0].Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Paid', paid.PW_Status__c, 'Paid');
        Assert.areEqual('DEMO-PO-key-0', paid.PW_Provider_Ref__c, 'With the reference');
        Assert.areEqual(Date.today(), paid.PW_Paid_On__c, 'Paid today');
        Assert.areEqual(
            'Completed',
            [SELECT PW_Status__c FROM PW_Payout_Batch__c WITH SYSTEM_MODE].PW_Status__c,
            'Every payout paid'
        );
        Assert.areEqual(2, MAIL.size(), 'Each person told');
        Assert.areEqual('30.00', MAIL[0].mergeValues.get('amount'), 'With the amount');
    }

    @IsTest
    static void unknownRepeatedAndBadPayoutResultsAreRefused() {
        stubOut(true, null);
        List<PW_Payout__c> payouts = sentPayouts(PW_TestDataFactory.createContacts(3), 30);
        PW_PayoutResultDto wrongPayout = payoutResult('key-1', 'Paid');
        wrongPayout.payoutId = payouts[0].Id;
        List<PW_RecordResultDto> outcomes;
        System.runAs(staff('PW_Admin')) {
            outcomes = SERVICE
                .recordPayoutResults(
                    new List<PW_PayoutResultDto>{
                        payoutResult('not-a-real-request', 'Paid'),
                        payoutResult('key-0', 'Failed'),
                        payoutResult('key-0', 'Paid'),
                        wrongPayout,
                        payoutResult('key-1', 'Lost'),
                        payoutResult('key-2', 'Sent'),
                        null,
                        payoutResult('key-1', 'Pending')
                    }
                );
        }
        String refused;
        System.runAs(staff('PW_Coordinator')) {
            try {
                SERVICE.recordPayoutResults(new List<PW_PayoutResultDto>{ payoutResult('key-2', 'Paid') });
            } catch (PW_Exception error) {
                refused = error.getLabelKey();
            }
        }
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, refused, 'No intake permission');
        Assert.areEqual('PW_Error_Prv_Unknown_Request', outcomes[0].errorKey, 'Unknown key');
        Assert.isTrue(outcomes[1].success, 'A failure is stored');
        Assert.areEqual('PW_Error_Prv_Replayed_Result', outcomes[2].errorKey, 'Same key twice');
        Assert.areEqual('PW_Error_Prv_Unknown_Request', outcomes[3].errorKey, 'Wrong payout');
        Assert.areEqual('PW_Error_Prv_Bad_Status_Change', outcomes[4].errorKey, 'Not a status');
        Assert.areEqual('PW_Error_Prv_Replayed_Result', outcomes[5].errorKey, 'Sent again is a replay');
        Assert.areEqual('PW_Error_Prv_Unknown_Request', outcomes[6].errorKey, 'No result');
        Assert.areEqual('PW_Error_Prv_Bad_Status_Change', outcomes[7].errorKey, 'Back to Pending is not a next step');
        Assert.areEqual(
            'Sent',
            [SELECT PW_Status__c FROM PW_Payout_Batch__c WITH SYSTEM_MODE].PW_Status__c,
            'Still open'
        );
        Assert.areEqual(0, MAIL.size(), 'Nobody was paid');
    }

    @IsTest
    static void twoHundredPayoutResultsStayWithinBudget() {
        stubOut(true, null);
        sentPayouts(PW_TestDataFactory.createContacts(200), 10);
        List<PW_PayoutResultDto> results = new List<PW_PayoutResultDto>();
        for (Integer i = 0; i < 200; i++) {
            results.add(payoutResult('key-' + i, 'Failed'));
        }
        List<PW_PayoutResultDto> tooMany = new List<PW_PayoutResultDto>(results);
        tooMany.add(payoutResult('key-0', 'Paid'));
        String refused;
        System.runAs(staff('PW_Admin')) {
            Test.startTest();
            List<PW_RecordResultDto> outcomes = SERVICE.recordPayoutResults(results);
            Assert.isTrue(Limits.getQueries() <= 2, 'At most 2 queries');
            Assert.isTrue(Limits.getDmlStatements() <= 3, 'At most 3 DML statements');
            Test.stopTest();
            Assert.isTrue(outcomes[199].success, 'All stored');
            try {
                SERVICE.recordPayoutResults(tooMany);
            } catch (PW_Exception error) {
                refused = error.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Too_Many', refused, 'More than 200');
        Assert.areEqual(
            'Failed',
            [SELECT PW_Status__c FROM PW_Payout_Batch__c WITH SYSTEM_MODE].PW_Status__c,
            'All failed'
        );
    }

    /** Messaging, faked: collects the emails. */
    private class Mailbox implements PW_IMessagingSendsService {
        /**
         * Collects the emails.
         * @param sends the emails
         * @return an empty list
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            MAIL.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used by stipends.
         * @param asOf the time
         * @return nothing
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return null;
        }
    }

    /** The Slots part, faked: only the Stipend slot, with a Demo adapter, on unless a test turns it off. */
    private class StipendSlot implements PW_IProviderSlotsSlotsService {
        /**
         * The Stipend slot.
         * @return one status
         */
        public List<PW_SlotStatusDto> getSlotStatuses() {
            PW_SlotStatusDto stipend = new PW_SlotStatusDto();
            stipend.ready = stipendSlotOn;
            stipend.adapterName = 'Demo';
            stipend.slot = 'Stipend';
            return new List<PW_SlotStatusDto>{ stipend };
        }

        /**
         * Not used by stipends.
         * @param slot the slot
         * @return nothing
         */
        public PW_SlotStatusDto sendTestRequest(String slot) {
            return new PW_SlotStatusDto();
        }

        /**
         * Not used by stipends.
         * @return nothing
         */
        public String getGiveLink() {
            return '';
        }

        /**
         * Not used by stipends.
         * @param input the answers
         * @return nothing
         */
        public PW_SlotStatusDto configureSlot(PW_SlotConfigInputDto input) {
            return new PW_SlotStatusDto();
        }

        /**
         * Not used by stipends.
         * @param gifts the gifts
         * @return nothing
         */
        public List<PW_RecordResultDto> recordGifts(List<PW_GiftInputDto> gifts) {
            return new List<PW_RecordResultDto>();
        }
    }
}
