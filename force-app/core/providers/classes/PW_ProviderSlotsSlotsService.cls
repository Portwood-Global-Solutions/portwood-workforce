/**
 * The Slots part of the Provider Slots service: which adapter fills each slot and whether it is
 * ready, and the Give link. No callouts: adapters answer platform events and send results back
 * through invocable actions (standing rule 2).
 *
 * configureSlot, sendTestRequest, and recordGifts are not built yet; they still answer with the
 * labeled not-built-yet error, as the generated stub does.
 */
public with sharing class PW_ProviderSlotsSlotsService implements PW_IProviderSlotsSlotsService {
    /** Label key for a slot with no usable adapter. */
    public static final String LABEL_NOT_READY = 'PW_Error_Prv_Slot_Not_Ready';
    /** Label key for a Flow or Apex class that cannot be found. */
    public static final String LABEL_BAD_ADAPTER = 'PW_Error_Prv_Bad_Adapter';
    /** The slots, in the order the Plug in a provider screen lists them. */
    public static final List<String> SLOTS = new List<String>{ 'Background Check', 'Payment', 'Donation', 'Stipend' };
    /** Adapter kinds. */
    public static final String KIND_MANUAL = 'Manual';
    public static final String KIND_FLOW = 'Flow';
    public static final String KIND_APEX = 'Apex';

    private final PW_ProviderSlotsSlotsSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_ProviderSlotsSlotsService() {
        this.selector = new PW_ProviderSlotsSlotsSelector();
    }

    /**
     * Each slot's adapter and whether it is ready. A user who cannot read Provider Adapters gets no
     * rows.
     * @return one status per slot
     */
    public List<PW_SlotStatusDto> getSlotStatuses() {
        List<PW_Provider_Adapter__mdt> adapters;
        try {
            adapters = selector.selectActiveAdapters();
        } catch (QueryException error) {
            return new List<PW_SlotStatusDto>();
        }
        Map<String, PW_Provider_Adapter__mdt> bySlot = activeBySlot(adapters);
        Set<String> activeFlows = PW_ProviderSlotsSlotsSystem.activeFlows(flowNames(bySlot.values()));
        List<PW_SlotStatusDto> statuses = new List<PW_SlotStatusDto>();
        for (String slot : SLOTS) {
            statuses.add(statusFor(slot, bySlot.get(slot), activeFlows));
        }
        return statuses;
    }

    /**
     * Not built yet: pick a slot's adapter.
     * @param input the Plug in a provider wizard's answers
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public PW_SlotStatusDto configureSlot(PW_SlotConfigInputDto input) {
        throw PW_ContractSupport.notImplemented('ProviderSlots.configureSlot');
    }

    /**
     * Not built yet: send a test request through a slot.
     * @param slot the slot
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public PW_SlotStatusDto sendTestRequest(String slot) {
        throw PW_ContractSupport.notImplemented('ProviderSlots.sendTestRequest');
    }

    /**
     * Not built yet: store gifts from the donation slot.
     * @param gifts the gifts
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public List<PW_RecordResultDto> recordGifts(List<PW_GiftInputDto> gifts) {
        throw PW_ContractSupport.notImplemented('ProviderSlots.recordGifts');
    }

    /**
     * The org's donation link for the portal's Give button.
     * @return the active Donation adapter's Give Link, or null when it is blank
     */
    public String getGiveLink() {
        return PW_ProviderSlotsSlotsSystem.giveLink();
    }

    /**
     * Picks one active adapter per slot. Only one should be active; when more are, an adapter that
     * is not Manual wins, since someone plugged it in on purpose.
     * @param adapters the active adapters, by developer name
     * @return slot to its adapter
     */
    @TestVisible
    private static Map<String, PW_Provider_Adapter__mdt> activeBySlot(List<PW_Provider_Adapter__mdt> adapters) {
        Map<String, PW_Provider_Adapter__mdt> bySlot = new Map<String, PW_Provider_Adapter__mdt>();
        for (PW_Provider_Adapter__mdt adapter : adapters) {
            PW_Provider_Adapter__mdt chosen = bySlot.get(adapter.PW_Slot__c);
            if (chosen == null || kindOf(chosen) == KIND_MANUAL) {
                bySlot.put(adapter.PW_Slot__c, adapter);
            }
        }
        return bySlot;
    }

    private static Set<String> flowNames(List<PW_Provider_Adapter__mdt> adapters) {
        Set<String> names = new Set<String>();
        for (PW_Provider_Adapter__mdt adapter : adapters) {
            if (kindOf(adapter) == KIND_FLOW && String.isNotBlank(adapter.PW_Handler_Class__c)) {
                names.add(adapter.PW_Handler_Class__c.trim());
            }
        }
        return names;
    }

    /**
     * Whether one slot is ready, and why not in a label key.
     * @param slot the slot
     * @param adapter its active adapter, or null
     * @param activeFlows active Flow API names, lower case
     * @return the status
     */
    @TestVisible
    private static PW_SlotStatusDto statusFor(String slot, PW_Provider_Adapter__mdt adapter, Set<String> activeFlows) {
        PW_SlotStatusDto status = new PW_SlotStatusDto();
        status.slot = slot;
        status.adapterKind = adapter == null ? KIND_MANUAL : kindOf(adapter);
        status.adapterName = adapter == null ? null : nameOf(adapter);
        status.reasonKey = adapter == null ? LABEL_NOT_READY : reasonFor(adapter, activeFlows);
        status.ready = status.reasonKey == null;
        return status;
    }

    private static String reasonFor(PW_Provider_Adapter__mdt adapter, Set<String> activeFlows) {
        String kind = kindOf(adapter);
        if (kind != KIND_FLOW && kind != KIND_APEX) {
            return null;
        }
        String handler = adapter.PW_Handler_Class__c == null ? '' : adapter.PW_Handler_Class__c.trim();
        if (String.isBlank(handler)) {
            return LABEL_NOT_READY;
        }
        Boolean found = kind == KIND_FLOW ? activeFlows.contains(handler.toLowerCase()) : Type.forName(handler) != null;
        return found ? null : LABEL_BAD_ADAPTER;
    }

    private static String kindOf(PW_Provider_Adapter__mdt adapter) {
        return String.isBlank(adapter.PW_Kind__c) ? KIND_MANUAL : adapter.PW_Kind__c;
    }

    private static String nameOf(PW_Provider_Adapter__mdt adapter) {
        return String.isBlank(adapter.PW_Handler_Class__c)
            ? adapter.PW_Adapter_Name__c
            : adapter.PW_Handler_Class__c.trim();
    }
}
