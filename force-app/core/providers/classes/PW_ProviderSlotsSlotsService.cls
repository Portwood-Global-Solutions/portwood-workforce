/**
 * The Slots part of the Provider Slots service: which adapter fills each slot and whether it is
 * ready, picking a slot's adapter, the test request, gifts, and the Give link. No callouts:
 * adapters answer Provider Request platform events and send results back through invocable actions
 * (standing rule 2).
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
    /** Every adapter kind a slot may use. */
    public static final Set<String> KINDS = new Set<String>{ KIND_MANUAL, KIND_FLOW, KIND_APEX, 'Event Only', 'Demo' };
    /** Label key for too many gifts in one call. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    /** Label key for a gift whose Provider Reference is already recorded. */
    public static final String LABEL_REPLAYED = 'PW_Error_Prv_Replayed_Result';
    /** The most gifts one call takes. */
    public static final Integer MAX_GIFTS = 200;
    /** The custom permission an adapter's user needs to record gifts. */
    public static final String INTAKE_PERMISSION = 'PW_Provider_Intake';
    /** The custom permission that makes a user a Portwood admin (A32, RT-29). */
    public static final String MANAGE_SETUP_PERMISSION = 'PW_Manage_Setup';

    private static final String DONATION_SLOT = 'Donation';
    private static final Integer MAX_HANDLER = 80;
    private static final Integer MAX_URL = 255;
    private static final Integer MAX_REFERENCE = 255;
    private static final Pattern HANDLER_SHAPE = Pattern.compile('^[A-Za-z][A-Za-z0-9_]*(\\.[A-Za-z][A-Za-z0-9_]*)?$');

    private static final Readiness READINESS = new Readiness();
    private static final ConfigCheck CONFIG_CHECK = new ConfigCheck();
    private static final GiftBook GIFT_BOOK = new GiftBook();

    private final PW_ProviderSlotsSlotsSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_ProviderSlotsSlotsService() {
        this.selector = new PW_ProviderSlotsSlotsSelector();
    }

    /**
     * Each slot's adapter and whether it is ready. A user who cannot read Provider Adapters sees
     * every slot with no adapter.
     * @return one status per slot
     */
    public List<PW_SlotStatusDto> getSlotStatuses() {
        Map<String, PW_Provider_Adapter__mdt> bySlot = activeBySlot(activeAdapters());
        Set<String> activeFlows = PW_ProviderSlotsSlotsSystem.activeFlows(READINESS.flowNames(bySlot.values()));
        List<PW_SlotStatusDto> statuses = new List<PW_SlotStatusDto>();
        for (String slot : SLOTS) {
            statuses.add(statusFor(slot, bySlot.get(slot), activeFlows));
        }
        return statuses;
    }

    /**
     * Picks a slot's adapter. A Flow must be active and an Apex class must exist. Saving deploys the
     * Provider Adapter records in the background, so the slot shows its new adapter once the
     * deployment finishes. Admins only.
     * @param input the Plug in a provider wizard's answers
     * @return the slot's status with its new adapter
     */
    public PW_SlotStatusDto configureSlot(PW_SlotConfigInputDto input) {
        if (!CONFIG_CHECK.valid(input)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Slot answers are missing or wrong');
        }
        if (!PW_ProviderSlotsSlotsSystem.isPortwoodAdmin(UserInfo.getUserId())) {
            throw PW_Exception.notAuthorized('Only a Portwood admin picks adapters');
        }
        String handler = CONFIG_CHECK.handlerOf(input);
        if (!CONFIG_CHECK.handlerExists(input.adapterKind, handler)) {
            throw PW_Exception.validation(LABEL_BAD_ADAPTER, 'No active Flow or Apex class named ' + handler);
        }
        PW_ProviderSlotsSlotsSystem.saveAdapter(input, handler);
        PW_SlotStatusDto status = new PW_SlotStatusDto();
        status.slot = input.slot;
        status.adapterKind = input.adapterKind;
        status.adapterName = handler ?? input.adapterKind;
        status.ready = true;
        return status;
    }

    /**
     * Saves a test request for a slot, which `publishProviderRequests` sends like any request, so
     * an admin can see the slot works end to end. Admins only (A32, RT-29): the PW_Manage_Setup
     * check comes first, with no query. It saves one Outgoing Provider Request and publishes
     * nothing itself.
     * @param slot the slot
     * @return the slot's status, with lastTestAt set to when the test was saved
     */
    public PW_SlotStatusDto sendTestRequest(String slot) {
        if (!FeatureManagement.checkPermission(MANAGE_SETUP_PERMISSION)) {
            throw PW_Exception.notAuthorized('Sending a test request is for admins');
        }
        if (!SLOTS.contains(slot)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Unknown slot');
        }
        PW_Provider_Adapter__mdt adapter = activeBySlot(activeAdapters()).get(slot);
        Set<String> activeFlows = PW_ProviderSlotsSlotsSystem.activeFlows(
            READINESS.flowNames(new List<PW_Provider_Adapter__mdt>{ adapter })
        );
        PW_SlotStatusDto status = statusFor(slot, adapter, activeFlows);
        if (!status.ready) {
            throw PW_Exception.validation(LABEL_NOT_READY, 'The slot cannot take a test request');
        }
        PW_ProviderSlotsSlotsSystem.saveTest(slot);
        status.lastTestAt = Datetime.now();
        return status;
    }

    /**
     * Stores gifts from the donation slot. Only a user who holds the PW_Provider_Intake custom
     * permission may record gifts; the gifts are then saved in system mode, since the adapter's user
     * need not see gifts. A gift whose Provider Reference is already recorded anywhere in the org is
     * refused, as is a second gift with the same reference in this call. Each gift gets its own
     * result, in order.
     * @param gifts the gifts, 200 at most
     * @return one result per gift
     */
    public List<PW_RecordResultDto> recordGifts(List<PW_GiftInputDto> gifts) {
        if (!FeatureManagement.checkPermission(INTAKE_PERMISSION)) {
            throw PW_Exception.notAuthorized('Recording gifts needs the provider intake permission');
        }
        List<PW_GiftInputDto> items = gifts ?? new List<PW_GiftInputDto>();
        if (items.size() > MAX_GIFTS) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'Too many gifts');
        }
        Set<String> used = PW_ProviderSlotsSlotsSystem.usedGiftReferences(GIFT_BOOK.referencesOf(items));
        String provider = PW_ProviderSlotsSlotsSystem.donationAdapterName();
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        List<PW_Gift__c> rows = new List<PW_Gift__c>();
        List<PW_RecordResultDto> pending = new List<PW_RecordResultDto>();
        for (PW_GiftInputDto gift : items) {
            PW_RecordResultDto result = GIFT_BOOK.check(gift, used);
            results.add(result);
            if (result.errorKey == null) {
                rows.add(GIFT_BOOK.giftRecord(gift, provider));
                pending.add(result);
            }
        }
        GIFT_BOOK.save(rows, pending);
        return results;
    }

    /**
     * The org's donation link for the portal's Give button.
     * @return the active Donation adapter's Give Link, or null when it is blank
     */
    public String getGiveLink() {
        return PW_ProviderSlotsSlotsSystem.giveLink();
    }

    private List<PW_Provider_Adapter__mdt> activeAdapters() {
        try {
            return selector.selectActiveAdapters();
        } catch (QueryException error) {
            return new List<PW_Provider_Adapter__mdt>();
        }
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
            if (READINESS.kindOf(bySlot.get(adapter.PW_Slot__c)) == KIND_MANUAL) {
                bySlot.put(adapter.PW_Slot__c, adapter);
            }
        }
        return bySlot;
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
        status.adapterKind = READINESS.kindOf(adapter);
        status.adapterName = READINESS.nameOf(adapter);
        status.reasonKey = READINESS.reasonFor(adapter, activeFlows);
        status.ready = status.reasonKey == null;
        return status;
    }

    private static Boolean needsHandler(String kind) {
        return kind == KIND_FLOW || kind == KIND_APEX;
    }

    /**
     * Whether an adapter can take requests.
     */
    private class Readiness {
        /**
         * The Flow names of the Flow adapters.
         * @param adapters the adapters; null entries are skipped
         * @return the Flow API names
         */
        public Set<String> flowNames(List<PW_Provider_Adapter__mdt> adapters) {
            Set<String> names = new Set<String>();
            for (PW_Provider_Adapter__mdt adapter : adapters) {
                if (kindOf(adapter) == KIND_FLOW) {
                    names.add(handlerOf(adapter));
                }
            }
            names.remove('');
            return names;
        }

        /**
         * Why an adapter cannot take requests, as a label key.
         * @param adapter the adapter, or null for none
         * @param activeFlows active Flow API names, lower case
         * @return the label key, or null when it is ready
         */
        public String reasonFor(PW_Provider_Adapter__mdt adapter, Set<String> activeFlows) {
            String kind = kindOf(adapter);
            String handler = handlerOf(adapter);
            if (adapter == null || (needsHandler(kind) && String.isBlank(handler))) {
                return LABEL_NOT_READY;
            }
            Boolean found = kind == KIND_FLOW
                ? activeFlows.contains(handler.toLowerCase())
                : kind != KIND_APEX || Type.forName(handler) != null;
            return found ? null : LABEL_BAD_ADAPTER;
        }

        /**
         * An adapter's kind.
         * @param adapter the adapter, or null
         * @return its kind, Manual when blank or none
         */
        public String kindOf(PW_Provider_Adapter__mdt adapter) {
            return String.isBlank(adapter?.PW_Kind__c) ? KIND_MANUAL : adapter.PW_Kind__c;
        }

        /**
         * An adapter's name for the screen: its Flow or class, else its adapter name.
         * @param adapter the adapter, or null
         * @return the name, or null for none
         */
        public String nameOf(PW_Provider_Adapter__mdt adapter) {
            String handler = handlerOf(adapter);
            return String.isBlank(handler) ? adapter?.PW_Adapter_Name__c : handler;
        }

        private String handlerOf(PW_Provider_Adapter__mdt adapter) {
            return (adapter?.PW_Handler_Class__c ?? '').trim();
        }
    }

    /**
     * Checks the Plug in a provider wizard's answers.
     */
    private class ConfigCheck {
        /**
         * Whether every answer is there and the right shape.
         * @param input the answers
         * @return true when they are
         */
        public Boolean valid(PW_SlotConfigInputDto input) {
            return input != null &&
                SLOTS.contains(input.slot) &&
                KINDS.contains(input.adapterKind) &&
                validHandler(input) &&
                validGiveUrl(input);
        }

        /**
         * The Flow or class name, trimmed, for kinds that need one.
         * @param input the answers
         * @return the name, or null
         */
        public String handlerOf(PW_SlotConfigInputDto input) {
            return needsHandler(input.adapterKind) ? input.adapterName.trim() : null;
        }

        /**
         * Whether a Flow is active or an Apex class exists. Kinds with no handler always pass.
         * @param kind the adapter kind
         * @param handler the Flow or class name, or null
         * @return true when it can be used
         */
        public Boolean handlerExists(String kind, String handler) {
            if (handler == null) {
                return true;
            }
            if (!HANDLER_SHAPE.matcher(handler).matches()) {
                return false;
            }
            return kind == KIND_FLOW
                ? !PW_ProviderSlotsSlotsSystem.activeFlows(new Set<String>{ handler }).isEmpty()
                : Type.forName(handler) != null;
        }

        private Boolean validHandler(PW_SlotConfigInputDto input) {
            Integer size = input.adapterName?.trim()?.length() ?? 0;
            return !needsHandler(input.adapterKind) || (size > 0 && size <= MAX_HANDLER);
        }

        private Boolean validGiveUrl(PW_SlotConfigInputDto input) {
            String url = input.giveUrl?.trim() ?? '';
            return url.length() == 0 ||
                (input.slot == DONATION_SLOT &&
                url.length() <= MAX_URL &&
                url.startsWithIgnoreCase('https://') &&
                !url.containsWhitespace());
        }
    }

    /**
     * Checks and saves gifts.
     */
    private with sharing class GiftBook {
        /**
         * The Provider References of the gifts, lower case.
         * @param gifts the gifts
         * @return their references
         */
        public Set<String> referencesOf(List<PW_GiftInputDto> gifts) {
            Set<String> references = new Set<String>();
            for (PW_GiftInputDto gift : gifts) {
                references.add(referenceOf(gift));
            }
            references.remove('');
            return references;
        }

        /**
         * Checks one gift. A gift that may be saved claims its reference, so a second gift with the
         * same reference in the call is refused.
         * @param gift the gift
         * @param used Provider References already recorded, lower case
         * @return its result, with an error key when it is refused
         */
        public PW_RecordResultDto check(PW_GiftInputDto gift, Set<String> used) {
            PW_RecordResultDto result = new PW_RecordResultDto();
            result.success = false;
            if (!complete(gift)) {
                result.errorKey = PW_Exception.LABEL_VALIDATION;
            } else if (!used.add(referenceOf(gift))) {
                result.errorKey = LABEL_REPLAYED;
            }
            return result;
        }

        /**
         * The Gift record for a checked gift.
         * @param gift the gift
         * @param provider the adapter that recorded it
         * @return the unsaved record
         */
        public PW_Gift__c giftRecord(PW_GiftInputDto gift, String provider) {
            return new PW_Gift__c(
                PW_Contact__c = gift.contactId,
                PW_Amount__c = gift.amount,
                PW_Gift_Date__c = gift.giftDate,
                PW_Status__c = 'Received',
                PW_Provider__c = provider.left(40),
                PW_Provider_Ref__c = gift.providerReference.trim()
            );
        }

        /**
         * Saves the gifts through the System class with one DML statement and fills in their
         * results.
         * @param rows the gifts to save
         * @param pending their results, in the same order
         */
        public void save(List<PW_Gift__c> rows, List<PW_RecordResultDto> pending) {
            if (rows.isEmpty()) {
                return;
            }
            List<Database.SaveResult> saved = PW_ProviderSlotsSlotsSystem.saveGifts(rows);
            for (Integer i = 0; i < saved.size(); i++) {
                pending[i].success = saved[i].isSuccess();
                pending[i].recordId = saved[i].getId();
                pending[i].errorKey = saved[i].isSuccess() ? null : PW_Exception.LABEL_VALIDATION;
            }
        }

        private String referenceOf(PW_GiftInputDto gift) {
            return (gift?.providerReference ?? '').trim().toLowerCase();
        }

        private Boolean complete(PW_GiftInputDto gift) {
            Integer size = gift?.providerReference?.trim()?.length() ?? 0;
            return gift?.contactId?.getSobjectType() == Contact.SObjectType &&
                gift.amount > 0 &&
                gift.giftDate != null &&
                size > 0 &&
                size <= MAX_REFERENCE;
        }
    }
}
