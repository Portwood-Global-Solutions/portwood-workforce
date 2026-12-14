/**
 * The Batches part of the ProviderSlots service (A45): find payout batches and read a page of their
 * payouts, for the Console's Approve step. Reading changes nothing, so the gate is Read on Payout
 * Batch and Payout (a describe check), not PW_Manage_Payouts, which is only reported as canManage.
 * Every read runs in user mode, so a batch the caller cannot see answers PW_Error_Not_Found, the same
 * as a missing one, and a person the caller cannot see comes back with no name.
 */
public with sharing class PW_ProviderSlotsBatchesService implements PW_IProviderSlotsBatchesService {
    /** How many payouts one page holds. */
    public static final Integer PAGE_SIZE = 200;
    private static final Integer MAX_STATUSES = 5;
    private static final String OVER_LIMIT = 'Over Limit';
    private static final Set<String> FILTERS = new Set<String>{ 'All', OVER_LIMIT };
    private static final String MANAGE_PAYOUTS = 'PW_Manage_Payouts';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final PW_ProviderSlotsBatchesSelector SELECTOR = new PW_ProviderSlotsBatchesSelector();

    /**
     * The payout batches in some statuses, newest first, at most 50, each with its payouts, total, and
     * over-limit count.
     * @param statuses the statuses to keep; every status when empty
     * @return the batches
     */
    public List<PW_PayoutBatchViewDto> listPayoutBatches(List<String> statuses) {
        requireReader();
        Set<String> every = batchStatuses();
        Set<String> wanted = new Set<String>(statuses ?? new List<String>());
        require(wanted.size() <= MAX_STATUSES && every.containsAll(wanted), PW_Exception.LABEL_VALIDATION);
        Map<Id, PW_PayoutBatchViewDto> views = new Map<Id, PW_PayoutBatchViewDto>();
        List<PW_PayoutBatchViewDto> ordered = new List<PW_PayoutBatchViewDto>();
        for (PW_Payout_Batch__c batch : SELECTOR.selectBatches(wanted.isEmpty() ? every : wanted)) {
            PW_PayoutBatchViewDto view = view(batch);
            views.put(batch.Id, view);
            ordered.add(view);
        }
        addOverLimitCounts(views);
        return ordered;
    }

    /**
     * One payout batch with a page of 200 of its payouts in Id order.
     * @param batchId the batch
     * @param afterPayoutId the nextPayoutId of the page before; blank for the first page
     * @param filter All (or blank), or Over Limit for only the payouts over the Yearly Stipend Limit
     * @return the batch, its approval, canManage, and the page, with nextPayoutId when more remain
     */
    public PW_PayoutBatchDetailDto getPayoutBatch(Id batchId, Id afterPayoutId, String filter) {
        requireReader();
        require(String.isBlank(filter) || FILTERS.contains(filter), PW_Exception.LABEL_VALIDATION);
        require(batchId?.getSObjectType() == PW_Payout_Batch__c.SObjectType, LABEL_NOT_FOUND);
        require(afterPayoutId == null || afterPayoutId.getSObjectType() == PW_Payout__c.SObjectType, LABEL_NOT_FOUND);
        PW_ProviderSlotsBatchesSelector.PayoutPage page = new PW_ProviderSlotsBatchesSelector.PayoutPage();
        page.batchId = batchId;
        page.afterId = afterPayoutId ?? firstId();
        page.overLimitOnly = filter == OVER_LIMIT;
        page.size = PAGE_SIZE + 1;
        List<PW_Payout_Batch__c> found = SELECTOR.selectBatchWithPage(page);
        require(!found.isEmpty(), LABEL_NOT_FOUND);
        PW_PayoutBatchDetailDto detail = new PW_PayoutBatchDetailDto();
        detail.batch = view(found[0]);
        addOverLimitCounts(new Map<Id, PW_PayoutBatchViewDto>{ batchId => detail.batch });
        detail.approvalNote = found[0].PW_Approval_Note__c;
        detail.approvedByName = found[0].PW_Approved_By__r?.Name;
        detail.approvedOn = found[0].PW_Approved_On__c;
        detail.canManage = FeatureManagement.checkPermission(MANAGE_PAYOUTS);
        // A loop, not the list itself: a subquery of more than 200 rows is read only that way.
        List<PW_Payout__c> payouts = new List<PW_Payout__c>();
        Set<Id> people = new Set<Id>();
        for (PW_Payout__c payout : found[0].PW_Payouts__r) {
            payouts.add(payout);
            people.add(payout.PW_Contact__c);
        }
        Map<Id, Contact> readable = SELECTOR.selectReadablePeople(people);
        detail.payouts = new List<PW_PayoutLineDto>();
        for (Integer i = 0; i < Math.min(payouts.size(), PAGE_SIZE); i++) {
            detail.payouts.add(line(payouts[i], readable.containsKey(payouts[i].PW_Contact__c)));
        }
        detail.nextPayoutId = payouts.size() > PAGE_SIZE ? payouts[PAGE_SIZE - 1].Id : null;
        return detail;
    }

    // Read on Payout Batch and Payout, or nothing about any batch comes back.
    private static void requireReader() {
        Boolean reads =
            Schema.SObjectType.PW_Payout_Batch__c.isAccessible() && Schema.SObjectType.PW_Payout__c.isAccessible();
        if (!reads) {
            throw PW_Exception.notAuthorized('No Read on Payout Batch');
        }
    }

    private static void require(Boolean ok, String labelKey) {
        if (!ok) {
            throw PW_Exception.validation(labelKey, 'Refused: ' + labelKey);
        }
    }

    private static Set<String> batchStatuses() {
        Set<String> statuses = new Set<String>();
        for (Schema.PicklistEntry entry : PW_Payout_Batch__c.PW_Status__c.getDescribe().getPicklistValues()) {
            statuses.add(entry.getValue());
        }
        return statuses;
    }

    // The lowest possible Payout Id, so the first page starts at the beginning.
    private static Id firstId() {
        return Id.valueOf(
            PW_Payout__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000000'
        );
    }

    private static PW_PayoutBatchViewDto view(PW_Payout_Batch__c batch) {
        PW_PayoutBatchViewDto view = new PW_PayoutBatchViewDto();
        view.batchId = batch.Id;
        view.range = new PW_DateRangeDto();
        view.range.startDate = batch.PW_Period_Start__c;
        view.range.endDate = batch.PW_Period_End__c;
        view.status = batch.PW_Status__c;
        view.payouts = Integer.valueOf(batch.PW_Payout_Count__c ?? 0);
        view.total = batch.PW_Total_Amount__c ?? 0;
        view.overYearLimit = 0;
        return view;
    }

    private static void addOverLimitCounts(Map<Id, PW_PayoutBatchViewDto> views) {
        for (AggregateResult row : SELECTOR.selectOverLimitCounts(views.keySet())) {
            views.get((Id) row.get('batchId')).overYearLimit = (Integer) row.get('payouts');
        }
    }

    private static PW_PayoutLineDto line(PW_Payout__c payout, Boolean personReadable) {
        PW_PayoutLineDto line = new PW_PayoutLineDto();
        line.payoutId = payout.Id;
        line.contactName = personReadable ? payout.PW_Contact__r?.Name : null;
        line.amount = payout.PW_Amount__c;
        line.hours = payout.PW_Hours__c;
        line.status = payout.PW_Status__c;
        line.overYearLimit = payout.PW_Over_Year_Limit__c;
        return line;
    }
}
