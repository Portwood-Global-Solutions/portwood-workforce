/**
 * The Wizard part of the Setup service: where Set up Portwood stands, the organization profile,
 * checks that a Salesforce click worked, Portwood permission set groups, and sample data.
 *
 * Only a Portwood admin (the PW_Manage_Setup custom permission, granted through the Portwood Admin
 * group) may read or change setup; everyone else is refused with PW_Error_Set_Not_Admin. Queries go
 * through PW_SetupWizardSelector and writes run in user mode.
 */
public with sharing class PW_SetupWizardService implements PW_ISetupWizardService {
    /** The custom permission that makes someone a Portwood admin. */
    public static final String MANAGE_SETUP = 'PW_Manage_Setup';
    /** Label key for someone who is not a Portwood admin. */
    public static final String LABEL_NOT_ADMIN = 'PW_Error_Set_Not_Admin';
    /** Label key for a call with more than 200 items. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    /** Label key for a user who is inactive or cannot be found. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** Label key a passed step check answers. */
    public static final String CHECK_PASSED = 'setupWizard.check.passed';
    /** The setup steps, in the order Set up Portwood shows them. */
    public static final List<String> STEPS = new List<String>{
        'Organization',
        'SignIn',
        'Features',
        'Sender',
        'FirstProgram',
        'FirstWaiver',
        'Portal',
        'Permissions',
        'SampleData',
        'Documents'
    };
    /** The Portwood permission set groups an admin may give out. */
    public static final Set<String> GROUPS = new Set<String>{
        'PW_Admin',
        'PW_Coordinator',
        'PW_Shift_Lead',
        'PW_Event_Staff',
        'PW_Chapter_Coordinator',
        'PW_Safety_Officer'
    };
    @TestVisible
    private static final Integer MAX_ASSIGNMENTS = 200;
    private static final Set<String> SAMPLE_SIZES = new Set<String>{ 'Small', 'Medium', 'Large' };
    /** Steps that are done when a Portwood Settings value is there (null: when the record is). */
    private static final Map<String, String> SETTING_OF_STEP = new Map<String, String>{
        'Organization' => 'PW_Org_Display_Name__c',
        'SignIn' => 'PW_Identity_Mode__c',
        'Features' => null,
        'Sender' => 'PW_Sender_Email__c'
    };
    private static final Map<String, String> SETUP_URLS = new Map<String, String>{
        'Sender' => '/lightning/setup/OrgWideEmailAddresses/home',
        'Portal' => '/lightning/setup/NetworkSettings/home'
    };

    /** The class the Portwood Workforce for DocGen package adds; the Documents step looks for it. */
    @TestVisible
    private static String docGenClass = 'PW_DocumentProvider';

    private final PW_SetupWizardSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_SetupWizardService() {
        this(new PW_SetupWizardSelector());
    }

    @TestVisible
    private PW_SetupWizardService(PW_SetupWizardSelector selector) {
        this.selector = selector;
    }

    /**
     * Where Set up Portwood stands.
     * @return each step, whether it is done, and the share of steps done
     */
    public PW_SetupStatusDto getSetupStatus() {
        requireAdmin();
        PW_Settings__mdt settings = selector.defaultSettings();
        PW_SetupStatusDto status = new PW_SetupStatusDto();
        status.steps = new List<PW_SetupStepStatusDto>();
        status.identityMode = settings?.PW_Identity_Mode__c;
        Integer done = 0;
        for (String stepKey : STEPS) {
            PW_SetupStepStatusDto step = new PW_SetupStepStatusDto();
            step.stepKey = stepKey;
            step.labelKey = 'setupWizard.step.' + lowerFirst(stepKey);
            step.done = isDone(stepKey, settings, false);
            step.setupUrl = step.done ? null : SETUP_URLS.get(stepKey);
            step.checkedAt = Datetime.now();
            done += step.done ? 1 : 0;
            status.steps.add(step);
        }
        status.percentComplete = (done * 100) / STEPS.size();
        status.portalUrl = status.steps[STEPS.indexOf('Portal')].done ? PW_PortalAddress.baseUrl() : null;
        return status;
    }

    /**
     * Saves the organization, logo, sign-in mode, sender, and time zone. The logo is saved as a
     * file now; the settings go to a short background deployment, because they are custom metadata.
     * @param input the organization profile
     * @return the deployment Id, still pending
     */
    public PW_SettingsSaveResultDto saveOrgProfile(PW_OrgProfileInputDto input) {
        requireAdmin();
        PW_SetupOrgProfile profile = new PW_SetupOrgProfile(input);
        if (input.senderAddressId != null) {
            profile.setSender(selector.senderAddress(input.senderAddressId));
        }
        PW_Settings__mdt current = selector.settingsForSave();
        ContentVersion file = profile.logoFile();
        if (file != null) {
            Database.insert(file, AccessLevel.USER_MODE);
            profile.setLogoFile(file.Id);
        }
        PW_SettingsSaveResultDto result = new PW_SettingsSaveResultDto();
        result.deploymentId = profile.deploy(current, selector.settingsFieldNames());
        result.pending = true;
        return result;
    }

    /**
     * Checks that a Salesforce click (for example turning on Digital Experiences) worked.
     * @param stepKey the step to check
     * @return whether the step passed, and a label key that says so or what to fix
     */
    public PW_SetupCheckResultDto verifySetupStep(String stepKey) {
        if (stepKey == null || !STEPS.contains(stepKey)) {
            throw invalid('No setup step ' + stepKey);
        }
        PW_SetupCheckResultDto result = new PW_SetupCheckResultDto();
        result.stepKey = stepKey;
        result.passed = isDone(stepKey, selector.defaultSettings(), true);
        result.messageKey = result.passed ? CHECK_PASSED : 'setupWizard.check.' + lowerFirst(stepKey);
        return result;
    }

    /**
     * Lists active staff users, at most 200 by name, with the Portwood groups each holds.
     * @return one view per user
     */
    public List<PW_StaffUserViewDto> listStaffUsers() {
        requireAdmin();
        return new StaffList(selector).views();
    }

    /**
     * Gives users Portwood permission set groups. A user who is inactive or cannot be found fails
     * alone; the other rows still save. A user who already has the group counts as a success.
     * @param assignments the users and groups, at most 200
     * @return one result per assignment, in order, with the user's Id
     */
    public List<PW_RecordResultDto> assignPermissions(List<PW_PermissionAssignmentDto> assignments) {
        requireAdmin();
        if (assignments == null || assignments.isEmpty()) {
            return new List<PW_RecordResultDto>();
        }
        if (assignments.size() > MAX_ASSIGNMENTS) {
            throw PW_Exception.validation(LABEL_TOO_MANY, assignments.size() + ' assignments');
        }
        Grants grants = new Grants(assignments);
        grants.load(selector);
        List<PW_RecordResultDto> results = grants.save(assignments);
        if (!grants.newHolders.isEmpty()) {
            System.enqueueJob(new SharingRecalc(grants.newHolders));
        }
        return results;
    }

    /**
     * Loads realistic sample programs, shifts, volunteers, and hours: queues PW_SampleDataJob with
     * the size's counts from PW_SampleDataPlanner. The job inserts the records in steps in the
     * background. A load while another is still running is refused, so two loads never mix.
     * @param size Small, Medium, or Large
     * @return the number of records the job will load
     */
    public Integer loadSampleData(String size) {
        requireAdmin();
        if (size == null || !SAMPLE_SIZES.contains(size)) {
            throw invalid('No sample size ' + size);
        }
        if (PW_SampleDataJob.isRunning()) {
            throw invalid('A sample data load is still running');
        }
        PW_SampleDataPlanReader.Plan plan = PW_SampleDataPlanReader.read();
        Map<String, Integer> counts = PW_SampleDataPlanner.countsFor(plan, size);
        System.enqueueJob(new PW_SampleDataJob(String.valueOf(Datetime.now().getTime()), counts));
        return PW_SampleDataPlanner.totalOf(plan, counts);
    }

    /**
     * Says why a permission set group assignment did not save.
     * @param code the save error's status code
     * @param message the save error's message, for the log
     * @return PW_Error_Not_Authorized for missing access, else PW_Error_Unexpected (logged)
     */
    @TestVisible
    private static String errorKeyOf(StatusCode code, String message) {
        if (
            code == StatusCode.INSUFFICIENT_ACCESS_OR_READONLY ||
            code == StatusCode.INSUFFICIENT_ACCESS_ON_CROSS_REFERENCE_ENTITY
        ) {
            return PW_Exception.LABEL_NOT_AUTHORIZED;
        }
        PW_ErrorLog.log('PW_SetupWizardService.assignPermissions', code + ': ' + message, PW_ErrorLog.SEVERITY_ERROR);
        return PW_Exception.LABEL_UNEXPECTED;
    }

    /**
     * Says whether a step is done. For the status page the Sender step looks only at Portwood
     * Settings, which keeps that page within its query budget; a check also finds the address.
     * @param stepKey the step
     * @param settings Portwood Settings, or null
     * @param confirm true for a step check
     * @return true when the step is done
     */
    private Boolean isDone(String stepKey, PW_Settings__mdt settings, Boolean confirm) {
        if (SETTING_OF_STEP.containsKey(stepKey)) {
            String field = SETTING_OF_STEP.get(stepKey);
            Boolean saved = settings != null && (field == null || String.isNotBlank((String) settings.get(field)));
            return saved && (!confirm || stepKey != 'Sender' || selector.hasSenderAddress(settings.PW_Sender_Email__c));
        }
        switch on stepKey {
            when 'FirstProgram' {
                return selector.hasActiveProgram();
            }
            when 'FirstWaiver' {
                return selector.hasActiveWaiver();
            }
            when 'Portal' {
                return selector.hasPortalSite();
            }
            when 'Permissions' {
                Set<String> staffGroups = new Set<String>(GROUPS);
                staffGroups.remove('PW_Admin');
                return selector.hasGroupAssignment(staffGroups);
            }
            when 'SampleData' {
                return selector.hasSampleData();
            }
            when else {
                return Type.forName(docGenClass) != null;
            }
        }
    }

    private static void requireAdmin() {
        if (!FeatureManagement.checkPermission(MANAGE_SETUP)) {
            throw PW_Exception.notAuthorized('Missing ' + MANAGE_SETUP).withLabelKey(LABEL_NOT_ADMIN);
        }
    }

    private static String lowerFirst(String value) {
        return value.left(1).toLowerCase() + value.substring(1);
    }

    private static PW_Exception invalid(String detail) {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
    }

    /**
     * One assignPermissions call: the users and groups it names, which are real, and which pairs
     * are already held.
     */
    private inherited sharing class Grants {
        private final Set<Id> userIds = new Set<Id>();
        private final Set<String> groupNames = new Set<String>();
        private Set<Id> activeUsers = new Set<Id>();
        private final Map<String, Id> groupIds = new Map<String, Id>();
        private final Set<String> held = new Set<String>();
        /** Users who got a group in this call, so chapter sharing can catch up. */
        private final Set<Id> newHolders = new Set<Id>();

        /**
         * Reads the users and groups. Throws PW_Error_Validation for a group outside the Portwood
         * groups, before anything is read.
         * @param assignments the users and groups
         */
        Grants(List<PW_PermissionAssignmentDto> assignments) {
            for (PW_PermissionAssignmentDto item : assignments) {
                if (item == null || !GROUPS.contains(item.groupName)) {
                    throw invalid('Not a Portwood group: ' + item?.groupName);
                }
                userIds.add(item.userId);
                groupNames.add(item.groupName);
            }
            userIds.remove(null);
        }

        /**
         * Finds the active staff users, the groups, and the pairs already held: three queries.
         * @param selector the queries
         */
        void load(PW_SetupWizardSelector selector) {
            activeUsers = new Map<Id, User>(selector.activeStaffUsers(userIds)).keySet();
            for (PermissionSetGroup found : selector.groupsByName(groupNames)) {
                groupIds.put(found.DeveloperName, found.Id);
            }
            for (
                PermissionSetAssignment existing : selector.groupAssignments(
                    activeUsers,
                    new Set<Id>(groupIds.values())
                )
            ) {
                held.add(existing.AssigneeId + ':' + existing.PermissionSetGroupId);
            }
        }

        /**
         * Saves the pairs not held yet in one insert, and answers one result per assignment.
         * @param assignments the users and groups, in order
         * @return the results, in order
         */
        List<PW_RecordResultDto> save(List<PW_PermissionAssignmentDto> assignments) {
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            List<PermissionSetAssignment> toInsert = new List<PermissionSetAssignment>();
            List<PW_RecordResultDto> inserted = new List<PW_RecordResultDto>();
            for (PW_PermissionAssignmentDto item : assignments) {
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.recordId = item.userId;
                Id groupId = groupIds.get(item.groupName);
                result.success = activeUsers.contains(item.userId) && groupId != null;
                result.errorKey = result.success ? null : LABEL_NOT_FOUND;
                if (result.success && held.add(item.userId + ':' + groupId)) {
                    toInsert.add(new PermissionSetAssignment(AssigneeId = item.userId, PermissionSetGroupId = groupId));
                    inserted.add(result);
                }
                results.add(result);
            }
            List<Database.SaveResult> saved = Database.insert(toInsert, false, AccessLevel.USER_MODE);
            for (Integer i = 0; i < saved.size(); i++) {
                if (!saved[i].isSuccess()) {
                    Database.Error error = saved[i].getErrors()[0];
                    inserted[i].success = false;
                    inserted[i].errorKey = errorKeyOf(error.getStatusCode(), error.getMessage());
                } else {
                    newHolders.add(inserted[i].recordId);
                }
            }
            return results;
        }
    }

    /**
     * Recalculates chapter sharing for the chapters new group holders coordinate, so they can work
     * right away instead of after the nightly run. Queued, because it changes sharing records,
     * which cannot be saved in the same transaction as a permission set assignment. Until the
     * Chapters sharing service (CHP-005) is built, its Not Implemented answer is ignored.
     */
    /**
     * The staff users the Your team step offers, each with the Portwood groups they hold.
     */
    private inherited sharing class StaffList {
        private final PW_SetupWizardSelector selector;

        StaffList(PW_SetupWizardSelector selector) {
            this.selector = selector;
        }

        List<PW_StaffUserViewDto> views() {
            Map<Id, PW_StaffUserViewDto> byUser = new Map<Id, PW_StaffUserViewDto>();
            for (User staff : selector.staffUsers()) {
                PW_StaffUserViewDto view = new PW_StaffUserViewDto();
                view.userId = staff.Id;
                view.name = staff.Name;
                view.email = staff.Email;
                view.groups = new List<String>();
                byUser.put(staff.Id, view);
            }
            for (PermissionSetAssignment held : selector.groupsHeldBy(byUser.keySet(), GROUPS)) {
                byUser.get(held.AssigneeId).groups.add(held.PermissionSetGroup.DeveloperName);
            }
            return byUser.values();
        }
    }

    @TestVisible
    private inherited sharing class SharingRecalc implements Queueable {
        private final Set<Id> userIds;

        @TestVisible
        SharingRecalc(Set<Id> userIds) {
            this.userIds = userIds;
        }

        /**
         * Finds the chapters and asks the Chapters service to recalculate their sharing.
         * @param context the job context
         */
        public void execute(QueueableContext context) {
            System.attachFinalizer(new PW_JobFinalizer('PW_SetupWizardService.SharingRecalc'));
            List<Id> chapterIds = new PW_SetupWizardSelector().chaptersCoordinatedBy(userIds);
            try {
                PW_ChaptersServices.sharing().recalculateSharing(chapterIds);
            } catch (PW_Exception notBuilt) {
                if (notBuilt.getLabelKey() != PW_ContractSupport.LABEL_NOT_IMPLEMENTED) {
                    throw notBuilt;
                }
            }
        }
    }
}
