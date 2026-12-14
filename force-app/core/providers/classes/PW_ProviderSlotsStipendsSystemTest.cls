/**
 * Tests for PW_ProviderSlotsStipendsSystem: claims priced and saved for a person with no object
 * access, mileage priced by the claimant's own assignment and refused with no rule in effect, and a
 * batch, its Payouts, and their links saved for a person with no payout access, once per period. Payout results are covered through the service tests.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsStipendsSystem, ApexClass:PW_ProviderSlotsStipendsService')
private class PW_ProviderSlotsStipendsSystemTest {
    private static final PW_IProviderSlotsStipendsService SERVICE = new PW_ProviderSlotsStipendsService();
    private static Decimal yearlyLimit;
    private static Boolean slotReady = true;

    private static User nobody() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_ExpenseClaimInputDto claim(String kind, Decimal amount, Decimal miles) {
        PW_ExpenseClaimInputDto input = new PW_ExpenseClaimInputDto();
        input.kind = kind;
        input.amount = amount;
        input.miles = miles;
        input.claimDate = Date.today();
        return input;
    }

    @IsTest
    static void mileageUsesTheNewestRuleInEffect() {
        PW_TestDataFactoryProviderSlots.stipendRule()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Mile',
                        PW_Stipend_Rule__c.PW_Rate__c => 0.40,
                        PW_Stipend_Rule__c.PW_Effective_From__c => Date.today().addYears(-1)
                    },
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Mile',
                        PW_Stipend_Rule__c.PW_Rate__c => 0.55,
                        PW_Stipend_Rule__c.PW_Effective_From__c => Date.today().addDays(-10)
                    },
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Mile',
                        PW_Stipend_Rule__c.PW_Rate__c => 9,
                        PW_Stipend_Rule__c.PW_Active__c => false
                    }
                }
            );
        System.runAs(nobody()) {
            Assert.areEqual(
                5.50,
                PW_ProviderSlotsStipendsSystem.claimAmount(claim('Mileage', null, 10), null),
                'Newest rate'
            );
            Assert.areEqual(
                7,
                PW_ProviderSlotsStipendsSystem.claimAmount(claim('Meals', 7, null), null),
                'Amount as given'
            );
        }
    }

    private static PW_Stipend_Rule__c mileRule(Decimal rate, Id programId, Id roleId) {
        return PW_TestDataFactoryProviderSlots.stipendRule()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Mile',
                        PW_Stipend_Rule__c.PW_Rate__c => rate,
                        PW_Stipend_Rule__c.PW_Program__c => programId,
                        PW_Stipend_Rule__c.PW_Role__c => roleId
                    }
                }
            )[0];
    }

    @IsTest
    static void mileageForAnAssignmentUsesItsProgramsRule() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        PW_Assignment__c own = PW_TestDataFactoryScheduling.assignment().withContact(ava.Id).insertOne();
        PW_Assignment__c shift = [
            SELECT PW_Shift__r.PW_Role__c, PW_Shift__r.PW_Role__r.PW_Program__c
            FROM PW_Assignment__c
            WHERE Id = :own.Id
            WITH SYSTEM_MODE
        ];
        mileRule(0.40, null, null);
        mileRule(0.70, shift.PW_Shift__r.PW_Role__r.PW_Program__c, null);
        mileRule(5, PW_TestDataFactoryPrograms.program().insertOne().Id, null);
        PW_ExpenseClaimInputDto input = claim('Mileage', null, 10);
        input.assignmentId = own.Id;
        Decimal byProgram;
        Decimal byRole;
        System.runAs(nobody()) {
            byProgram = PW_ProviderSlotsStipendsSystem.claimAmount(input, ava.Id);
        }
        mileRule(0.90, shift.PW_Shift__r.PW_Role__r.PW_Program__c, shift.PW_Shift__r.PW_Role__c);
        System.runAs(nobody()) {
            byRole = PW_ProviderSlotsStipendsSystem.claimAmount(input, ava.Id);
        }
        Assert.areEqual(7.00, byProgram, 'The program rule beats the org rule; another program is ignored');
        Assert.areEqual(9.00, byRole, 'A rule for the role beats the program rule');
    }

    @IsTest
    static void anAssignmentThatIsNotTheClaimantsOwnIsRefused() {
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        PW_Assignment__c bens = PW_TestDataFactoryScheduling.assignment().withContact(people[1].Id).insertOne();
        List<Id> tries = new List<Id>{ bens.Id, people[0].Id };
        List<String> refusals = new List<String>();
        System.runAs(nobody()) {
            for (Id tried : tries) {
                PW_ExpenseClaimInputDto input = claim('Meals', 7, null);
                input.assignmentId = tried;
                try {
                    PW_ProviderSlotsStipendsSystem.claimAmount(input, people[0].Id);
                } catch (PW_Exception error) {
                    refusals.add(error.getLabelKey());
                }
            }
        }
        Assert.areEqual(
            new List<String>{ 'PW_Error_Not_Found', 'PW_Error_Not_Found' },
            refusals,
            'Someone else\'s assignment, and an Id that is not an assignment'
        );
    }

    @IsTest
    static void mileageIsAlwaysPricedByPortwoodByTheRuleInEffectOnItsDate() {
        PW_TestDataFactoryProviderSlots.stipendRule()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Mile',
                        PW_Stipend_Rule__c.PW_Rate__c => 0.50,
                        PW_Stipend_Rule__c.PW_Effective_From__c => Date.today().addDays(-10)
                    }
                }
            );
        PW_ExpenseClaimInputDto tooEarly = claim('Mileage', 25, 10);
        tooEarly.claimDate = Date.today().addDays(-20);
        Decimal priced;
        String refusal;
        System.runAs(nobody()) {
            priced = PW_ProviderSlotsStipendsSystem.claimAmount(claim('Mileage', 5000, 1), null);
            try {
                PW_ProviderSlotsStipendsSystem.claimAmount(tooEarly, null);
            } catch (PW_Exception error) {
                refusal = error.getLabelKey();
            }
        }
        Assert.areEqual(0.50, priced, 'Miles times the rule; the amount sent is ignored');
        Assert.areEqual('PW_Error_Prv_No_Mileage_Rule', refusal, 'No rule was in effect on the claim date');
    }

    @IsTest
    static void mileageWithNoRuleInEffectIsRefused() {
        String refusal;
        System.runAs(nobody()) {
            try {
                PW_ProviderSlotsStipendsSystem.claimAmount(claim('Mileage', 25, 10), null);
            } catch (PW_Exception error) {
                refusal = error.getLabelKey();
            }
        }
        Assert.areEqual(
            'PW_Error_Prv_No_Mileage_Rule',
            refusal,
            'No rule in effect: refused, the amount sent is not kept'
        );
    }

    @IsTest
    static void savesAClaimWithoutAReceipt() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        PW_Expense_Claim__c saved;
        System.runAs(nobody()) {
            saved = PW_ProviderSlotsStipendsSystem.saveClaim(
                new PW_Expense_Claim__c(
                    PW_Contact__c = ava.Id,
                    PW_Category__c = 'Meals',
                    PW_Spent_On__c = Date.today(),
                    PW_Amount__c = 9
                ),
                null,
                null
            );
        }
        Assert.isNotNull(saved.Id, 'Saved');
        Assert.isNull(saved.PW_Receipt_File_Id__c, 'No receipt');
    }

    @IsTest
    static void savesABatchItsPayoutsAndTheirLinksForAPersonWithNoPayoutAccess() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        PW_Assignment__c shift = PW_TestDataFactoryScheduling.assignment().withContact(ava.Id).insertOne();
        PW_Payout_Batch__c batch = new PW_Payout_Batch__c(
            Name = 'May',
            PW_Period_Start__c = Date.newInstance(2026, 5, 1),
            PW_Period_End__c = Date.newInstance(2026, 5, 31),
            PW_Covered_Period__c = '2026-05-01/2026-05-31',
            PW_Status__c = 'Draft'
        );
        PW_Payout__c payout = new PW_Payout__c(PW_Contact__c = ava.Id, PW_Amount__c = 10, PW_Status__c = 'Pending');
        String refusal;
        System.runAs(nobody()) {
            PW_ProviderSlotsStipendsSystem.saveBatch(batch);
            payout.PW_Payout_Batch__c = batch.Id;
            PW_ProviderSlotsStipendsSystem.savePayouts(new List<PW_Payout__c>());
            PW_ProviderSlotsStipendsSystem.savePayouts(new List<PW_Payout__c>{ payout });
            PW_ProviderSlotsStipendsSystem.link(new List<SObject>());
            PW_ProviderSlotsStipendsSystem.link(
                new List<SObject>{ new PW_Assignment__c(Id = shift.Id, PW_Payout__c = payout.Id) }
            );
            try {
                PW_ProviderSlotsStipendsSystem.saveBatch(batch.clone(false));
            } catch (PW_Exception error) {
                refusal = error.getLabelKey();
            }
        }
        Assert.isNotNull(payout.Id, 'Payout saved');
        Assert.areEqual(
            payout.Id,
            [SELECT PW_Payout__c FROM PW_Assignment__c WHERE Id = :shift.Id WITH SYSTEM_MODE].PW_Payout__c,
            'The shift points at its payout'
        );
        Assert.areEqual('PW_Error_Prv_Period_Taken', refusal, 'A period is built once');
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Payout_Batch__c WITH SYSTEM_MODE], 'One batch');
    }

    // Stipends on, the Stipend slot ready, and no email sent.
    private static void stubOut() {
        PW_ProviderSlotsStipendsService.settingsOverride = (PW_Settings__mdt) JSON.deserialize(
            JSON.serialize(
                new Map<String, Object>{ 'PW_Stipends_Enabled__c' => true, 'PW_Stipend_Year_Limit__c' => yearlyLimit }
            ),
            PW_Settings__mdt.class
        );
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsSlotsService', new StipendSlot());
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', new Mailbox());
        PW_TriggerHandler.bypass('PW_Provider_Outbox__ChangeEvent');
    }

    // An admin holds PW_Manage_Payouts and PW_Provider_Intake.
    private static User payoutManager() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static PW_DateRangeDto monthsAgo(Integer count) {
        PW_DateRangeDto range = new PW_DateRangeDto();
        range.startDate = Date.today().toStartOfMonth().addMonths(-count);
        range.endDate = range.startDate.addMonths(1).addDays(-1);
        return range;
    }

    // Approved claims of 20 each, saved with the guard on by the factory.
    private static void approvedClaims(List<Contact> people, Date spentOn) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Expense_Claim__c.PW_Contact__c => person.Id,
                    PW_Expense_Claim__c.PW_Category__c => 'Supplies',
                    PW_Expense_Claim__c.PW_Amount__c => 20,
                    PW_Expense_Claim__c.PW_Spent_On__c => spentOn,
                    PW_Expense_Claim__c.PW_Status__c => 'Approved'
                }
            );
        }
        PW_TestDataFactoryProviderSlots.expenseClaim().insertRows(rows);
    }

    // One attended shift on a day for each person, paid 50 a shift by its role's rule.
    private static void shiftsWorked(List<Contact> people, Date day) {
        Id role = PW_TestDataFactoryPrograms.role().insertOne().Id;
        PW_TestDataFactoryProviderSlots.stipendRule()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Stipend_Rule__c.PW_Rate_Type__c => 'Per Shift',
                        PW_Stipend_Rule__c.PW_Rate__c => 50,
                        PW_Stipend_Rule__c.PW_Role__c => role,
                        PW_Stipend_Rule__c.PW_Effective_From__c => day.addYears(-1)
                    }
                }
            );
        Datetime start = Datetime.newInstance(day, Time.newInstance(10, 0, 0, 0));
        Id shift = PW_TestDataFactoryScheduling.shift()
            .withRole(role)
            .withStart(start)
            .withEnd(start.addHours(3))
            .withCapacity(500)
            .insertOne()
            .Id;
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Contact__c => person.Id,
                    PW_Assignment__c.PW_Shift__c => shift,
                    PW_Assignment__c.PW_Status__c => 'Completed',
                    PW_Assignment__c.PW_Hours_Status__c => 'Approved',
                    PW_Assignment__c.PW_Hours__c => 3
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    private static String approvalRefusal(Id batchId, String overLimit, String note) {
        try {
            SERVICE.approvePayoutBatch(batchId, overLimit, note);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_PayoutResultDto result(String key, String status) {
        PW_PayoutResultDto result = new PW_PayoutResultDto();
        result.requestKey = key;
        result.status = status;
        result.providerReference = 'REF-' + key;
        return result;
    }

    private static PW_Payout__c payoutOf(Id contactId) {
        return [
            SELECT Id, PW_Status__c, PW_Request_Id__c
            FROM PW_Payout__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT 1
        ];
    }

    @IsTest
    static void approvingABatchSendsItsPayoutsAndHoldsThoseOverTheLimit() {
        yearlyLimit = 30;
        stubOut();
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        approvedClaims(new List<Contact>{ people[0], people[0], people[1] }, monthsAgo(1).startDate);
        User manager = payoutManager();
        Id batchId;
        PW_PayoutBatchViewDto view;
        String again;
        System.runAs(manager) {
            batchId = SERVICE.buildPayoutBatch(monthsAgo(1)).batchId;
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Provider_Outbox__c WITH SYSTEM_MODE], 'Nothing sent when built');
            view = SERVICE.approvePayoutBatch(batchId, 'Hold', null);
            again = approvalRefusal(batchId, 'Hold', null);
        }
        Assert.areEqual('Approved', view.status, 'Approved');
        Assert.areEqual(2, view.payouts, 'Both payouts');
        Assert.areEqual(1, view.overYearLimit, 'One over the limit');
        PW_Payout_Batch__c batch = [
            SELECT PW_Status__c, PW_Approved_By__c, PW_Approved_On__c
            FROM PW_Payout_Batch__c
            WHERE Id = :batchId
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Approved', batch.PW_Status__c, 'Saved Approved');
        Assert.areEqual(manager.Id, batch.PW_Approved_By__c, 'Approved By');
        Assert.isNotNull(batch.PW_Approved_On__c, 'Approved On');
        PW_Payout__c held = payoutOf(people[0].Id);
        PW_Payout__c sent = payoutOf(people[1].Id);
        Assert.isNull(held.PW_Request_Id__c, 'Over the limit: held, not sent');
        Assert.areEqual('Pending', held.PW_Status__c, 'Held payouts stay Pending');
        PW_Provider_Outbox__c request = [
            SELECT PW_Slot__c, PW_Action__c, PW_Record_Id__c, PW_Correlation_Id__c
            FROM PW_Provider_Outbox__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Stipend', request.PW_Slot__c, 'For the Stipend slot');
        Assert.areEqual('Send', request.PW_Action__c, 'A Send request');
        Assert.areEqual(sent.Id, (Id) request.PW_Record_Id__c, 'About the payout sent');
        Assert.areEqual(sent.PW_Request_Id__c, request.PW_Correlation_Id__c, 'Request ID is the Correlation ID');
        Assert.areEqual('PW_Error_Prv_Bad_Status_Change', again, 'Only a Draft batch is approved');
    }

    @IsTest
    static void sendingPayoutsOverTheLimitNeedsANoteAndBadApprovalsAreRefused() {
        yearlyLimit = 30;
        stubOut();
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        approvedClaims(new List<Contact>{ ava, ava }, monthsAgo(1).startDate);
        Id batchId;
        PW_PayoutBatchViewDto view;
        List<String> refusals = new List<String>();
        System.runAs(payoutManager()) {
            batchId = SERVICE.buildPayoutBatch(monthsAgo(1)).batchId;
            refusals.add(approvalRefusal(batchId, 'Send', ' '));
            refusals.add(approvalRefusal(batchId, 'Maybe', 'why'));
            refusals.add(approvalRefusal(batchId, 'Send', 'x'.repeat(256)));
            refusals.add(approvalRefusal(null, 'Hold', null));
            refusals.add(approvalRefusal(ava.Id, 'Hold', null));
            slotReady = false;
            refusals.add(approvalRefusal(batchId, 'Hold', null));
            slotReady = true;
            view = SERVICE.approvePayoutBatch(batchId, 'Send', 'The board approved the extra trips');
        }
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Event_Staff' }
        )) {
            refusals.add(approvalRefusal(batchId, 'Hold', null));
        }
        Assert.areEqual(
            new List<String>{
                'PW_Error_Prv_Needs_Note',
                'PW_Error_Validation',
                'PW_Error_Validation',
                'PW_Error_Not_Found',
                'PW_Error_Not_Found',
                'PW_Error_Prv_Slot_Not_Ready',
                'PW_Error_Not_Authorized'
            },
            refusals,
            'Each refused'
        );
        Assert.areEqual(1, view.overYearLimit, 'Over the limit');
        Assert.isNotNull(payoutOf(ava.Id).PW_Request_Id__c, 'Sent anyway');
        Assert.areEqual(
            'The board approved the extra trips',
            [SELECT PW_Approval_Note__c FROM PW_Payout_Batch__c WHERE Id = :batchId WITH SYSTEM_MODE]
            .PW_Approval_Note__c,
            'The note is kept'
        );
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Provider_Outbox__c WITH SYSTEM_MODE], 'One request');
    }

    @IsTest
    static void aFailedPayoutIsPaidInTheNextBatchAndOnePaidResultCompletesTheBatch() {
        stubOut();
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        PW_DateRangeDto first = monthsAgo(2);
        approvedClaims(people, first.startDate);
        shiftsWorked(people, first.startDate.addDays(1));
        Id firstBatch;
        PW_PayoutBatchViewDto next;
        System.runAs(payoutManager()) {
            firstBatch = SERVICE.buildPayoutBatch(first).batchId;
            SERVICE.approvePayoutBatch(firstBatch, 'Hold', null);
            Map<Id, String> keyByPerson = new Map<Id, String>();
            for (PW_Payout__c payout : [SELECT PW_Contact__c, PW_Request_Id__c FROM PW_Payout__c WITH SYSTEM_MODE]) {
                keyByPerson.put(payout.PW_Contact__c, payout.PW_Request_Id__c);
            }
            List<PW_PayoutResultDto> results = new List<PW_PayoutResultDto>{
                result(keyByPerson.get(people[0].Id), 'Failed'),
                result(keyByPerson.get(people[1].Id), 'Paid')
            };
            SERVICE.recordPayoutResults(results);
            next = SERVICE.buildPayoutBatch(monthsAgo(1));
        }
        Assert.areEqual(
            'Completed',
            [SELECT PW_Status__c FROM PW_Payout_Batch__c WHERE Id = :firstBatch WITH SYSTEM_MODE].PW_Status__c,
            'One paid and one failed: every payout has a result, so the batch is Completed'
        );
        Assert.areEqual(1, next.payouts, 'Only the failed payout is paid again');
        Assert.areEqual(70, next.total, 'Its claim and its shift');
        Assert.areEqual(
            2,
            [
                SELECT COUNT()
                FROM PW_Expense_Claim__c
                WHERE PW_Payout__r.PW_Payout_Batch__c = :firstBatch
                WITH SYSTEM_MODE
            ] +
            [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Payout__r.PW_Payout_Batch__c = :firstBatch WITH SYSTEM_MODE],
            'The paid claim and shift keep their payout'
        );
        Assert.areEqual(
            2,
            [
                SELECT COUNT()
                FROM PW_Expense_Claim__c
                WHERE PW_Payout__r.PW_Payout_Batch__c = :next.batchId
                WITH SYSTEM_MODE
            ] +
            [
                SELECT COUNT()
                FROM PW_Assignment__c
                WHERE PW_Payout__r.PW_Payout_Batch__c = :next.batchId
                WITH SYSTEM_MODE
            ],
            'The failed claim and shift now point at the next batch'
        );
    }

    @IsTest
    static void twoHundredClaimsAndShiftsAreBatchedAndApprovedWithinBudget() {
        stubOut();
        List<Contact> people = PW_TestDataFactory.createContacts(200);
        approvedClaims(people, monthsAgo(1).startDate);
        shiftsWorked(people, monthsAgo(1).startDate.addDays(1));
        User manager = payoutManager();
        PW_PayoutBatchViewDto built;
        PW_PayoutBatchViewDto approved;
        List<Integer> used = new List<Integer>();
        System.runAs(manager) {
            Test.startTest();
            built = SERVICE.buildPayoutBatch(monthsAgo(1));
            used.add(Limits.getQueries());
            used.add(Limits.getDmlStatements());
            approved = SERVICE.approvePayoutBatch(built.batchId, 'Hold', null);
            used.add(Limits.getQueries() - used[0]);
            used.add(Limits.getDmlStatements() - used[1]);
            Test.stopTest();
        }
        Assert.areEqual(200, built.payouts, 'One payout per person');
        Assert.areEqual(14000, built.total, 'A claim of 20 and a shift of 50 each');
        Assert.areEqual(200, approved.payouts, 'All approved');
        Assert.areEqual(200, [SELECT COUNT() FROM PW_Provider_Outbox__c WITH SYSTEM_MODE], 'One request each');
        Assert.isTrue(used[0] <= 6, 'Build: at most 6 SOQL queries: ' + used[0]);
        Assert.isTrue(used[1] <= 4, 'Build: at most 4 DML statements: ' + used[1]);
        Assert.isTrue(used[2] <= 3, 'Approve: at most 3 SOQL queries: ' + used[2]);
        Assert.isTrue(used[3] <= 2, 'Approve: at most 2 DML statements: ' + used[3]);
    }

    /** The Stipend slot, ready unless a test turns it off. */
    private class StipendSlot implements PW_IProviderSlotsSlotsService {
        /**
         * The Stipend slot.
         * @return one status
         */
        public List<PW_SlotStatusDto> getSlotStatuses() {
            PW_SlotStatusDto stipend = new PW_SlotStatusDto();
            stipend.ready = slotReady;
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

    /** Messaging, faked: sends nothing. */
    private class Mailbox implements PW_IMessagingSendsService {
        /**
         * Takes the emails and sends nothing.
         * @param sends the emails
         * @return an empty list
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used here.
         * @param asOf the time
         * @return nothing
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return null;
        }
    }
}
