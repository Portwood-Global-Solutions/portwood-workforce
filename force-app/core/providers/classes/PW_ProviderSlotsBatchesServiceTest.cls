/**
 * Tests for PW_ProviderSlotsBatchesService (A45): staff find payout batches newest first, read a batch's
 * payouts 200 at a time and the held ones on request, see a blank name for a person they cannot read,
 * and are refused without Read on Payout Batch.
 */
@IsTest(
    testFor='ApexClass:PW_ProviderSlotsBatchesService, ApexClass:PW_ProviderSlotsBatchesSelector, ApexClass:PW_ReadableRecords'
)
private class PW_ProviderSlotsBatchesServiceTest {
    private static final PW_IProviderSlotsBatchesService SERVICE = new PW_ProviderSlotsBatchesService();

    private static User staff(String permissionSetGroup) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ permissionSetGroup });
    }

    private static PW_Payout_Batch__c batch(String status, Integer monthsBack) {
        Date start = Date.today().toStartOfMonth().addMonths(-monthsBack);
        return PW_TestDataFactoryProviderSlots.payoutBatch()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Payout_Batch__c.PW_Status__c => status,
                        PW_Payout_Batch__c.PW_Period_Start__c => start,
                        PW_Payout_Batch__c.PW_Period_End__c => start.addMonths(1).addDays(-1)
                    }
                }
            )[0];
    }

    // One payout of 10 for each person in the list, the first overLimit of them over the Yearly Stipend Limit.
    private static List<PW_Payout__c> payouts(Id batchId, List<Id> people, Integer overLimit) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < people.size(); i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Payout__c.PW_Payout_Batch__c => batchId,
                    PW_Payout__c.PW_Contact__c => people[i],
                    PW_Payout__c.PW_Amount__c => 10,
                    PW_Payout__c.PW_Hours__c => 2,
                    PW_Payout__c.PW_Status__c => 'Pending',
                    PW_Payout__c.PW_Over_Year_Limit__c => i < overLimit
                }
            );
        }
        return PW_TestDataFactoryProviderSlots.payout().insertRows(rows);
    }

    // count people, taken in turn from a few saved ones.
    private static List<Id> people(Integer count) {
        List<Contact> saved = PW_TestDataFactory.createContacts(Math.min(count, 5));
        List<Id> people = new List<Id>();
        for (Integer i = 0; i < count; i++) {
            people.add(saved[Math.mod(i, saved.size())].Id);
        }
        return people;
    }

    private static String refusal(Id batchId, Id afterPayoutId, String filter) {
        try {
            SERVICE.getPayoutBatch(batchId, afterPayoutId, filter);
            return null;
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
    }

    @IsTest
    static void staffFindPayoutBatchesNewestFirst() {
        PW_Payout_Batch__c pb1 = batch('Completed', 3);
        PW_Payout_Batch__c pb2 = batch('Approved', 2);
        PW_Payout_Batch__c pb3 = batch('Draft', 1);
        Test.setCreatedDate(pb1.Id, Datetime.now().addDays(-3));
        Test.setCreatedDate(pb2.Id, Datetime.now().addDays(-2));
        Test.setCreatedDate(pb3.Id, Datetime.now().addDays(-1));
        payouts(pb1.Id, people(3), 1);
        List<PW_PayoutBatchViewDto> all;
        List<PW_PayoutBatchViewDto> drafts;
        Integer queries;
        String badStatus;
        System.runAs(staff('PW_Coordinator')) {
            Test.startTest();
            all = SERVICE.listPayoutBatches(new List<String>());
            queries = Limits.getQueries();
            drafts = SERVICE.listPayoutBatches(new List<String>{ 'Draft' });
            Test.stopTest();
            try {
                SERVICE.listPayoutBatches(new List<String>{ 'Lost' });
            } catch (PW_Exception error) {
                badStatus = error.getLabelKey();
            }
        }
        Assert.areEqual(3, all.size(), 'Every batch: ' + JSON.serialize(all));
        Assert.areEqual(
            new List<Id>{ pb3.Id, pb2.Id, pb1.Id },
            new List<Id>{ all[0].batchId, all[1].batchId, all[2].batchId },
            'Newest first'
        );
        Assert.areEqual(3, all[2].payouts, 'PB-1 payouts');
        Assert.areEqual(30, all[2].total, 'PB-1 total');
        Assert.areEqual(1, all[2].overYearLimit, 'PB-1 over-limit count');
        Assert.areEqual('Completed', all[2].status, 'PB-1 status');
        Assert.areEqual(Date.today().toStartOfMonth().addMonths(-3), all[2].range.startDate, 'PB-1 period');
        Assert.areEqual(0, all[0].payouts, 'PB-3 has none');
        Assert.areEqual(0, all[0].overYearLimit, 'PB-3 none over');
        Assert.isTrue(queries <= 2, 'At most 2 SOQL queries: ' + queries);
        Assert.areEqual(1, drafts.size(), 'Only the Draft');
        Assert.areEqual(pb3.Id, drafts[0].batchId, 'PB-3');
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, badStatus, 'An unknown status is refused');
    }

    @IsTest
    static void aBatchsPayoutsCome200AtATimeAndTheHeldOnesOnRequest() {
        PW_Payout_Batch__c pb7 = batch('Draft', 1);
        payouts(pb7.Id, people(250), 3);
        PW_PayoutBatchDetailDto first;
        PW_PayoutBatchDetailDto second;
        Integer firstQueries;
        Integer secondQueries;
        System.runAs(staff('PW_Coordinator')) {
            Test.startTest();
            first = SERVICE.getPayoutBatch(pb7.Id, null, null);
            firstQueries = Limits.getQueries();
            second = SERVICE.getPayoutBatch(pb7.Id, first.nextPayoutId, 'All');
            secondQueries = Limits.getQueries() - firstQueries;
            Test.stopTest();
        }
        Assert.areEqual(200, first.payouts.size(), 'A page of 200');
        Assert.isNotNull(first.nextPayoutId, 'More to come');
        Assert.areEqual(first.payouts[199].payoutId, first.nextPayoutId, 'The next page starts after the last one');
        Assert.isTrue(first.canManage, 'A coordinator holds PW_Manage_Payouts');
        Assert.areEqual(250, first.batch.payouts, 'The whole batch counted');
        Assert.areEqual(2500, first.batch.total, 'The whole batch total');
        Assert.areEqual(3, first.batch.overYearLimit, 'Three over the limit');
        Assert.areEqual('Draft', first.batch.status, 'A draft');
        Assert.isNull(first.approvalNote, 'Not approved yet');
        Assert.isNull(first.approvedByName, 'No approver yet');
        Assert.areEqual(50, second.payouts.size(), 'The other 50');
        Assert.isNull(second.nextPayoutId, 'The last page');
        Set<Id> seen = new Set<Id>();
        for (PW_PayoutLineDto line : first.payouts) {
            seen.add(line.payoutId);
        }
        for (PW_PayoutLineDto line : second.payouts) {
            seen.add(line.payoutId);
        }
        Assert.areEqual(250, seen.size(), 'Every payout once');
        Assert.isTrue(
            firstQueries <= 3 && secondQueries <= 3,
            'At most 3 SOQL a call: ' + firstQueries + ', ' + secondQueries
        );
    }

    @IsTest
    static void theHeldPayoutsComeOnRequest() {
        PW_Payout_Batch__c pb7 = batch('Draft', 1);
        payouts(pb7.Id, people(5), 3);
        PW_PayoutBatchDetailDto held;
        System.runAs(staff('PW_Coordinator')) {
            held = SERVICE.getPayoutBatch(pb7.Id, null, 'Over Limit');
        }
        Assert.areEqual(3, held.payouts.size(), 'The 3 held payouts');
        Assert.isNull(held.nextPayoutId, 'All on one page');
        for (PW_PayoutLineDto line : held.payouts) {
            Assert.isTrue(line.overYearLimit, 'Over the limit');
        }
        PW_PayoutLineDto line = held.payouts[0];
        Assert.areEqual(10, line.amount, 'The amount');
        Assert.areEqual(2, line.hours, 'The hours');
        Assert.areEqual('Pending', line.status, 'The status');
    }

    @IsTest
    static void anApprovedBatchAnswersItsApprovalAndABlankNameForAPersonTheCallerCannotRead() {
        User casey = staff('PW_Coordinator');
        Contact hidden = PW_TestDataFactory.createContacts(1)[0];
        Contact own;
        System.runAs(casey) {
            own = PW_TestDataFactory.createContacts(1)[0];
        }
        PW_Payout_Batch__c batch = batch('Approved', 1);
        Datetime approvedOn = Datetime.now().addHours(-1);
        update new PW_Payout_Batch__c(
            Id = batch.Id,
            PW_Approved_By__c = UserInfo.getUserId(),
            PW_Approved_On__c = approvedOn,
            PW_Approval_Note__c = 'Board agreed'
        );
        List<PW_Payout__c> saved = payouts(batch.Id, new List<Id>{ hidden.Id, own.Id }, 0);
        PW_PayoutBatchDetailDto detail;
        Boolean seesHidden;
        System.runAs(casey) {
            seesHidden = ![SELECT Id FROM Contact WHERE Id = :hidden.Id WITH USER_MODE].isEmpty();
            detail = SERVICE.getPayoutBatch(batch.Id, null, '');
        }
        Assert.isFalse(seesHidden, 'The fixture: Casey cannot read that person');
        Assert.areEqual('Board agreed', detail.approvalNote, 'The note');
        Assert.areEqual(UserInfo.getName(), detail.approvedByName, 'The approver');
        Assert.areEqual(approvedOn, detail.approvedOn, 'When');
        Map<Id, String> names = new Map<Id, String>();
        for (PW_PayoutLineDto line : detail.payouts) {
            names.put(line.payoutId, line.contactName);
        }
        Assert.areEqual(2, names.size(), 'Both payouts come back');
        Assert.isNull(names.get(saved[0].Id), 'A person Casey cannot read has no name');
        Assert.isNotNull(names.get(saved[1].Id), 'A person Casey can read is named');
    }

    @IsTest
    static void someoneWhoCannotReadPayoutBatchesIsRefused() {
        PW_Payout_Batch__c pb7 = batch('Draft', 1);
        PW_Payout_Batch__c gone = batch('Draft', 2);
        Id payoutId = payouts(pb7.Id, people(1), 0)[0].Id;
        delete gone;
        List<String> refusals = new List<String>();
        List<PW_PayoutBatchViewDto> listed;
        System.runAs(staff('PW_Event_Staff')) {
            try {
                listed = SERVICE.listPayoutBatches(null);
            } catch (PW_Exception error) {
                refusals.add(error.getLabelKey());
            }
            refusals.add(refusal(pb7.Id, null, null));
        }
        System.runAs(staff('PW_Coordinator')) {
            refusals.add(refusal(gone.Id, null, null));
            refusals.add(refusal(payoutId, null, null));
            refusals.add(refusal(null, null, null));
            refusals.add(refusal(pb7.Id, pb7.Id, null));
            refusals.add(refusal(pb7.Id, null, 'Held'));
        }
        Assert.isNull(listed, 'Nothing about PB-7 comes back');
        Assert.areEqual(
            new List<String>{
                PW_Exception.LABEL_NOT_AUTHORIZED,
                PW_Exception.LABEL_NOT_AUTHORIZED,
                'PW_Error_Not_Found',
                'PW_Error_Not_Found',
                'PW_Error_Not_Found',
                'PW_Error_Not_Found',
                PW_Exception.LABEL_VALIDATION
            },
            refusals,
            'Each refused'
        );
    }
}
