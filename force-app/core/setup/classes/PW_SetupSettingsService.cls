/**
 * The Settings part of the Setup service: Portwood Settings, the switches that turn each part of
 * Portwood on or off, the website sign-up snippet, and the portal's branding.
 *
 * Settings are custom metadata, so a change is a short background deployment of the Default
 * record. Settings and switches are named by setting key and feature key (score/model/README.md).
 * Staff reads run in user mode through PW_SetupSettingsSelector; the public branding read and the
 * admin check go through PW_SetupSettingsSystem.
 */
public with sharing class PW_SetupSettingsService implements PW_ISetupSettingsService {
    /** Label key for a setting key or feature key Portwood does not know. */
    public static final String LABEL_UNKNOWN_SETTING = 'PW_Error_Set_Unknown_Setting';
    /** Label key for a value that does not fit its setting. */
    public static final String LABEL_BAD_VALUE = 'PW_Error_Set_Bad_Value';
    /** Label key for a change made by someone who is not a Portwood admin. */
    public static final String LABEL_NOT_ADMIN = 'PW_Error_Set_Not_Admin';
    /** Label key for the embed snippet before the portal site exists. */
    public static final String LABEL_SITE_MISSING = 'PW_Error_Set_Site_Missing';
    /** Label key for too many changes in one call. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    /** Custom permission that PW_Admin holds; checking it costs no query. */
    public static final String MANAGE_SETUP = 'PW_Manage_Setup';

    /** Embed kinds. */
    public static final String EMBED_FRAME = 'Frame';
    public static final String EMBED_SCRIPT = 'Script';

    @TestVisible
    private static final Integer MAX_CHANGES = 50;
    @TestVisible
    private static final Integer MAX_TOGGLES = 20;
    /** Feature key to its switch on Portwood Settings, in the order the Console menu lists them. */
    @TestVisible
    private static final Map<String, String> FEATURE_FIELDS = new Map<String, String>{
        'chapters' => 'PW_Chapters_Enabled__c',
        'events' => 'PW_Events_Enabled__c',
        'screening' => 'PW_Screening_Enabled__c',
        'training' => 'PW_Training_Enabled__c',
        'stipends' => 'PW_Stipends_Enabled__c',
        'kiosk' => 'PW_Kiosk_Enabled__c',
        'leaderboard' => 'PW_Leaderboard_Enabled__c',
        'waitlist' => 'PW_Waitlist_Enabled__c',
        'autoFill' => 'PW_Auto_Fill_Enabled__c'
    };
    private static final String DEFAULT_BRAND_COLOR = '#1B5FAA';
    private static final Pattern HEX_COLOR = Pattern.compile('#[0-9A-Fa-f]{6}');
    private static final Pattern EMAIL = Pattern.compile('[^@\\s]+@[^@\\s]+\\.[^@\\s]+');
    private static final Double MIN_CONTRAST = 4.5;
    private static final String SHIFTS_PAGE = '/#/shifts';
    private static final String EMBED_SCRIPT_PATH = '/portwood-embed.js';
    private static final String OPEN_SHIFTS_PATH = '/services/apexrest/portwood/v1/shift-generation/listOpenShifts';
    private static final Map<String, List<Decimal>> RANGES = new Map<String, List<Decimal>>{
        'PW_Quiet_Hours_Start__c' => new List<Decimal>{ 0, 23 },
        'PW_Quiet_Hours_End__c' => new List<Decimal>{ 0, 23 },
        'PW_Fiscal_Year_Start_Month__c' => new List<Decimal>{ 1, 12 },
        'PW_Reliable_Percent__c' => new List<Decimal>{ 0, 100 },
        'PW_At_Risk_Percent__c' => new List<Decimal>{ 0, 100 }
    };
    private static final String TIME_ZONE_FIELD = 'PW_Default_Time_Zone__c';
    private static final Pattern ANY_TEXT = Pattern.compile('(?s).*');
    private static final Map<String, Pattern> TEXT_SHAPES = new Map<String, Pattern>{
        'PW_Brand_Color__c' => HEX_COLOR
    };
    private static final Map<String, Boolean> BOOLEANS = new Map<String, Boolean>{ 'true' => true, 'false' => false };
    private static final Set<Schema.DisplayType> CHOICE_TYPES = new Set<Schema.DisplayType>{
        Schema.DisplayType.BOOLEAN,
        Schema.DisplayType.PICKLIST
    };
    private static final Set<String> EMBED_KINDS = new Set<String>{ EMBED_FRAME, EMBED_SCRIPT };

    /** Starts the background deployment; tests swap in a double, since tests cannot deploy. */
    @TestVisible
    private static Deployer deployer = new MetadataDeployer();

    private final PW_SetupSettingsSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_SetupSettingsService() {
        this.selector = new PW_SetupSettingsSelector();
    }

    /**
     * Portwood Settings and feature switches.
     * @return every setting, by name and by setting key
     */
    public PW_SettingsViewDto getSettings() {
        Map<String, Schema.DescribeFieldResult> fields = new SettingKeys().all();
        return new ViewBuilder().build(readSettings(fields), fields);
    }

    /**
     * Changes settings. Every change is checked first; one that does not fit stops them all, and
     * nothing deploys.
     * @param changes the settings to change, by setting key
     * @return the background deployment
     */
    public PW_SettingsSaveResultDto saveSettings(List<PW_SettingChangeDto> changes) {
        requireAdmin();
        requireCount(changes == null ? 0 : changes.size(), MAX_CHANGES);
        return deploy(new SettingParser().valuesFor(changes, new SettingKeys().all()));
    }

    /**
     * Whether a settings save is still Saving, Saved, or Failed. The deployment's callback logs one
     * entry whose Context ID is the deployment Id; no entry yet means it is still saving.
     * @param jobId the deploymentId saveSettings answered
     * @return the state, with PW_Error_Set_Save_Failed when it failed
     */
    public PW_SettingsSaveStatusDto getSettingsSaveStatus(String jobId) {
        requireAdmin();
        Set<String> deploymentIds = PW_SetupSettingsSaveLog.deploymentIds(jobId);
        return PW_SetupSettingsSaveLog.statusOf(PW_SetupSettingsSystem.saveLogFor(deploymentIds));
    }

    /**
     * Switches parts of Portwood on or off. The last toggle for a feature key wins.
     * @param toggles the parts to switch, by feature key
     * @return the background deployment
     */
    public PW_SettingsSaveResultDto setFeatures(List<PW_FeatureToggleDto> toggles) {
        requireAdmin();
        requireCount(toggles == null ? 0 : toggles.size(), MAX_TOGGLES);
        return deploy(new SettingParser().valuesFor(toggles));
    }

    /**
     * Writes the website sign-up snippet. It names only the org's own portal site and loads
     * nothing from anywhere else.
     * @param kind Frame (the open-shifts page in a frame) or Script (a script from the portal site)
     * @return the HTML snippet
     */
    public String buildEmbedSnippet(String kind) {
        if (!EMBED_KINDS.contains(kind)) {
            throw refused(PW_Exception.LABEL_VALIDATION, 'Unknown embed kind: ' + kind);
        }
        String baseUrl = PW_PortalAddress.baseUrl();
        if (String.isBlank(baseUrl)) {
            throw refused(LABEL_SITE_MISSING, 'No active portal site');
        }
        String title = organizationName(PW_SetupSettingsSystem.defaultSettings());
        return new Snippets().build(kind, baseUrl.removeEnd('/'), title);
    }

    /**
     * The portal's logo, colors, and name, for anyone. Only these five fields leave Apex.
     * @return the branding
     */
    public PW_PortalBrandingDto getPortalBranding() {
        PW_Settings__mdt settings = PW_SetupSettingsSystem.defaultSettings();
        Colors colors = new Colors();
        PW_PortalBrandingDto branding = new PW_PortalBrandingDto();
        branding.organizationName = organizationName(settings);
        branding.primaryColor = colors.primaryFor(settings?.PW_Brand_Color__c);
        branding.accentColor = colors.accentFor(branding.primaryColor);
        branding.logoUrl = PW_SetupSettingsSystem.logoPath(settings?.PW_Logo_File__c);
        branding.giveEnabled = PW_SetupSettingsSystem.giveEnabled();
        return branding;
    }

    private static String organizationName(PW_Settings__mdt settings) {
        String name = settings?.PW_Org_Display_Name__c;
        return String.isBlank(name) ? UserInfo.getOrganizationName() : name;
    }

    private PW_Settings__mdt readSettings(Map<String, Schema.DescribeFieldResult> fields) {
        Set<String> fieldNames = new Set<String>();
        for (Schema.DescribeFieldResult field : fields.values()) {
            fieldNames.add(field.getName());
        }
        PW_Settings__mdt settings;
        try {
            settings = selector.selectDefault(fieldNames);
        } catch (QueryException error) {
            throw PW_Exception.notAuthorized('The user cannot read Portwood Settings: ' + error.getMessage());
        }
        if (settings == null) {
            throw PW_Exception.notAuthorized('The Default Portwood Settings record is not visible');
        }
        return settings;
    }

    private static PW_SettingsSaveResultDto deploy(Map<String, Object> values) {
        Metadata.CustomMetadata record = new Metadata.CustomMetadata();
        record.fullName = 'PW_Settings__mdt.' + PW_SetupSettingsSelector.DEFAULT_RECORD;
        record.label = PW_SetupSettingsSelector.DEFAULT_RECORD;
        for (String fieldName : values.keySet()) {
            Metadata.CustomMetadataValue value = new Metadata.CustomMetadataValue();
            value.field = fieldName;
            value.value = values.get(fieldName);
            record.values.add(value);
        }
        Metadata.DeployContainer container = new Metadata.DeployContainer();
        container.addMetadata(record);
        PW_SettingsSaveResultDto result = new PW_SettingsSaveResultDto();
        result.deploymentId = deployer.enqueue(container);
        result.pending = true;
        return result;
    }

    private static void requireAdmin() {
        if (
            !FeatureManagement.checkPermission(MANAGE_SETUP) &&
            !PW_SetupSettingsSystem.isPortwoodAdmin(UserInfo.getUserId())
        ) {
            throw PW_Exception.notAuthorized('Not a Portwood admin').withLabelKey(LABEL_NOT_ADMIN);
        }
    }

    private static void requireCount(Integer count, Integer maxCount) {
        if (count == 0) {
            throw refused(PW_Exception.LABEL_VALIDATION, 'Nothing to change');
        }
        if (count > maxCount) {
            throw refused(LABEL_TOO_MANY, count + ' changes is more than ' + maxCount);
        }
    }

    private static PW_Exception refused(String labelKey, String detail) {
        return PW_Exception.validation(labelKey, detail);
    }

    /**
     * Names every Portwood Setting by its setting key: the field API name without PW_ and __c, in
     * lower camel case.
     */
    @TestVisible
    private class SettingKeys {
        /**
         * Every Portwood Setting, in setting key order.
         * @return setting key to field describe
         */
        public Map<String, Schema.DescribeFieldResult> all() {
            List<String> keys = new List<String>();
            Map<String, Schema.DescribeFieldResult> byKey = new Map<String, Schema.DescribeFieldResult>();
            Map<String, Schema.SObjectField> tokens = PW_Settings__mdt.SObjectType.getDescribe(
                    SObjectDescribeOptions.DEFERRED
                )
                .fields.getMap();
            for (Schema.SObjectField token : tokens.values()) {
                Schema.DescribeFieldResult field = token.getDescribe();
                if (field.getName().startsWith('PW_')) {
                    String settingKey = keyFor(field.getName());
                    keys.add(settingKey);
                    byKey.put(settingKey, field);
                }
            }
            keys.sort();
            Map<String, Schema.DescribeFieldResult> ordered = new Map<String, Schema.DescribeFieldResult>();
            for (String key : keys) {
                ordered.put(key, byKey.get(key));
            }
            return ordered;
        }

        /**
         * The setting key for a field.
         * @param fieldName a PW_Settings__mdt field API name, such as PW_Cancel_Cutoff_Hours__c
         * @return the setting key, such as cancelCutoffHours
         */
        public String keyFor(String fieldName) {
            List<String> words = fieldName.removeStart('PW_').removeEnd('__c').split('_');
            String key = words[0].toLowerCase();
            for (Integer i = 1; i < words.size(); i++) {
                key += words[i].left(1).toUpperCase() + words[i].substring(1).toLowerCase();
            }
            return key;
        }
    }

    /**
     * Turns the Default record into the SettingsView the Settings screen shows.
     */
    private class ViewBuilder {
        /**
         * Builds the view.
         * @param settings the Default record
         * @param fields every setting by setting key
         * @return the view
         */
        public PW_SettingsViewDto build(PW_Settings__mdt settings, Map<String, Schema.DescribeFieldResult> fields) {
            PW_SettingsViewDto view = new PW_SettingsViewDto();
            view.identityMode = settings.PW_Identity_Mode__c;
            view.hoursApprovalMode = settings.PW_Hours_Approval_Mode__c;
            view.waitlistEnabled = settings.PW_Waitlist_Enabled__c;
            view.smallGroupThreshold = toInteger(settings.PW_Small_Group_Threshold__c);
            view.volunteerHourValue = settings.PW_Volunteer_Hour_Value__c;
            view.firstReminderHours = toInteger(settings.PW_First_Reminder_Hours__c);
            view.secondReminderHours = toInteger(settings.PW_Second_Reminder_Hours__c);
            view.lapseDays = toInteger(settings.PW_Lapse_Days__c);
            view.defaultTimeZone = settings.PW_Default_Time_Zone__c;
            view.organizationName = settings.PW_Org_Display_Name__c;
            view.features = new List<PW_FeatureToggleDto>();
            for (String featureKey : FEATURE_FIELDS.keySet()) {
                PW_FeatureToggleDto toggle = new PW_FeatureToggleDto();
                toggle.featureKey = featureKey;
                toggle.enabled = settings.get(FEATURE_FIELDS.get(featureKey)) == true;
                view.features.add(toggle);
            }
            view.values = new List<PW_SettingValueDto>();
            for (String settingKey : fields.keySet()) {
                Object value = settings.get(fields.get(settingKey).getName());
                PW_SettingValueDto entry = new PW_SettingValueDto();
                entry.settingKey = settingKey;
                entry.value = value == null ? null : String.valueOf(value);
                view.values.add(entry);
            }
            return view;
        }

        private Integer toInteger(Decimal value) {
            return value?.intValue();
        }
    }

    /**
     * Writes the website sign-up snippets.
     */
    @TestVisible
    private class Snippets {
        /**
         * Writes one snippet.
         * @param kind Frame or Script
         * @param baseUrl the portal site's address, with no trailing slash
         * @param title the frame's title for screen readers
         * @return the HTML snippet
         */
        public String build(String kind, String baseUrl, String title) {
            String base = baseUrl.escapeHtml4();
            if (kind == EMBED_FRAME) {
                return '<iframe src="' +
                    base +
                    SHIFTS_PAGE +
                    '" title="' +
                    title.escapeHtml4() +
                    '" style="width:100%;min-height:640px;border:0" loading="lazy"></iframe>';
            }
            return '<div id="portwood-shifts"></div>\n<script src="' +
                base +
                EMBED_SCRIPT_PATH +
                '" data-portwood-target="portwood-shifts" data-portwood-endpoint="' +
                base +
                OPEN_SHIFTS_PATH +
                '" defer></script>';
        }
    }

    /**
     * Brand color math for the portal: a readable darker accent.
     */
    @TestVisible
    private class Colors {
        /**
         * The brand color, or Portwood's blue when Brand Color is not a hex color.
         * @param brandColor Brand Color from Portwood Settings
         * @return a color such as #1B5FAA
         */
        public String primaryFor(String brandColor) {
            return HEX_COLOR.matcher(String.valueOf(brandColor)).matches()
                ? brandColor.toUpperCase()
                : DEFAULT_BRAND_COLOR;
        }

        /**
         * A darker shade of a color with at least 4.5 to 1 contrast on white (WCAG 2.1 AA for text).
         * @param hexColor a color such as #1B5FAA
         * @return the darker color, in the same form
         */
        public String accentFor(String hexColor) {
            List<Double> channels = new List<Double>{
                channel(hexColor, 1),
                channel(hexColor, 3),
                channel(hexColor, 5)
            };
            Double factor = 0.85;
            List<Integer> shade = scale(channels, factor);
            while (contrastOnWhite(shade) < MIN_CONTRAST && factor > 0) {
                factor -= 0.05;
                shade = scale(channels, Math.max(factor, 0));
            }
            return '#' + toHex(shade[0]) + toHex(shade[1]) + toHex(shade[2]);
        }

        /**
         * The contrast ratio of a color against white.
         * @param rgb red, green, and blue from 0 to 255
         * @return the ratio, from 1 to 21
         */
        public Double contrastOnWhite(List<Integer> rgb) {
            Double luminance = 0.2126 * linear(rgb[0]) + 0.7152 * linear(rgb[1]) + 0.0722 * linear(rgb[2]);
            return 1.05 / (luminance + 0.05);
        }

        private Double linear(Integer channel) {
            Double c = channel / 255.0;
            Double base = (c + 0.055) / 1.055;
            Double exponent = 2.4;
            return c <= 0.03928 ? c / 12.92 : Math.pow(base, exponent);
        }

        private List<Integer> scale(List<Double> channels, Double factor) {
            List<Integer> scaled = new List<Integer>();
            for (Double channel : channels) {
                scaled.add(Math.floor(channel * factor).intValue());
            }
            return scaled;
        }

        private Integer channel(String hexColor, Integer start) {
            String digits = '0123456789ABCDEF';
            String pair = hexColor.substring(start, start + 2).toUpperCase();
            return digits.indexOf(pair.left(1)) * 16 + digits.indexOf(pair.right(1));
        }

        private String toHex(Integer channel) {
            String digits = '0123456789ABCDEF';
            return digits.substring(channel / 16, channel / 16 + 1) +
                digits.substring(Math.mod(channel, 16), Math.mod(channel, 16) + 1);
        }
    }

    /**
     * Checks a setting value against its type and turns it into the value to deploy.
     */
    @TestVisible
    private class SettingParser {
        /**
         * Checks every change and turns it into the values to deploy. The last change to a setting wins.
         * @param changes the changes, by setting key
         * @param fields every setting by setting key
         * @return field API name to value
         */
        public Map<String, Object> valuesFor(
            List<PW_SettingChangeDto> changes,
            Map<String, Schema.DescribeFieldResult> fields
        ) {
            Map<String, Object> values = new Map<String, Object>();
            for (PW_SettingChangeDto change : changes) {
                Schema.DescribeFieldResult field = fields.get(change?.settingKey);
                if (field == null) {
                    throw refused(LABEL_UNKNOWN_SETTING, 'Unknown setting key: ' + change?.settingKey);
                }
                values.put(field.getName(), parseValue(field, change.value));
            }
            return values;
        }

        /**
         * Checks every toggle and turns it into the switches to deploy. The last toggle for a feature wins.
         * @param toggles the toggles, by feature key
         * @return field API name to on or off
         */
        public Map<String, Object> valuesFor(List<PW_FeatureToggleDto> toggles) {
            Map<String, Object> values = new Map<String, Object>();
            for (PW_FeatureToggleDto toggle : toggles) {
                String fieldName = FEATURE_FIELDS.get(String.valueOf(toggle?.featureKey));
                if (fieldName == null) {
                    throw refused(LABEL_UNKNOWN_SETTING, 'Unknown feature key: ' + toggle?.featureKey);
                }
                if (toggle.enabled == null) {
                    throw refused(LABEL_BAD_VALUE, 'No on or off for ' + toggle.featureKey);
                }
                values.put(fieldName, toggle.enabled);
            }
            return values;
        }

        /**
         * Checks a value against its setting's type and turns it into the value to deploy.
         * @param field the setting
         * @param raw the value as text
         * @return the typed value, or null to clear an optional setting
         */
        public Object parseValue(Schema.DescribeFieldResult field, String raw) {
            String value = raw == null ? '' : raw.trim();
            Schema.DisplayType type = field.getType();
            if (String.isBlank(value)) {
                return requireMatch(
                    field,
                    null,
                    !CHOICE_TYPES.contains(type) && field.getDefaultValueFormula() == null
                );
            }
            switch on type {
                when BOOLEAN {
                    return parseBoolean(field, value);
                }
                when DOUBLE, INTEGER, CURRENCY, PERCENT {
                    return parseNumber(field, value);
                }
                when PICKLIST {
                    return parsePicklist(field, value);
                }
                when EMAIL {
                    return requireMatch(field, value, EMAIL.matcher(value).matches());
                }
                when URL {
                    return requireMatch(field, value, PW_PortalAddress.isOrgSiteAddress(value));
                }
                when else {
                    return parseText(field, value);
                }
            }
        }

        private Boolean parseBoolean(Schema.DescribeFieldResult field, String value) {
            Boolean parsed = BOOLEANS.get(value.toLowerCase());
            requireMatch(field, value, parsed != null);
            return parsed;
        }

        private Decimal parseNumber(Schema.DescribeFieldResult field, String value) {
            Decimal amount;
            try {
                amount = Decimal.valueOf(value);
            } catch (TypeException error) {
                throw badValue(field, value);
            }
            Decimal highest = Decimal.valueOf('1' + '0'.repeat(field.getPrecision() - field.getScale())) - 1;
            List<Decimal> range = RANGES.containsKey(field.getName())
                ? RANGES.get(field.getName())
                : new List<Decimal>{ 0, highest };
            requireMatch(
                field,
                value,
                amount.scale() <= field.getScale() && amount >= range[0] && amount <= Math.min(range[1], highest)
            );
            return amount;
        }

        private String parsePicklist(Schema.DescribeFieldResult field, String value) {
            Map<String, String> allowed = new Map<String, String>();
            for (Schema.PicklistEntry entry : field.getPicklistValues()) {
                allowed.put(entry.getValue().toLowerCase(), entry.getValue());
            }
            String match = allowed.get(value.toLowerCase());
            requireMatch(field, value, match != null);
            return match;
        }

        private String parseText(Schema.DescribeFieldResult field, String value) {
            Pattern shape = TEXT_SHAPES.containsKey(field.getName()) ? TEXT_SHAPES.get(field.getName()) : ANY_TEXT;
            Boolean fits = value.length() <= field.getLength() && shape.matcher(value).matches();
            return requireMatch(
                field,
                value,
                fits && (field.getName() != TIME_ZONE_FIELD || TimeZone.getTimeZone(value).getID() == value)
            );
        }

        private String requireMatch(Schema.DescribeFieldResult field, String value, Boolean fits) {
            if (!fits) {
                throw badValue(field, value);
            }
            return value;
        }

        private PW_Exception badValue(Schema.DescribeFieldResult field, String value) {
            return refused(LABEL_BAD_VALUE, 'Value does not fit ' + field.getName() + ': ' + value);
        }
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
     * Deploys through the Apex Metadata API and logs how each deployment ended to PW_ErrorLog, with
     * the deployment Id as the Context ID, so getSettingsSaveStatus can answer.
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
         * Logs how the deployment ended: INFO when it saved, ERROR with the problem when it did not,
         * so an admin can see why a setting did not change.
         * @param result the deployment result
         * @param context the callback context
         */
        public void handleResult(Metadata.DeployResult result, Metadata.DeployCallbackContext context) {
            PW_ErrorLog.log(new List<PW_ErrorLog.Entry>{ PW_SetupSettingsSaveLog.entryFor(result) });
        }
    }
}
