/**
 * Everything one eligibility call loaded, shared by every check (`PW_IEligibilityCheck`): the
 * people, the shifts or roles, each role's active requirements, and each person's waivers,
 * credentials, skills, background checks, screenings, and other bookings.
 * `PW_EligibilityChecksSelector.load` fills it before any check runs, so checks never query.
 *
 * Each target is one person against one shift (or role). A check calls `refuse` to add a reason
 * to a target; a reason blocks when both its Eligibility Check and its Requirement are blocking.
 */
public inherited sharing class PW_EligibilityFacts {
    /** Applies To of a check that runs for every worker type. */
    public static final String APPLIES_TO_ALL = 'All';

    private static final List<PW_Requirement__c> NO_REQUIREMENTS = new List<PW_Requirement__c>();
    private static final Set<String> CLOSED_STATUSES = new Set<String>{ 'Cancelled', 'Completed' };
    private static final String STATUS_FULL = 'Full';
    private static final List<SObject> NO_ROWS = new List<SObject>();
    private static final Map<String, String> ACTION_BY_CODE = new Map<String, String>{
        'MissingWaiver' => 'elg.action.signWaiver',
        'ExpiredWaiver' => 'elg.action.signWaiver',
        'GuardianRequired' => 'elg.action.askGuardian',
        'MissingTraining' => 'elg.action.takeCourse',
        'ExpiredCredential' => 'elg.action.renewCredential',
        'MissingSkill' => 'elg.action.addSkill',
        'BackgroundCheckNotClear' => 'elg.action.askCoordinator',
        'ScreeningIncomplete' => 'elg.action.askCoordinator',
        'DoNotPlace' => 'elg.action.askCoordinator',
        'BelowMinimumAge' => 'elg.action.pickAnotherShift',
        'Overlap' => 'elg.action.pickAnotherShift',
        'ShiftClosed' => 'elg.action.pickAnotherShift',
        'CapacityFull' => 'elg.action.joinWaitlist',
        'CustomRule' => 'elg.action.askCoordinator'
    };
    private static final Map<String, String> PORTAL_PAGE_BY_CODE = new Map<String, String>{
        'MissingWaiver' => '#/requirements',
        'ExpiredWaiver' => '#/requirements',
        'GuardianRequired' => '#/requirements',
        'MissingTraining' => '#/requirements',
        'ExpiredCredential' => '#/requirements',
        'MissingSkill' => '#/skills',
        'Overlap' => '#/schedule',
        'ShiftClosed' => '#/shifts',
        'CapacityFull' => '#/shifts',
        'BelowMinimumAge' => '#/shifts'
    };

    private static final Map<String, String> MESSAGE_KEY_BY_CODE = new Map<String, String>();
    private static final Date TODAY = Date.today();

    /** The people and shifts (or roles) to judge, person by person. */
    public final List<Target> targets = new List<Target>();
    /** The people, with Birthdate and Volunteer Status. */
    public final Map<Id, Contact> contacts = new Map<Id, Contact>();
    /** People younger than this need a guardian to sign waivers (Portwood Settings). */
    public Integer guardianAge = (PW_Settings__mdt.getInstance('Default')?.PW_Guardian_Age__c ?? 18.0).intValue();
    /** Whether the check now running blocks (its Eligibility Check's Blocking). */
    public Boolean checkBlocks = true;
    /** The worker type the check now running applies to (its Eligibility Check's Applies To). */
    public String appliesTo = APPLIES_TO_ALL;

    private final Map<Id, Map<String, List<PW_Requirement__c>>> requirementsByRole = new Map<Id, Map<String, List<PW_Requirement__c>>>();
    private final Map<PW_EligibilityChecksSelector.Query, Map<Id, List<SObject>>> rowsByQuery = new Map<PW_EligibilityChecksSelector.Query, Map<Id, List<SObject>>>();

    /**
     * Adds one target per person and shift, person by person.
     * @param people the people, in the order asked
     * @param shifts the shifts, read with their role's Minimum Age and Worker Type
     */
    public void addShiftTargets(List<Id> people, List<PW_Shift__c> shifts) {
        for (Id contactId : people) {
            for (PW_Shift__c shift : shifts) {
                targets.add(new Target(contactId, shift, shift.PW_Role__r));
            }
        }
    }

    /**
     * Adds one target per person and role, person by person.
     * @param people the people, in the order asked
     * @param roles the roles, with Minimum Age and Worker Type
     */
    public void addRoleTargets(List<Id> people, List<PW_Role__c> roles) {
        for (Id contactId : people) {
            for (PW_Role__c role : roles) {
                targets.add(new Target(contactId, null, role));
            }
        }
    }

    /**
     * Records one active requirement of a role.
     * @param roleId the role
     * @param requirement the requirement, with its type and what it names
     */
    public void addRequirement(Id roleId, PW_Requirement__c requirement) {
        if (!requirementsByRole.containsKey(roleId)) {
            requirementsByRole.put(roleId, new Map<String, List<PW_Requirement__c>>());
        }
        Map<String, List<PW_Requirement__c>> byType = requirementsByRole.get(roleId);
        if (!byType.containsKey(requirement.PW_Requirement_Type__c)) {
            byType.put(requirement.PW_Requirement_Type__c, new List<PW_Requirement__c>());
        }
        byType.get(requirement.PW_Requirement_Type__c).add(requirement);
    }

    /**
     * Records the rows a query read, grouped by their Contact (`PW_Contact__c`).
     * @param name the query that read them
     * @param rows the rows
     */
    public void addRows(PW_EligibilityChecksSelector.Query name, List<SObject> rows) {
        Map<Id, List<SObject>> byContact = new Map<Id, List<SObject>>();
        for (SObject row : rows) {
            Id contactId = (Id) row.get('PW_Contact__c');
            if (!byContact.containsKey(contactId)) {
                byContact.put(contactId, new List<SObject>());
            }
            byContact.get(contactId).add(row);
        }
        rowsByQuery.put(name, byContact);
    }

    /**
     * A person's rows from one query, such as their waiver signatures or credentials.
     * @param name the query
     * @param contactId the person
     * @return the rows, maybe empty; cast each row to the query's object
     */
    public List<SObject> rowsOf(PW_EligibilityChecksSelector.Query name, Id contactId) {
        return rowsByQuery.get(name)?.get(contactId) ?? NO_ROWS;
    }

    /**
     * The active requirements of one type on a target's role.
     * @param target the person and shift (or role)
     * @param requirementType a Requirement Type value, such as Waiver
     * @return the requirements, maybe empty
     */
    public List<PW_Requirement__c> requirementsOf(Target target, String requirementType) {
        return requirementsByRole.get(target.roleId)?.get(requirementType) ?? NO_REQUIREMENTS;
    }

    /**
     * The targets the running check applies to: all of them, or only those whose role is for the
     * worker type the check's Applies To names.
     * @return the targets
     */
    public List<Target> targetsInScope() {
        if (String.isBlank(appliesTo) || appliesTo == APPLIES_TO_ALL) {
            return targets;
        }
        List<Target> inScope = new List<Target>();
        for (Target target : targets) {
            if (target.workerType == appliesTo) {
                inScope.add(target);
            }
        }
        return inScope;
    }

    /**
     * The time the shift targets cover, for finding other bookings in it.
     * @return the earliest start and the latest end, or an empty list when no target has a dated shift
     */
    public List<Datetime> shiftWindow() {
        List<Datetime> starts = new List<Datetime>();
        List<Datetime> ends = new List<Datetime>();
        for (Target target : targets) {
            if (target.shift?.PW_Start__c != null && target.shift.PW_End__c != null) {
                starts.add(target.shift.PW_Start__c);
                ends.add(target.shift.PW_End__c);
            }
        }
        if (starts.isEmpty()) {
            return starts;
        }
        starts.sort();
        ends.sort();
        return new List<Datetime>{ starts[0], ends[ends.size() - 1] };
    }

    /**
     * Adds the shift's own reasons after the checks: ShiftClosed (blocking) when it was cancelled,
     * is done, or has ended, and CapacityFull (not blocking: the waitlist is open) when it is full.
     */
    public void addShiftReasons() {
        appliesTo = APPLIES_TO_ALL;
        for (Target target : targets) {
            PW_Shift__c shift = target.shift;
            if (isClosed(shift)) {
                checkBlocks = true;
                refuse(target, 'ShiftClosed', null);
            } else if (isFull(shift)) {
                checkBlocks = false;
                refuse(target, 'CapacityFull', null);
            }
        }
    }

    private static Boolean isClosed(PW_Shift__c shift) {
        return CLOSED_STATUSES.contains(shift.PW_Status__c) ||
            (shift.PW_End__c != null &&
            shift.PW_End__c < Datetime.now());
    }

    private static Boolean isFull(PW_Shift__c shift) {
        if (shift.PW_Status__c == STATUS_FULL) {
            return true;
        }
        return shift.PW_Open_Ended__c != true && shift.PW_Open_Spots__c != null && shift.PW_Open_Spots__c <= 0;
    }

    private static String messageKeyOf(String code) {
        String key = MESSAGE_KEY_BY_CODE.get(code);
        if (key == null) {
            key = 'elg.reason.' + code.left(1).toLowerCase() + code.substring(1);
            MESSAGE_KEY_BY_CODE.put(code, key);
        }
        return key;
    }

    /**
     * Whether a dated record still counts on a day: no expiry, or an expiry on or after it.
     * @param expiresOn the record's expiry date, or null
     * @param onDay the day to check
     * @return true when it has not expired by then
     */
    public static Boolean current(Date expiresOn, Date onDay) {
        return expiresOn == null || expiresOn >= onDay;
    }

    /**
     * A person's age in whole years on a day.
     * @param birthdate the birthdate
     * @param onDay the day
     * @return the age, or null when the birthdate is unknown
     */
    public static Integer ageOn(Date birthdate, Date onDay) {
        if (birthdate == null) {
            return null;
        }
        Integer years = onDay.year() - birthdate.year();
        return birthdate.addYears(years) > onDay ? years - 1 : years;
    }

    /**
     * Turns a target down with a reason, tied to the requirement that is not met, if any.
     * @param target the person and shift (or role)
     * @param code an EligibilityReasonCode
     * @param requirement the requirement, or null
     */
    public void refuse(Target target, String code, PW_Requirement__c requirement) {
        PW_EligibilityReasonDto reason = new PW_EligibilityReasonDto();
        reason.code = code;
        reason.blocking = checkBlocks && (requirement == null || requirement.PW_Blocking__c);
        reason.requirementId = requirement?.Id;
        reason.messageKey = messageKeyOf(code);
        reason.actionKey = ACTION_BY_CODE.get(code);
        reason.actionUrl = PORTAL_PAGE_BY_CODE.get(code);
        target.result.reasons.add(reason);
        target.result.eligible = target.result.eligible && !reason.blocking;
    }

    /**
     * One person against one shift (or role), with its result.
     */
    public inherited sharing class Target {
        /** The person. */
        public final Id contactId;
        /** The shift, or null for a role clearance check. */
        public final PW_Shift__c shift;
        /** The role (the shift's role for a shift). */
        public final Id roleId;
        /** The role's Minimum Age, or null. */
        public final Decimal minimumAge;
        /** The role's Worker Type; Volunteer when blank. */
        public final String workerType;
        /** The day to judge dates against: the shift's day, or today for a role. */
        public final Date onDay;
        /** The answer for this pair. */
        public final PW_EligibilityResultDto result = new PW_EligibilityResultDto();

        /**
         * Builds a target for a shift, or for a role when shift is null.
         * @param contactId the person
         * @param shift the shift, or null
         * @param role the role, with Minimum Age and Worker Type
         */
        public Target(Id contactId, PW_Shift__c shift, PW_Role__c role) {
            this.contactId = contactId;
            this.shift = shift;
            this.roleId = shift == null ? role.Id : shift.PW_Role__c;
            this.minimumAge = role?.PW_Minimum_Age__c;
            this.workerType = String.isBlank(role?.PW_Worker_Type__c) ? 'Volunteer' : role.PW_Worker_Type__c;
            this.onDay = shift?.PW_Start__c == null ? TODAY : shift.PW_Start__c.date();
            result.contactId = contactId;
            result.shiftId = shift?.Id;
            result.roleId = roleId;
            result.eligible = true;
            result.reasons = new List<PW_EligibilityReasonDto>();
        }
    }
}
