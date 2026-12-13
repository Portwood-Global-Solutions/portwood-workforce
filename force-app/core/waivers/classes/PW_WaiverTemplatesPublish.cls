/**
 * Publishing one waiver version for PW_WaiverTemplatesService.activateTemplate: the version goes
 * Active with its Text Hash (stamped by PW_WaiverTemplatesSystem, as the field is system-managed), the live version retires (its signatures keep pointing at it), and the
 * waiver's Waiver requirement moves to the new version. When the draft saved picks in Picked
 * Programs and Roles, the requirement's Role Requirements become every current role of each picked
 * program plus each picked role. Writes in user mode.
 */
public inherited sharing class PW_WaiverTemplatesPublish {
    private static final String ACTIVE = 'Active';
    private static final String RETIRED = 'Retired';
    private static final String WAIVER = 'Waiver';

    private final PW_WaiverTemplatesSelector selector;
    private final PW_Waiver_Template__c template;

    /**
     * Prepares to publish a version.
     * @param selector the Templates queries
     * @param template the version, with its series, text, and picks
     */
    public PW_WaiverTemplatesPublish(PW_WaiverTemplatesSelector selector, PW_Waiver_Template__c template) {
        this.selector = selector;
        this.template = template;
    }

    /**
     * Publishes the version. At most 4 SOQL (with the caller's 1) and 4 DML.
     * @return the roles the published version is required for
     */
    public List<Id> publish() {
        requireAccess();
        template.PW_Status__c = ACTIVE;
        template.PW_Activated_On__c = Datetime.now();
        template.PW_Body_Digest__c = PW_Digest.sha256Hex(template.PW_Body__c);
        List<PW_Waiver_Template__c> changed = new List<PW_Waiver_Template__c>{
            new PW_Waiver_Template__c(
                Id = template.Id,
                PW_Status__c = ACTIVE,
                PW_Activated_On__c = template.PW_Activated_On__c,
                PW_Body_Digest__c = template.PW_Body_Digest__c
            )
        };
        for (PW_Waiver_Template__c version : selector.selectSeries(template.PW_Series__c)) {
            if (version.Id != template.Id && version.PW_Status__c == ACTIVE) {
                changed.add(new PW_Waiver_Template__c(Id = version.Id, PW_Status__c = RETIRED));
            }
        }
        PW_WaiverTemplatesSystem.saveActivation(changed);
        List<PW_Requirement__c> requirements = selector.selectWaiverRequirements(template.PW_Series__c);
        List<PW_Requirement__c> moved = new List<PW_Requirement__c>();
        for (PW_Requirement__c requirement : requirements) {
            moved.add(new PW_Requirement__c(Id = requirement.Id, PW_Waiver_Template__c = template.Id));
        }
        if (moved.isEmpty()) {
            moved.add(
                new PW_Requirement__c(
                    PW_Requirement_Type__c = WAIVER,
                    PW_Waiver_Template__c = template.Id,
                    PW_Qualification_Name__c = template.Name.left(80)
                )
            );
        }
        Database.upsert(moved, true, AccessLevel.USER_MODE);
        Set<Id> picked = pickedRoles();
        Set<Id> current = rolesOf(requirements);
        if (picked == null) {
            return new List<Id>(current);
        }
        syncRoles(moved[0].Id, requirements.isEmpty() ? null : requirements[0], picked);
        return new List<Id>(picked);
    }

    private void requireAccess() {
        Boolean allowed =
            Schema.SObjectType.PW_Waiver_Template__c.isUpdateable() &&
            Schema.SObjectType.PW_Waiver_Template__c.fields.PW_Status__c.isUpdateable() &&
            Schema.SObjectType.PW_Requirement__c.isCreateable() &&
            Schema.SObjectType.PW_Requirement__c.isUpdateable() &&
            Schema.SObjectType.PW_Role_Requirement__c.isCreateable() &&
            Schema.SObjectType.PW_Role_Requirement__c.isDeletable();
        if (!allowed) {
            throw PW_Exception.notAuthorized('The user may not publish waivers');
        }
    }

    // The picked roles and the current roles of the picked programs, or null when nothing was picked.
    private Set<Id> pickedRoles() {
        if (String.isBlank(template.PW_Scope_Json__c)) {
            return null;
        }
        Map<String, Object> scope = (Map<String, Object>) JSON.deserializeUntyped(template.PW_Scope_Json__c);
        Set<Id> roleIds = idsAt(scope, 'roleIds');
        Set<Id> programIds = idsAt(scope, 'programIds');
        if (!programIds.isEmpty()) {
            roleIds.addAll(new Map<Id, PW_Role__c>(selector.selectCurrentRoles(programIds)).keySet());
        }
        return roleIds;
    }

    // Makes the requirement's Role Requirements exactly the picked roles.
    private void syncRoles(Id requirementId, PW_Requirement__c old, Set<Id> picked) {
        List<PW_Role_Requirement__c> dropped = new List<PW_Role_Requirement__c>();
        Set<Id> missing = new Set<Id>(picked);
        List<PW_Role_Requirement__c> links = old == null
            ? new List<PW_Role_Requirement__c>()
            : old.PW_Role_Requirements__r;
        for (PW_Role_Requirement__c link : links) {
            if (!missing.remove(link.PW_Role__c)) {
                dropped.add(link);
            }
        }
        if (!dropped.isEmpty()) {
            Database.delete(dropped, AccessLevel.USER_MODE);
        }
        List<PW_Role_Requirement__c> added = new List<PW_Role_Requirement__c>();
        for (Id roleId : missing) {
            added.add(new PW_Role_Requirement__c(PW_Requirement__c = requirementId, PW_Role__c = roleId));
        }
        if (!added.isEmpty()) {
            Database.insert(added, AccessLevel.USER_MODE);
        }
    }

    private static Set<Id> rolesOf(List<PW_Requirement__c> requirements) {
        Set<Id> roleIds = new Set<Id>();
        for (PW_Requirement__c requirement : requirements) {
            for (PW_Role_Requirement__c link : requirement.PW_Role_Requirements__r) {
                roleIds.add(link.PW_Role__c);
            }
        }
        return roleIds;
    }

    private static Set<Id> idsAt(Map<String, Object> scope, String key) {
        Set<Id> ids = new Set<Id>();
        Object value = scope.get(key);
        if (value instanceof List<Object>) {
            for (Object each : (List<Object>) value) {
                ids.add(Id.valueOf(String.valueOf(each)));
            }
        }
        return ids;
    }
}
