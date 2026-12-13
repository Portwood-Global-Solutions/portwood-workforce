/**
 * The Programs part of the ShiftGeneration service (score/contracts/shift-generation.yaml): the New
 * program wizard saves a draft program with its roles, requirements, and skills, publishes it, and
 * lists programs with their roles and staffing at a glance. Runs in user mode, so a user sees and
 * changes only what their Portwood permission sets and sharing allow.
 *
 * Programs are Private. A program that was just made or moved to another chapter is queued for
 * sharing (Chapters.queueSharing), so its chapter group, or all staff, can edit it within seconds
 * rather than after the nightly sharing run.
 */
public with sharing class PW_ShiftGenerationProgramsService implements PW_IShiftGenerationProgramsService {
    /** Label key for a program that does not exist or cannot be seen. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** Label key for publishing a program with no roles. */
    public static final String LABEL_NO_ROLES = 'PW_Error_Shf_No_Roles';

    private static final String SOURCE = 'PW_ShiftGenerationProgramsService.saveProgramDraft';
    private static final String STATUS_DRAFT = 'Draft';
    private static final String STATUS_ACTIVE = 'Active';
    private static final String ROLE_CLOSED = 'Closed';
    private static final String DEFAULT_APPROVER = 'Org Default';
    private static final String DEFAULT_ROLE_VISIBILITY = 'Same as Program';

    private final PW_ShiftGenerationProgramsSelector selector = new PW_ShiftGenerationProgramsSelector();

    /**
     * Saves the New program wizard's answers as a draft program with its roles, requirements, and
     * skills. Saving again with the program Id changes the same program: roles with an Id change,
     * roles without one are added, and roles left out are removed (or closed once the program is
     * past Draft, so their shifts stay).
     * @param draft the wizard's answers
     * @return the saved program at a glance
     */
    public PW_ProgramViewDto saveProgramDraft(PW_ProgramDraftDto draft) {
        requireAccess(true);
        DraftRules rules = new DraftRules();
        rules.checkProgram(draft);
        rules.requireActive(draft.roles, selector);
        if (draft.programId == null) {
            rules.requireOwnRoles(draft.roles, new List<PW_Role__c>());
            return shared(saveNew(draft));
        }
        PW_Program__c existing = findProgram(draft.programId);
        List<PW_Role__c> existingRoles = selector.selectRolesWithLinks(existing.Id);
        rules.requireOwnRoles(draft.roles, existingRoles);
        PW_ProgramViewDto view = saveExisting(draft, existing, existingRoles);
        return existing.PW_Chapter__c == draft.chapterId ? view : shared(view);
    }

    /**
     * Makes a program Active, ready for shifts.
     * @param programId the program
     * @return the program at a glance
     */
    public PW_ProgramViewDto publishProgram(Id programId) {
        requireAccess(true);
        PW_Program__c program = findProgram(programId);
        if (program.PW_Roles__r.isEmpty()) {
            throw PW_Exception.validation(LABEL_NO_ROLES, 'The program has no roles');
        }
        if (program.PW_Status__c != STATUS_ACTIVE) {
            Database.update(new PW_Program__c(Id = program.Id, PW_Status__c = STATUS_ACTIVE), AccessLevel.USER_MODE);
            program.PW_Status__c = STATUS_ACTIVE;
        }
        return toViews(rowsOf(new List<PW_Program__c>{ program }))[0];
    }

    /**
     * Lists programs with their roles and staffing at a glance, in name order.
     * @param chapterId the chapter to keep, or null for every program
     * @return one view per program
     */
    public List<PW_ProgramViewDto> listPrograms(Id chapterId) {
        requireAccess(false);
        return toViews(rowsOf(selector.selectWithRoles(chapterId)));
    }

    // A new program rolls back as a whole, so a failure never leaves a program the wizard cannot find
    // again.
    private PW_ProgramViewDto saveNew(PW_ProgramDraftDto draft) {
        Savepoint savepoint = Database.setSavepoint();
        try {
            PW_Program__c program = toProgram(draft, STATUS_DRAFT);
            Database.insert(program, AccessLevel.USER_MODE);
            return finish(program, new List<PW_Role__c>(), draft.roles);
        } catch (DmlException error) {
            Database.rollback(savepoint);
            throw invalid(error.getMessage());
        }
    }

    // Re-saving is idempotent, so the next save repairs a failed one. It sets no savepoint, which
    // keeps a save that both removes and adds links within the 4 DML budget. Re-saving keeps the
    // program's status, so it never unpublishes it.
    private PW_ProgramViewDto saveExisting(
        PW_ProgramDraftDto draft,
        PW_Program__c existing,
        List<PW_Role__c> existingRoles
    ) {
        try {
            PW_Program__c program = toProgram(draft, existing.PW_Status__c);
            Database.update(program, AccessLevel.USER_MODE);
            return finish(program, existingRoles, draft.roles);
        } catch (DmlException error) {
            throw invalid(error.getMessage());
        }
    }

    private PW_ProgramViewDto finish(
        PW_Program__c program,
        List<PW_Role__c> existingRoles,
        List<PW_RoleDraftDto> drafts
    ) {
        List<PW_Role__c> roles = new RoleWriter(program, existingRoles).save(drafts);
        roles.sort();
        return toViews(new List<ProgramRow>{ new ProgramRow(program, roles) })[0];
    }

    // Shares a program that was just made or moved to another chapter within seconds, instead of at
    // the nightly run. A failure to queue never undoes the save: it is logged, and the nightly run
    // still shares the program.
    private static PW_ProgramViewDto shared(PW_ProgramViewDto view) {
        try {
            PW_ChaptersServices.sharing().queueSharing(new List<Id>{ view.programId });
        } catch (PW_Exception error) {
            PW_ErrorLog.log(SOURCE, error, view.programId);
        }
        return view;
    }

    private PW_Program__c findProgram(Id programId) {
        List<PW_Program__c> found = selector.selectWithRolesById(new Set<Id>{ programId });
        if (found.isEmpty()) {
            throw new PW_Exception('No program ' + programId).withLabelKey(LABEL_NOT_FOUND);
        }
        return found[0];
    }

    private static List<ProgramRow> rowsOf(List<PW_Program__c> programs) {
        List<ProgramRow> rows = new List<ProgramRow>();
        for (PW_Program__c program : programs) {
            rows.add(new ProgramRow(program, program.PW_Roles__r));
        }
        return rows;
    }

    private List<PW_ProgramViewDto> toViews(List<ProgramRow> rows) {
        Map<Id, PW_ProgramViewDto> views = new Map<Id, PW_ProgramViewDto>();
        List<PW_ProgramViewDto> ordered = new List<PW_ProgramViewDto>();
        for (ProgramRow row : rows) {
            PW_ProgramViewDto view = row.toView();
            views.put(view.programId, view);
            ordered.add(view);
        }
        addTotals(views);
        return ordered;
    }

    private void addTotals(Map<Id, PW_ProgramViewDto> views) {
        for (AggregateResult row : selector.selectUpcomingShiftTotals(views.keySet(), Datetime.now())) {
            PW_ProgramViewDto view = views.get((Id) row.get('programId'));
            view.upcomingShifts = (Integer) row.get('shifts');
            view.openSpots = orZero((Decimal) row.get('openSpots')).intValue();
        }
        for (AggregateResult row : selector.selectApprovedHourTotals(views.keySet())) {
            views.get((Id) row.get('programId')).hoursToDate = orZero((Decimal) row.get('hours'));
        }
    }

    private static Decimal orZero(Decimal value) {
        return value == null ? 0 : value;
    }

    private static PW_Program__c toProgram(PW_ProgramDraftDto draft, String status) {
        return new PW_Program__c(
            Id = draft.programId,
            Name = draft.name.trim(),
            PW_Description__c = draft.description,
            PW_Chapter__c = draft.chapterId,
            PW_Start_Date__c = draft.startDate,
            PW_End_Date__c = draft.endDate,
            PW_Hours_Approval_Mode__c = orDefault(draft.hoursApprover, DEFAULT_APPROVER),
            PW_Status__c = status
        );
    }

    private static String orDefault(String value, String fallback) {
        return String.isBlank(value) ? fallback : value;
    }

    private static void requireAccess(Boolean write) {
        Schema.DescribeSObjectResult describe = PW_Program__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
        Boolean allowed = write ? describe.isCreateable() && describe.isUpdateable() : describe.isAccessible();
        if (!allowed) {
            throw PW_Exception.notAuthorized('No access to programs');
        }
    }

    private static PW_Exception invalid(String detail) {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
    }

    /**
     * A program with the roles its view lists.
     */
    private class ProgramRow {
        private final PW_Program__c program;
        private final List<PW_Role__c> roles;

        ProgramRow(PW_Program__c program, List<PW_Role__c> roles) {
            this.program = program;
            this.roles = roles;
        }

        PW_ProgramViewDto toView() {
            PW_ProgramViewDto view = new PW_ProgramViewDto();
            view.programId = program.Id;
            view.name = program.Name;
            view.status = program.PW_Status__c;
            view.roles = new List<PW_RoleSummaryDto>();
            for (PW_Role__c role : roles) {
                PW_RoleSummaryDto summary = new PW_RoleSummaryDto();
                summary.roleId = role.Id;
                summary.name = role.Name;
                summary.visibility = role.PW_Visibility__c;
                view.roles.add(summary);
            }
            view.roleCount = view.roles.size();
            view.upcomingShifts = 0;
            view.openSpots = 0;
            view.hoursToDate = 0;
            return view;
        }
    }

    /**
     * Saves a program's roles and the requirements and skills each one asks for, in at most three
     * DML statements: the roles, then everything removed, then every new link.
     */
    private with sharing class RoleWriter {
        private final PW_Program__c program;
        private final Map<Id, PW_Role__c> before;
        private final List<SObject> removedRoles = new List<SObject>();
        private final List<SObject> staleRequirements = new List<SObject>();
        private final List<SObject> staleSkills = new List<SObject>();
        private final List<SObject> newRequirements = new List<SObject>();
        private final List<SObject> newSkills = new List<SObject>();

        RoleWriter(PW_Program__c program, List<PW_Role__c> existing) {
            this.program = program;
            this.before = new Map<Id, PW_Role__c>(existing);
        }

        List<PW_Role__c> save(List<PW_RoleDraftDto> drafts) {
            List<PW_Role__c> roles = new List<PW_Role__c>();
            for (PW_RoleDraftDto draft : drafts) {
                roles.add(toRole(draft));
            }
            List<PW_Role__c> toSave = roles.clone();
            toSave.addAll(retire(drafts));
            Database.upsert(toSave, PW_Role__c.Id, true, AccessLevel.USER_MODE);
            for (Integer i = 0; i < drafts.size(); i++) {
                link(roles[i].Id, drafts[i]);
            }
            List<SObject> toDelete = new List<SObject>(removedRoles);
            toDelete.addAll(staleRequirements);
            toDelete.addAll(staleSkills);
            if (!toDelete.isEmpty()) {
                Database.delete(toDelete, true, AccessLevel.USER_MODE);
            }
            List<SObject> toInsert = new List<SObject>(newRequirements);
            toInsert.addAll(newSkills);
            if (!toInsert.isEmpty()) {
                Database.insert(toInsert, AccessLevel.USER_MODE);
            }
            return roles;
        }

        private List<PW_Role__c> retire(List<PW_RoleDraftDto> drafts) {
            Set<Id> gone = new Set<Id>(before.keySet());
            for (PW_RoleDraftDto draft : drafts) {
                gone.remove(draft.roleId);
            }
            List<PW_Role__c> retired = new List<PW_Role__c>();
            for (Id roleId : gone) {
                retired.add(new PW_Role__c(Id = roleId, PW_Status__c = ROLE_CLOSED));
            }
            if (program.PW_Status__c != STATUS_DRAFT) {
                return retired;
            }
            removedRoles.addAll(retired);
            return new List<PW_Role__c>();
        }

        private void link(Id roleId, PW_RoleDraftDto draft) {
            Set<Id> requirements = new Set<Id>(draft.requirementIds);
            Set<Id> skills = new Set<Id>(draft.skillIds);
            PW_Role__c old = before.get(roleId);
            if (old != null) {
                staleRequirements.addAll(
                    stale(old.PW_Role_Requirements__r, PW_Role_Requirement__c.PW_Requirement__c, requirements)
                );
                staleSkills.addAll(stale(old.PW_Skills_Wanted__r, PW_Role_Skill__c.PW_Skill__c, skills));
            }
            for (Id requirementId : requirements) {
                newRequirements.add(new PW_Role_Requirement__c(PW_Role__c = roleId, PW_Requirement__c = requirementId));
            }
            for (Id skillId : skills) {
                newSkills.add(new PW_Role_Skill__c(PW_Role__c = roleId, PW_Skill__c = skillId));
            }
        }

        // Returns the links whose target is no longer wanted, and takes the targets already linked
        // out of wanted, so only new links are left in it.
        private List<SObject> stale(List<SObject> links, Schema.SObjectField target, Set<Id> wanted) {
            Map<Id, SObject> byTarget = new Map<Id, SObject>();
            for (SObject link : links) {
                byTarget.put((Id) link.get(target), link);
            }
            Set<Id> unwanted = new Set<Id>(byTarget.keySet());
            unwanted.removeAll(wanted);
            wanted.removeAll(byTarget.keySet());
            List<SObject> result = new List<SObject>();
            for (Id targetId : unwanted) {
                result.add(byTarget.get(targetId));
            }
            return result;
        }

        private PW_Role__c toRole(PW_RoleDraftDto draft) {
            PW_Role__c role = new PW_Role__c(
                Id = draft.roleId,
                Name = draft.name.trim(),
                PW_Description__c = draft.description,
                PW_Location__c = draft.locationId,
                PW_Minimum_Age__c = draft.minimumAge,
                PW_Visibility__c = orDefault(draft.visibility, DEFAULT_ROLE_VISIBILITY)
            );
            if (draft.roleId == null) {
                role.PW_Program__c = program.Id;
            }
            return role;
        }
    }

    /**
     * The checks a draft passes before anything is saved. Every failure is PW_Error_Validation.
     */
    private class DraftRules {
        private final Integer nameMax = 80;
        private final Integer descriptionMax = 32768;
        private final Integer rolesMax = 200;
        private final Integer requirementsMax = 200;
        private final Integer skillsMax = 20;
        private final Integer ageMax = 120;
        private final Set<String> approvers = new Set<String>{
            'Org Default',
            'Automatic',
            'Coordinator',
            'Shift Lead'
        };
        private final Set<String> visibilities = new Set<String>{
            'Same as Program',
            'Public',
            'Volunteers Only',
            'Invite Only'
        };

        void checkProgram(PW_ProgramDraftDto draft) {
            require(draft != null, 'No answers');
            require(isText(draft.name, draft.description), 'The program needs a name of 80 characters or fewer');
            require(endsOnOrAfterStart(draft.startDate, draft.endDate), 'The program ends before it starts');
            require(isAllowed(approvers, draft.hoursApprover), 'Unknown hours approver');
            require(isType(draft.chapterId, PW_Chapter__c.SObjectType), 'The chapter Id is not valid');
            require(isType(draft.programId, PW_Program__c.SObjectType), 'The program Id is not valid');
            if (draft.roles == null) {
                draft.roles = new List<PW_RoleDraftDto>();
            }
            require(draft.roles.size() <= rolesMax, 'Too many roles');
            for (PW_RoleDraftDto role : draft.roles) {
                checkRole(role);
            }
        }

        void requireActive(List<PW_RoleDraftDto> roles, PW_ShiftGenerationProgramsSelector selector) {
            Set<Id> requirementIds = new Set<Id>();
            for (PW_RoleDraftDto role : roles) {
                requirementIds.addAll(role.requirementIds);
            }
            Integer active = selector.selectActiveRequirementIds(requirementIds).size();
            require(active == requirementIds.size(), 'A requirement is missing or inactive');
        }

        // Every role Id must be one of the program's roles, and each at most once.
        void requireOwnRoles(List<PW_RoleDraftDto> roles, List<PW_Role__c> existing) {
            Set<Id> open = new Set<Id>(new Map<Id, PW_Role__c>(existing).keySet());
            for (PW_RoleDraftDto role : roles) {
                require(
                    role.roleId == null || open.remove(role.roleId),
                    'A role is not on this program or appears twice'
                );
            }
        }

        private void checkRole(PW_RoleDraftDto role) {
            require(role != null, 'No role answers');
            role.requirementIds = orEmpty(role.requirementIds);
            role.skillIds = orEmpty(role.skillIds);
            require(isText(role.name, role.description), 'Each role needs a name of 80 characters or fewer');
            require(isAge(role.minimumAge), 'Minimum age is out of range');
            require(isAllowed(visibilities, role.visibility), 'Unknown role visibility');
            require(isType(role.roleId, PW_Role__c.SObjectType), 'The role Id is not valid');
            require(isType(role.locationId, PW_Location__c.SObjectType), 'The location Id is not valid');
            require(allOfType(role.requirementIds, PW_Requirement__c.SObjectType, requirementsMax), 'Bad requirements');
            require(allOfType(role.skillIds, PW_Skill__c.SObjectType, skillsMax), 'Bad skills');
        }

        private Boolean isText(String name, String description) {
            Boolean named = String.isNotBlank(name) && name.trim().length() <= nameMax;
            return named && (description == null || description.length() <= descriptionMax);
        }

        private Boolean endsOnOrAfterStart(Date startDate, Date endDate) {
            return startDate == null || endDate == null || endDate >= startDate;
        }

        private Boolean isAge(Integer age) {
            return age == null || (age >= 0 && age <= ageMax);
        }

        private Boolean isAllowed(Set<String> allowed, String value) {
            return String.isBlank(value) || allowed.contains(value);
        }

        private Boolean isType(Id recordId, Schema.SObjectType expected) {
            return recordId == null || recordId.getSobjectType() == expected;
        }

        private List<Id> orEmpty(List<Id> ids) {
            return ids == null ? new List<Id>() : ids;
        }

        private Boolean allOfType(List<Id> ids, Schema.SObjectType expected, Integer max) {
            Boolean ok = ids.size() <= max;
            for (Id recordId : ids) {
                ok = ok && recordId != null && recordId.getSobjectType() == expected;
            }
            return ok;
        }

        private void require(Boolean ok, String detail) {
            if (!ok) {
                throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
            }
        }
    }
}
