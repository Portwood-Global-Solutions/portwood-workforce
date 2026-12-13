/**
 * System-mode work for the Slots part of the Provider Slots service.
 *
 * Why system mode and without sharing:
 * - The portal's Give button asks for the donation link as the site guest user, who has no access to
 *   Provider Adapters.
 * - Whether a named Flow is active, and whether the running user is a Portwood admin, is setup data
 *   most staff cannot query.
 * - A gift's Provider Reference must be refused when any gift in the org already has it, including
 *   gifts the running user cannot see; only the matching references come back, never the gifts.
 * - Gifts are saved here (A14): the donation adapter's user holds the PW_Provider_Intake custom
 *   permission, which the service checks first, and need not have access to gifts.
 * - Provider Request events are published here, as the score asks of every part.
 * - Saving a slot's adapter deploys custom metadata, which only Apex in system context can do; the
 *   service checks that the user is a Portwood admin first.
 * Nothing here returns records.
 */
public without sharing class PW_ProviderSlotsSlotsSystem {
    private static final String DONATION_SLOT = 'Donation';
    private static final String KIND_MANUAL = 'Manual';
    private static final String ADMIN_GROUP = 'PW_Admin';
    private static final String ACTION_TEST = 'Test';
    private static final String ADAPTER_TYPE = 'PW_Provider_Adapter__mdt.';

    /** Starts adapter deployments; tests swap in a double, since Apex tests cannot deploy metadata. */
    @TestVisible
    private static Deployer deployer = new MetadataDeployer();

    /**
     * The active Donation adapter's Give Link.
     * @return the link, or null when no active Donation adapter has one
     */
    public static String giveLink() {
        return giveLinkFrom(PW_Provider_Adapter__mdt.getAll().values());
    }

    /**
     * The Give Link of the first active Donation adapter that has one.
     * @param adapters the adapters to look through
     * @return the link, or null
     */
    @TestVisible
    private static String giveLinkFrom(List<PW_Provider_Adapter__mdt> adapters) {
        for (PW_Provider_Adapter__mdt adapter : adapters) {
            if (
                adapter.PW_Slot__c == DONATION_SLOT &&
                adapter.PW_Active__c &&
                String.isNotBlank(adapter.PW_Give_Url__c)
            ) {
                return adapter.PW_Give_Url__c;
            }
        }
        return null;
    }

    /**
     * The name of the adapter that records gifts: the active Donation adapter, preferring one that
     * is not Manual.
     * @return the adapter name, Manual when there is none
     */
    public static String donationAdapterName() {
        return donationAdapterNameFrom(PW_Provider_Adapter__mdt.getAll().values());
    }

    @TestVisible
    private static String donationAdapterNameFrom(List<PW_Provider_Adapter__mdt> adapters) {
        String name = KIND_MANUAL;
        for (PW_Provider_Adapter__mdt adapter : adapters) {
            if (
                adapter.PW_Slot__c == DONATION_SLOT &&
                adapter.PW_Active__c &&
                adapter.PW_Kind__c != KIND_MANUAL &&
                String.isNotBlank(adapter.PW_Adapter_Name__c)
            ) {
                name = adapter.PW_Adapter_Name__c;
            }
        }
        return name;
    }

    /**
     * Which of the named Flows exist and are active.
     * @param apiNames Flow API names
     * @return the API names of the active Flows, lower case
     */
    public static Set<String> activeFlows(Set<String> apiNames) {
        Set<String> active = new Set<String>();
        if (apiNames.isEmpty()) {
            return active;
        }
        for (FlowDefinitionView flow : [
            SELECT ApiName
            FROM FlowDefinitionView
            WHERE ApiName IN :apiNames AND IsActive = TRUE
            WITH SYSTEM_MODE
            LIMIT 200
        ]) {
            active.add(flow.ApiName.toLowerCase());
        }
        return active;
    }

    /**
     * Whether a user is a Portwood admin: in the Portwood Admin group, or allowed to customize the
     * org.
     * @param userId the user
     * @return true for an admin
     */
    public static Boolean isPortwoodAdmin(Id userId) {
        return ![
                SELECT Id
                FROM PermissionSetAssignment
                WHERE
                    AssigneeId = :userId
                    AND (PermissionSetGroup.DeveloperName = :ADMIN_GROUP
                    OR PermissionSet.PermissionsCustomizeApplication = TRUE)
                WITH SYSTEM_MODE
                LIMIT 1
            ]
            .isEmpty();
    }

    /**
     * Which of these Provider References a gift in the org already has, whoever can see it.
     * @param references the references, lower case
     * @return the ones already used, lower case
     */
    public static Set<String> usedGiftReferences(Set<String> references) {
        Set<String> used = new Set<String>();
        if (references.isEmpty()) {
            return used;
        }
        for (PW_Gift__c gift : [
            SELECT PW_Provider_Ref__c
            FROM PW_Gift__c
            WHERE PW_Provider_Ref__c IN :references
            WITH SYSTEM_MODE
            LIMIT 2000
        ]) {
            used.add(gift.PW_Provider_Ref__c.toLowerCase());
        }
        return used;
    }

    /**
     * Saves gifts the service has checked, in system mode. Each gift succeeds or fails on its own.
     * Call only after the service has checked the PW_Provider_Intake custom permission.
     * @param gifts the gifts to insert
     * @return one save result per gift, in order
     */
    public static List<Database.SaveResult> saveGifts(List<PW_Gift__c> gifts) {
        return Database.insert(gifts, false, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Publishes a test Provider Request through a slot. It names no record and carries no data.
     * @param slot the slot
     * @param adapterName the slot's adapter
     * @return true when the event was published
     */
    public static Boolean publishTest(String slot, String adapterName) {
        PW_Provider_Request__e request = new PW_Provider_Request__e(
            PW_Slot__c = slot,
            PW_Adapter_Name__c = adapterName,
            PW_Action__c = ACTION_TEST,
            PW_Correlation_Id__c = EncodingUtil.convertToHex(Crypto.generateAesKey(128)),
            PW_Payload_Json__c = JSON.serialize(new Map<String, Object>{ 'test' => true })
        );
        return EventBus.publish(request).isSuccess();
    }

    /**
     * Saves a slot's adapter by deploying Provider Adapter records: the chosen adapter, active, and
     * every other active adapter of the slot that is not Manual, turned off. Choosing Manual saves
     * the slot's Manual adapter. The deployment runs in the background.
     * @param input the wizard's answers, already checked
     * @param handler the Flow or class name, trimmed, or null
     * @return the deployment Id
     */
    public static String saveAdapter(PW_SlotConfigInputDto input, String handler) {
        Metadata.DeployContainer container = new Metadata.DeployContainer();
        for (
            Metadata.CustomMetadata record : adapterRecords(input, handler, PW_Provider_Adapter__mdt.getAll().values())
        ) {
            container.addMetadata(record);
        }
        return deployer.enqueue(container);
    }

    /**
     * The Provider Adapter records that save a slot's adapter.
     * @param input the wizard's answers
     * @param handler the Flow or class name, or null
     * @param existing the adapters in the org
     * @return the records to deploy, the chosen one first
     */
    @TestVisible
    private static List<Metadata.CustomMetadata> adapterRecords(
        PW_SlotConfigInputDto input,
        String handler,
        List<PW_Provider_Adapter__mdt> existing
    ) {
        String chosen = chosenName(input);
        String giveUrl = input.slot == DONATION_SLOT && String.isNotBlank(input.giveUrl) ? input.giveUrl.trim() : null;
        String adapterName = handler == null ? input.adapterKind : handler.left(40);
        List<Metadata.CustomMetadata> records = new List<Metadata.CustomMetadata>{
            customMetadata(
                chosen,
                input.slot + ' ' + input.adapterKind,
                new Map<String, Object>{
                    'PW_Slot__c' => input.slot,
                    'PW_Adapter_Name__c' => adapterName,
                    'PW_Kind__c' => input.adapterKind,
                    'PW_Handler_Class__c' => handler,
                    'PW_Give_Url__c' => giveUrl,
                    'PW_Active__c' => true
                }
            )
        };
        for (PW_Provider_Adapter__mdt adapter : existing) {
            if (turnsOff(adapter, input.slot, chosen)) {
                records.add(turnedOff(adapter));
            }
        }
        return records;
    }

    private static String chosenName(PW_SlotConfigInputDto input) {
        String suffix = input.adapterKind == KIND_MANUAL ? '_Manual' : '_Plugged_In';
        return 'PW_' + input.slot.replace(' ', '_') + suffix;
    }

    private static Boolean turnsOff(PW_Provider_Adapter__mdt adapter, String slot, String chosen) {
        return adapter.PW_Slot__c == slot &&
            adapter.PW_Active__c &&
            adapter.PW_Kind__c != KIND_MANUAL &&
            adapter.DeveloperName != chosen &&
            String.isBlank(adapter.NamespacePrefix);
    }

    private static Metadata.CustomMetadata turnedOff(PW_Provider_Adapter__mdt adapter) {
        return customMetadata(
            adapter.DeveloperName,
            adapter.MasterLabel,
            new Map<String, Object>{
                'PW_Slot__c' => adapter.PW_Slot__c,
                'PW_Adapter_Name__c' => adapter.PW_Adapter_Name__c,
                'PW_Kind__c' => adapter.PW_Kind__c,
                'PW_Handler_Class__c' => adapter.PW_Handler_Class__c,
                'PW_Give_Url__c' => adapter.PW_Give_Url__c,
                'PW_Description__c' => adapter.PW_Description__c,
                'PW_Active__c' => false
            }
        );
    }

    private static Metadata.CustomMetadata customMetadata(String name, String label, Map<String, Object> values) {
        Metadata.CustomMetadata record = new Metadata.CustomMetadata();
        record.fullName = ADAPTER_TYPE + name;
        record.label = label.left(40);
        for (String fieldName : values.keySet()) {
            Metadata.CustomMetadataValue value = new Metadata.CustomMetadataValue();
            value.field = fieldName;
            value.value = values.get(fieldName);
            record.values.add(value);
        }
        return record;
    }

    /**
     * Starts a metadata deployment.
     */
    public interface Deployer {
        /**
         * Queues the deployment.
         * @param container the metadata to deploy
         * @return the deployment Id
         */
        String enqueue(Metadata.DeployContainer container);
    }

    /**
     * Deploys through the Apex Metadata API and logs a failed deployment to PW_ErrorLog.
     */
    public class MetadataDeployer implements Deployer, Metadata.DeployCallback {
        /**
         * Queues the deployment, with this class as its callback.
         * @param container the metadata to deploy
         * @return the deployment Id
         */
        public String enqueue(Metadata.DeployContainer container) {
            return Metadata.Operations.enqueueDeployment(container, this);
        }

        /**
         * Logs a deployment that did not succeed, so an admin can see why a slot did not change.
         * @param result the deployment result
         * @param context the callback context
         */
        public void handleResult(Metadata.DeployResult result, Metadata.DeployCallbackContext context) {
            if (result?.status != Metadata.DeployStatus.SUCCEEDED) {
                PW_ErrorLog.log(
                    'PW_ProviderSlotsSlotsSystem',
                    'Provider adapter deployment ' +
                        result?.id +
                        ' ended ' +
                        result?.status +
                        ': ' +
                        result?.errorMessage,
                    PW_ErrorLog.SEVERITY_ERROR
                );
            }
        }
    }
}
