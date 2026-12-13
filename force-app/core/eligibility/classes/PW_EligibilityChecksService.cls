/**
 * Eligibility checks (`score/contracts/eligibility.yaml`, part Checks): whether each person may take
 * each shift, or serve in each role, and every reason when not.
 *
 * The checks are the active Eligibility Check records (`PW_Eligibility_Check__mdt`), run from low
 * Order to high, each an Apex class that implements `PW_IEligibilityCheck`. After them come the
 * shift's own reasons: ShiftClosed (blocking) and CapacityFull (not blocking, since the person can
 * still join the waitlist). Role clearance skips the shift's reasons and the overlap check.
 *
 * Staff and system callers read in user mode through `PW_EligibilityChecksSelector`. The portal's
 * `checkMyEligibility` reads through `PW_EligibilityChecksSystem` for the signed-in person only,
 * and answers a shift that person may not see as an unknown shift. Nothing is written.
 */
public with sharing class PW_EligibilityChecksService implements PW_IEligibilityChecksService {
    /** The most people one call may check. */
    public static final Integer MAX_PEOPLE = 200;
    /** The most shifts or roles one call may check. */
    public static final Integer MAX_SHIFTS = 50;

    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String LABEL_UNKNOWN_SHIFT = 'PW_Error_Elg_Unknown_Shift';
    private static final String LABEL_RULE_FAILED = 'PW_Error_Elg_Rule_Failed';

    /** Eligibility Check records to use instead of the org's, for tests. */
    @TestVisible
    private static List<PW_Eligibility_Check__mdt> checksOverride;

    /**
     * Checks whether each person may take each shift.
     * @param contactIds the people, at most 200
     * @param shiftIds the shifts, at most 50
     * @return one result per person and shift, person by person
     */
    public List<PW_EligibilityResultDto> checkEligibility(List<Id> contactIds, List<Id> shiftIds) {
        List<Id> people = validIds(contactIds, Contact.SObjectType, MAX_PEOPLE);
        List<Id> shifts = validIds(shiftIds, PW_Shift__c.SObjectType, MAX_SHIFTS);
        PW_EligibilityChecksSelector selector = new PW_EligibilityChecksSelector();
        return checkShifts(selector, people, readShifts(selector, shifts));
    }

    /**
     * Checks whether each person is cleared for each role: screening, training, and checks, but not
     * dates, overlaps, or capacity.
     * @param contactIds the people, at most 200
     * @param roleIds the roles, at most 50
     * @return one result per person and role, person by person
     */
    public List<PW_EligibilityResultDto> checkRoleClearance(List<Id> contactIds, List<Id> roleIds) {
        List<Id> people = validIds(contactIds, Contact.SObjectType, MAX_PEOPLE);
        List<Id> roleList = validIds(roleIds, PW_Role__c.SObjectType, MAX_SHIFTS);
        PW_EligibilityChecksSelector selector = new PW_EligibilityChecksSelector();
        Map<Id, SObject> found = new Map<Id, SObject>(
            selector.read(PW_EligibilityChecksSelector.Query.ROLES, new Map<String, Object>{ 'roleIds' => roleList })
        );
        List<PW_Role__c> roles = new List<PW_Role__c>();
        for (Id roleId : roleList) {
            if (!found.containsKey(roleId)) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Role not found: ' + roleId);
            }
            roles.add((PW_Role__c) found.get(roleId));
        }
        PW_EligibilityFacts facts = new PW_EligibilityFacts();
        facts.addRoleTargets(people, roles);
        return run(facts, selector, new Set<String>{ 'PW_OverlapEligibilityCheck' });
    }

    /**
     * Tells the signed-in person which of these shifts they can take, and what to do about the rest.
     * @param identity the person the portal session resolved to
     * @param shiftIds the shifts, at most 50
     * @return one result per shift, all about the signed-in person
     */
    public List<PW_EligibilityResultDto> checkMyEligibility(PW_Identity identity, List<Id> shiftIds) {
        if (identity?.contactId == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('No signed-in person');
        }
        return checkForContact(new PW_EligibilityChecksSystem(), identity.contactId, shiftIds);
    }

    /**
     * Checks one already-resolved person against shifts they may see, through the reader given.
     * `PW_EligibilityChecksSystem.checkForContact` passes its system-mode reader for portal callers
     * that have resolved the person through `PW_IdentityResolver` (such as claiming a shift).
     * @param reader how to read (system mode for the portal)
     * @param contactId the resolved person
     * @param shiftIds the shifts, at most 50
     * @return one result per shift, all about that person
     */
    public static List<PW_EligibilityResultDto> checkForContact(
        PW_EligibilityChecksSystem reader,
        Id contactId,
        List<Id> shiftIds
    ) {
        List<Id> shifts = validIds(shiftIds, PW_Shift__c.SObjectType, MAX_SHIFTS);
        List<PW_Shift__c> found = readShifts(reader, shifts);
        if (!reader.canSeeAll(contactId, found)) {
            throw new PW_Exception('A shift is not open to this person').withLabelKey(LABEL_UNKNOWN_SHIFT);
        }
        return checkShifts(reader, new List<Id>{ contactId }, found);
    }

    private static List<PW_EligibilityResultDto> checkShifts(
        PW_EligibilityChecksSelector.Reader reader,
        List<Id> people,
        List<PW_Shift__c> shifts
    ) {
        PW_EligibilityFacts facts = new PW_EligibilityFacts();
        facts.addShiftTargets(people, shifts);
        List<PW_EligibilityResultDto> results = run(facts, reader, new Set<String>());
        facts.addShiftReasons();
        return results;
    }

    private static List<PW_Shift__c> readShifts(PW_EligibilityChecksSelector.Reader reader, List<Id> shiftIds) {
        Map<Id, SObject> byId = new Map<Id, SObject>(
            reader.read(PW_EligibilityChecksSelector.Query.SHIFTS, new Map<String, Object>{ 'shiftIds' => shiftIds })
        );
        List<PW_Shift__c> ordered = new List<PW_Shift__c>();
        for (Id shiftId : shiftIds) {
            if (!byId.containsKey(shiftId)) {
                throw new PW_Exception('Shift not found: ' + shiftId).withLabelKey(LABEL_UNKNOWN_SHIFT);
            }
            ordered.add((PW_Shift__c) byId.get(shiftId));
        }
        return ordered;
    }

    private static List<PW_EligibilityResultDto> run(
        PW_EligibilityFacts facts,
        PW_EligibilityChecksSelector.Reader reader,
        Set<String> skipped
    ) {
        List<PW_Eligibility_Check__mdt> checks = activeChecks(skipped);
        Set<String> classNames = new Set<String>();
        for (PW_Eligibility_Check__mdt check : checks) {
            classNames.add(check.PW_Check_Class__c);
        }
        PW_EligibilityChecksSelector.load(facts, reader, classNames);
        for (PW_Eligibility_Check__mdt check : checks) {
            facts.checkBlocks = check.PW_Blocking__c;
            facts.appliesTo = check.PW_Applies_To__c;
            apply(check.PW_Check_Class__c, facts);
        }
        facts.appliesTo = PW_EligibilityFacts.APPLIES_TO_ALL;
        List<PW_EligibilityResultDto> results = new List<PW_EligibilityResultDto>();
        for (PW_EligibilityFacts.Target target : facts.targets) {
            results.add(target.result);
        }
        return results;
    }

    private static void apply(String className, PW_EligibilityFacts facts) {
        try {
            ((PW_IEligibilityCheck) Type.forName(className).newInstance()).apply(facts);
        } catch (Exception error) {
            PW_ErrorLog.log('PW_EligibilityChecksService ' + className, error);
            throw new PW_Exception('Eligibility check failed: ' + className).withLabelKey(LABEL_RULE_FAILED);
        }
    }

    // The active checks, from low Order to high; ties go by name, so the order never changes.
    private static List<PW_Eligibility_Check__mdt> activeChecks(Set<String> skipped) {
        Map<String, PW_Eligibility_Check__mdt> bySortKey = new Map<String, PW_Eligibility_Check__mdt>();
        List<PW_Eligibility_Check__mdt> configured = checksOverride ?? PW_Eligibility_Check__mdt.getAll().values();
        for (PW_Eligibility_Check__mdt check : configured) {
            if (
                check.PW_Active__c &&
                String.isNotBlank(check.PW_Check_Class__c) &&
                !skipped.contains(check.PW_Check_Class__c)
            ) {
                Integer order = (check.PW_Order__c ?? 0).intValue() + 1000000;
                bySortKey.put(String.valueOf(order).leftPad(10, '0') + check.DeveloperName, check);
            }
        }
        List<String> sortKeys = new List<String>(bySortKey.keySet());
        sortKeys.sort();
        List<PW_Eligibility_Check__mdt> checks = new List<PW_Eligibility_Check__mdt>();
        for (String sortKey : sortKeys) {
            checks.add(bySortKey.get(sortKey));
        }
        return checks;
    }

    private static List<Id> validIds(List<Id> ids, Schema.SObjectType expected, Integer maxCount) {
        Set<Schema.SObjectType> kinds = new Set<Schema.SObjectType>();
        List<Id> ordered = new List<Id>();
        Set<Id> seen = new Set<Id>();
        List<Id> given = ids ?? new List<Id>();
        for (Id value : given) {
            kinds.add(value?.getSObjectType());
            if (seen.add(value)) {
                ordered.add(value);
            }
        }
        if (kinds.size() != 1 || !kinds.contains(expected)) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'No Ids, a blank Id, or an Id of the wrong kind'
            );
        }
        if (ordered.size() > maxCount) {
            throw new PW_Exception('Too many Ids: ' + ordered.size()).withLabelKey(LABEL_TOO_MANY);
        }
        return ordered;
    }
}
