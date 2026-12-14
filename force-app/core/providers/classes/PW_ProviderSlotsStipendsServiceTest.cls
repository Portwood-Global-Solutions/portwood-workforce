/**
 * Tests for PW_ProviderSlotsStipendsService: a volunteer's own claims, on their own assignments
 * only, priced by Portwood, with receipts checked by their bytes and claims rate limited, the staff
 * review with the Yearly Stipend Limit, payout batches built once per period by a payout manager,
 * sending nothing, and their CSV without Request IDs,
 * and payout results stored only against the Correlation ID of an open Payout, as an allowed next
 * step, by a holder of the PW_Provider_Intake custom permission. The Slots part and Messaging are
 * test doubles.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsStipendsService')
private class PW_ProviderSlotsStipendsServiceTest {
    private static final List<PW_TemplatedSendDto> MAIL = new List<PW_TemplatedSendDto>();
    private static final PW_IProviderSlotsStipendsService SERVICE = new PW_ProviderSlotsStipendsService();
    private static Boolean stipendSlotOn = true;
    /** The amount the claims helper gives each claim. */
    private static Decimal claimAmount = 20;
    /** The first bytes of a JPEG, a PDF, and plain text. */
    private static final String JPEG = EncodingUtil.base64Encode(EncodingUtil.convertFromHex('ffd8ffe000104a46494600'));
    private static final String PDF = EncodingUtil.base64Encode(Blob.valueOf('%PDF-1.4 a scanned receipt'));
    private static final String TEXT = EncodingUtil.base64Encode(Blob.valueOf('just some words'));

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
        claim.receipt.fileBase64 = JPEG;
        return claim;
    }

    private static List<PW_Expense_Claim__c> claims(List<Contact> people, String status, Date spentOn) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Expense_Claim__c.PW_Contact__c => person.Id,
                    PW_Expense_Claim__c.PW_Category__c => 'Supplies',
                    PW_Expense_Claim__c.PW_Amount__c => claimAmount,
                    PW_Expense_Claim__c.PW_Spent_On__c => spentOn,
                    PW_Expense_Claim__c.PW_Status__c => status
                }
            );
        }
        // Claims in a later status are saved as Portwood code saves them: with the guard on.
        PW_ProviderSlotsGuard.turnOn();
        try {
            return PW_TestDataFactoryProviderSlots.expenseClaim().insertRows(rows);
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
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
        Assert.isTrue(queries <= 4, 'At most 4 queries with an assignment and a receipt: ' + queries);
        Assert.isTrue(statements <= 4, 'At most 4 DML statements: ' + statements);
        Assert.areEqual('Mileage', view.kind, 'Mileage');
        Assert.areEqual('Submitted', view.status, 'Waiting for approval');
        PW_Expense_Claim__c saved = [
            SELECT
                Name,
                PW_Contact__c,
                PW_Miles__c,
                PW_Amount__c,
                PW_Description__c,
                PW_Receipt_File_Id__c,
                PW_Booking__c
            FROM PW_Expense_Claim__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(ava.Id, saved.PW_Contact__c, 'For the signed-in volunteer');
        Assert.areEqual(claim.assignmentId, saved.PW_Booking__c, 'On the volunteer\'s own assignment');
        Assert.areEqual(24, saved.PW_Miles__c, 'The miles');
        Assert.areEqual(12.00, saved.PW_Amount__c, 'Miles times the rate');
        Assert.areEqual(
            'Receipt ' + saved.Name,
            [SELECT Title FROM ContentDocument WHERE Id = :saved.PW_Receipt_File_Id__c WITH SYSTEM_MODE].Title,
            'The receipt photo, titled Receipt and the claim number, never the uploaded name'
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
        bad[8].receipt.fileBase64 = TEXT;
        // Out of range: miles, a date before January 1 of last year, and amounts.
        bad.addAll(
            new List<PW_ExpenseClaimInputDto>{
                mileage(PW_ProviderSlotsStipendsService.MAX_MILES + 1),
                mileage(0.05),
                mileage(10),
                mileage(null),
                mileage(null)
            }
        );
        bad[11].claimDate = Date.newInstance(Date.today().year() - 1, 1, 1).addDays(-1);
        bad[12].kind = 'Meals';
        bad[12].amount = PW_ProviderSlotsStipendsService.MAX_AMOUNT + 0.01;
        bad[13].kind = 'Other';
        bad[13].amount = 0;
        PW_ExpenseClaimInputDto notMine = mileage(null);
        notMine.kind = 'Supplies';
        notMine.amount = 30;
        notMine.assignmentId = PW_TestDataFactoryScheduling.assignment().insertOne().Id;
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            for (Integer i = 0; i < bad.size(); i++) {
                Assert.areEqual('PW_Error_Validation', submitRefusal(ava, bad[i]), 'Case ' + i);
            }
            Assert.areEqual('PW_Error_Prv_No_Mileage_Rule', submitRefusal(ava, mileage(10)), 'No mileage rule');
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
    static void aReceiptMustReallyBeAnImageOrAPdfAndIsCheckedBeforeAnythingIsSaved() {
        stubOut(true, null);
        PW_Identity ava = new PW_Identity(
            PW_TestDataFactory.createContacts(1)[0].Id,
            PW_Identity.MODE_MAGIC_LINK,
            null
        );
        PW_ExpenseClaimInputDto textAsJpeg = mileage(null);
        textAsJpeg.kind = 'Supplies';
        textAsJpeg.amount = 20;
        textAsJpeg.receipt.fileName = 'receipt.jpg';
        textAsJpeg.receipt.fileBase64 = TEXT;
        PW_ExpenseClaimInputDto png = mileage(null);
        png.kind = 'Supplies';
        png.amount = 20;
        png.receipt.fileBase64 = EncodingUtil.base64Encode(EncodingUtil.convertFromHex('89504e470d0a1a0a0000000d'));
        PW_ExpenseClaimInputDto heic = mileage(null);
        heic.kind = 'Meals';
        heic.amount = 12;
        heic.receipt.fileBase64 = EncodingUtil.base64Encode(EncodingUtil.convertFromHex('000000186674797068656963'));
        PW_ExpenseClaimInputDto supplies = mileage(null);
        supplies.kind = 'Supplies';
        supplies.amount = 30;
        supplies.receipt.fileName = 'scan.exe';
        supplies.receipt.fileBase64 = PDF;
        PW_ExpenseClaimViewDto suppliesView;
        String refusal;
        Set<Id> claimIds = new Set<Id>();
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            refusal = submitRefusal(ava, textAsJpeg);
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE], 'Not even counted');
            claimIds.add(SERVICE.submitMyExpenseClaim(ava, png).claimId);
            claimIds.add(SERVICE.submitMyExpenseClaim(ava, heic).claimId);
            suppliesView = SERVICE.submitMyExpenseClaim(ava, supplies);
            claimIds.add(suppliesView.claimId);
        }
        Assert.areEqual(30, suppliesView.amount, 'A supplies claim keeps the amount given');
        Assert.areEqual('PW_Error_Validation', refusal, 'Text named .jpg is not a receipt');
        List<ContentDocumentLink> files = [
            SELECT ContentDocument.FileExtension
            FROM ContentDocumentLink
            WHERE LinkedEntityId IN :claimIds
            WITH SYSTEM_MODE
            ORDER BY ContentDocument.FileExtension
        ];
        Assert.areEqual(3, files.size(), 'One file each');
        Assert.areEqual('heic', files[0].ContentDocument.FileExtension, 'A HEIC photo by its bytes');
        Assert.areEqual('pdf', files[1].ContentDocument.FileExtension, 'A PDF by its bytes, whatever its name');
        Assert.areEqual('png', files[2].ContentDocument.FileExtension, 'A PNG by its bytes');
        Assert.areEqual(3, [SELECT COUNT() FROM PW_Expense_Claim__c WITH SYSTEM_MODE], 'Only the real receipts');
    }

    @IsTest
    static void claimsAreRateLimitedPerPersonAndPerNetwork() {
        stubOut(true, null);
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        String network = PW_ProviderSlotsStipendsService.NETWORK_KEY + PW_SourceNetwork.subject(null);
        // Ten claims today already from the first person.
        PW_RateLimiter.tryAcquire(
            new List<PW_RateLimiter.Rule>{
                new PW_RateLimiter.Rule(
                        PW_ProviderSlotsStipendsService.PERSON_KEY + people[0].Id,
                        PW_ProviderSlotsStipendsService.CLAIMS_PER_PERSON_A_DAY,
                        86400
                    )
                    .withCost(PW_ProviderSlotsStipendsService.CLAIMS_PER_PERSON_A_DAY)
            }
        );
        PW_ExpenseClaimInputDto supplies = mileage(null);
        supplies.kind = 'Supplies';
        supplies.amount = 20;
        String eleventh;
        String thirtyFirst;
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            Test.startTest();
            eleventh = submitRefusal(new PW_Identity(people[0].Id, PW_Identity.MODE_MAGIC_LINK, null), supplies);
            // Thirty claims this hour already from the network address.
            PW_RateLimiter.tryAcquire(
                new List<PW_RateLimiter.Rule>{
                    new PW_RateLimiter.Rule(network, PW_ProviderSlotsStipendsService.CLAIMS_PER_NETWORK_AN_HOUR, 3600)
                        .withCost(PW_ProviderSlotsStipendsService.CLAIMS_PER_NETWORK_AN_HOUR)
                }
            );
            thirtyFirst = submitRefusal(new PW_Identity(people[1].Id, PW_Identity.MODE_MAGIC_LINK, null), supplies);
            Test.stopTest();
        }
        Assert.areEqual('PW_Error_Rate_Limited', eleventh, 'The 11th claim in a day from one person');
        Assert.areEqual('PW_Error_Rate_Limited', thirtyFirst, 'The 31st in an hour from one network address');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Expense_Claim__c WITH SYSTEM_MODE], 'Nothing saved');
        Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion WITH SYSTEM_MODE], 'No file saved');
    }

    @IsTest
    static void staffListClaimsByStatus() {
        stubOut(true, null);
        User casey = staff('PW_Coordinator');
        // Casey can read these people, as chapter sharing lets staff read theirs: a name shows only
        // for people the caller can read (RT-45).
        List<Contact> people = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{ Contact.OwnerId => casey.Id },
                new Map<SObjectField, Object>{ Contact.OwnerId => casey.Id },
                new Map<SObjectField, Object>{ Contact.OwnerId => casey.Id }
            }
        );
        claims(new List<Contact>{ people[0], people[1] }, 'Submitted', Date.today());
        claims(new List<Contact>{ people[2] }, 'Approved', Date.today());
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
            List<Contact> people = PW_TestDataFactory.createContacts(200);
            claimIds.addAll(new Map<Id, PW_Expense_Claim__c>(claims(people, 'Submitted', Date.today())).keySet());
            claims(people, 'Submitted', Date.today().addYears(-1));
            Test.startTest();
            Assert.areEqual(400, SERVICE.listExpenseClaims(new List<String>{ 'Submitted' }).size(), 'All listed');
            Assert.areEqual(
                2,
                Limits.getQueries(),
                'Two queries to list: the claims, then which people the caller may open'
            );
            Integer beforeDeciding = Limits.getQueries();
            List<PW_RecordResultDto> outcomes = SERVICE.decideExpenseClaims(claimIds, 'Approved', null);
            Assert.isTrue(
                Limits.getQueries() - beforeDeciding <= 3,
                'At most 3 queries to decide, across two calendar years'
            );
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
        Assert.areEqual(
            casey.Id,
            [SELECT PW_Approved_By__c FROM PW_Expense_Claim__c WHERE PW_Status__c = 'Approved' WITH SYSTEM_MODE]
            .PW_Approved_By__c,
            'Approved by the coordinator'
        );
        Assert.areEqual(
            'No receipt',
            [SELECT PW_Decision_Note__c FROM PW_Expense_Claim__c WHERE PW_Status__c = 'Rejected' WITH SYSTEM_MODE]
            .PW_Decision_Note__c,
            'With the reason'
        );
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
    static void theYearlyLimitCountsApprovedClaimsNotYetPaidAndARejectionNeverNeedsANote() {
        stubOut(true, 500);
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        claimAmount = 400;
        List<String> results = new List<String>();
        List<PW_Expense_Claim__c> given;
        System.runAs(staff('PW_Coordinator')) {
            given = claims(new List<Contact>{ ava, ava }, 'Submitted', Date.today());
            claims(new List<Contact>{ ava }, 'Approved', Date.today().addYears(-1));
            results.add(SERVICE.decideExpenseClaims(new List<Id>{ given[0].Id }, 'Approved', null)[0].errorKey);
            results.add(SERVICE.decideExpenseClaims(new List<Id>{ given[1].Id }, 'Approved', null)[0].errorKey);
            results.add(SERVICE.decideExpenseClaims(new List<Id>{ given[1].Id }, 'Declined', null)[0].errorKey);
        }
        Assert.isNull(results[0], 'Last year\'s approved claim does not count toward this year');
        Assert.areEqual('PW_Error_Prv_Needs_Note', results[1], 'The first approval, not yet paid, counts');
        Assert.isNull(results[2], 'A rejection needs no note, even past the limit');
        Assert.areEqual(
            'Rejected',
            [SELECT PW_Status__c FROM PW_Expense_Claim__c WHERE Id = :given[1].Id WITH SYSTEM_MODE].PW_Status__c,
            'Rejected'
        );
    }

    @IsTest
    static void aBatchGathersLastMonthsApprovedClaims() {
        stubOut(true, null);
        List<Contact> people = PW_TestDataFactory.createContacts(3);
        Date lastMonth = Date.today().toStartOfMonth().addMonths(-1);
        claims(new List<Contact>{ people[0], people[0], people[1] }, 'Approved', lastMonth.addDays(3));
        PW_Expense_Claim__c thisMonth = claims(new List<Contact>{ people[2] }, 'Approved', Date.today())[0];
        // Repaid by a payout whose batch later failed: a claim with a Payout is never gathered again (A32).
        Id failedBatch = PW_TestDataFactoryProviderSlots.payoutBatch()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{ PW_Payout_Batch__c.PW_Status__c => 'Failed' }
                    }
                )[0]
            .Id;
        PW_TestDataFactoryProviderSlots.expenseClaim()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Expense_Claim__c.PW_Contact__c => people[2].Id,
                        PW_Expense_Claim__c.PW_Category__c => 'Supplies',
                        PW_Expense_Claim__c.PW_Amount__c => claimAmount,
                        PW_Expense_Claim__c.PW_Spent_On__c => lastMonth.addDays(3),
                        PW_Expense_Claim__c.PW_Status__c => 'Approved',
                        PW_Expense_Claim__c.PW_Payout__c => PW_TestDataFactoryProviderSlots.payout()
                            .withPayoutBatch(failedBatch)
                            .withContact(people[2].Id)
                            .insertOne()
                            .Id
                    }
                }
            );
        PW_PayoutBatchViewDto view;
        Integer queries;
        Integer statements;
        String taken;
        System.runAs(staff('PW_Admin')) {
            Test.startTest();
            view = SERVICE.buildPayoutBatch(lastMonth());
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            Test.stopTest();
            taken = batchRefusal(lastMonth());
        }
        Assert.isTrue(queries <= 6, 'At most 6 SOQL queries: ' + queries);
        Assert.isTrue(statements <= 4, 'Batch, payouts, links: ' + statements);
        Assert.areEqual('PW_Error_Prv_Period_Taken', taken, 'A period is built once');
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
        Assert.isNull(payouts[0].PW_Request_Id__c, 'Nothing is sent until the batch is approved (A32)');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Provider_Outbox__c WITH SYSTEM_MODE], 'No provider request saved');
        Assert.areEqual(
            String.valueOf(lastMonth().startDate) + '/' + String.valueOf(lastMonth().endDate),
            [SELECT PW_Covered_Period__c FROM PW_Payout_Batch__c WHERE Id = :view.batchId WITH SYSTEM_MODE]
            .PW_Covered_Period__c,
            'Covered Period is the first and last day'
        );
        Assert.areEqual(
            3,
            [
                SELECT COUNT()
                FROM PW_Expense_Claim__c
                WHERE PW_Payout__r.PW_Payout_Batch__c = :view.batchId
                WITH SYSTEM_MODE
            ],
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
        System.runAs(staff('PW_Event_Staff')) {
            refusals.add(batchRefusal(lastMonth()));
        }
        Assert.areEqual(
            new List<String>{
                'PW_Error_Validation',
                'PW_Error_Validation',
                'PW_Error_Validation',
                'PW_Error_Prv_Slot_Not_Ready',
                'PW_Error_Not_Authorized'
            },
            refusals,
            'Each refused'
        );
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Payout_Batch__c WITH SYSTEM_MODE], 'No batch saved');
    }

    @IsTest
    static void aBatchExportsAsCsv() {
        stubOut(true, null);
        User adrian = staff('PW_Admin');
        // Adrian can read these people, so their names are in the file (RT-45).
        List<Contact> people = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{ Contact.LastName => 'Reed', Contact.OwnerId => adrian.Id },
                new Map<SObjectField, Object>{
                    Contact.FirstName => null,
                    Contact.LastName => '=SUM(A1)',
                    Contact.OwnerId => adrian.Id
                }
            }
        );
        Id batchId = sentPayouts(people, 30)[0].PW_Payout_Batch__c;
        PW_FileLinkDto link;
        String refused;
        System.runAs(adrian) {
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
        Assert.isTrue(lines[0].contains(PW_Payout__c.PW_Hours__c.getDescribe().getLabel()), 'With the hours');
        Assert.isTrue(csv.contains('\'=SUM(A1)'), 'A formula is kept as text');
        Assert.isFalse(csv.contains('key-'), 'No Request ID anywhere (A32, RT-29)');
        Assert.isFalse(csv.contains(PW_Payout__c.PW_Request_Id__c.getDescribe().getLabel()), 'No Request ID column');
        Assert.areEqual('PW_Error_Not_Found', refused, 'Not a batch');
    }

    private static String resultsRefusal(List<PW_PayoutResultDto> results) {
        try {
            SERVICE.recordPayoutResults(results);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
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
            refused = resultsRefusal(new List<PW_PayoutResultDto>{ payoutResult('key-2', 'Paid') });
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
            refused = resultsRefusal(tooMany);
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
