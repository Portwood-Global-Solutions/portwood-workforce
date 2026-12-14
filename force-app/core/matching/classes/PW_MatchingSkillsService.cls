/**
 * The Skills part of the Matching service: the public skill catalog, and each volunteer's skills
 * and weekly availability. Staff reads run in user mode through PW_MatchingSkillsSelector; the
 * public catalog and the signed-in volunteer's own reads and writes go through
 * PW_MatchingSkillsSystem, limited to the resolved identity's Contact.
 *
 * Saving replaces the volunteer's list: skills not in the new list are removed, kept skills keep
 * their record (and so their Verified flag) with the new level, and the weekly availability is
 * replaced as a whole. Every answer is checked before anything is saved, and the save is all or
 * nothing.
 *
 * How far a volunteer will travel (maxDistanceKm) is kept on the Contact; blank means any distance.
 */
public with sharing class PW_MatchingSkillsService implements PW_IMatchingSkillsService {
    /** Most skills or availability slots one person can save. */
    public static final Integer MAX_ITEMS = 200;
    public static final String LABEL_BAD_TIME = 'PW_Error_Mat_Bad_Time';
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** Farthest travel distance, in kilometers, a volunteer can save. */
    public static final Integer MAX_DISTANCE_KM = 99999;

    private static final Set<String> LEVELS = new Set<String>{ 'Beginner', 'Intermediate', 'Advanced', 'Expert' };
    private static final Set<String> DAYS = new Set<String>{
        'Monday',
        'Tuesday',
        'Wednesday',
        'Thursday',
        'Friday',
        'Saturday',
        'Sunday'
    };
    // A 24-hour clock time, such as 08:00 or 21:30.
    private static final Pattern CLOCK = Pattern.compile('([01][0-9]|2[0-3]):([0-5][0-9])');

    /**
     * The active skills, for filters on public pages and the profile.
     * @return the skill catalog, by name
     */
    public List<PW_SkillViewDto> listSkills() {
        List<PW_SkillViewDto> views = new List<PW_SkillViewDto>();
        for (PW_Skill__c skill : new PW_MatchingSkillsSystem().activeSkills()) {
            PW_SkillViewDto view = new PW_SkillViewDto();
            view.skillId = skill.Id;
            view.name = skill.Name;
            view.category = skill.PW_Category__c;
            views.add(view);
        }
        return views;
    }

    /**
     * The signed-in volunteer's skills and weekly availability.
     * @param identity the resolved portal identity
     * @return the volunteer's skills and availability
     */
    public PW_SkillsAndAvailabilityDto getMySkillsAndAvailability(PW_Identity identity) {
        Id contactId = selfOf(identity);
        PW_MatchingSkillsSystem store = new PW_MatchingSkillsSystem();
        PW_SkillsAndAvailabilityDto result = toDto(store.skillsOf(contactId), store.availabilityOf(contactId));
        result.maxDistanceKm = store.distanceOf(contactId);
        return result;
    }

    /**
     * Replaces the signed-in volunteer's skills and weekly availability.
     * @param identity the resolved portal identity
     * @param value the new skills and availability
     * @return what was saved
     */
    public PW_SkillsAndAvailabilityDto saveMySkillsAndAvailability(
        PW_Identity identity,
        PW_SkillsAndAvailabilityDto value
    ) {
        Id contactId = selfOf(identity);
        PW_SkillsAndAvailabilityDto checked = checkedSize(value);
        Map<Id, String> levelBySkill = checkedSkills(checked.skills ?? new List<PW_VolunteerSkillInputDto>());
        List<PW_Availability__c> slots = checkedSlots(
            checked.availability ?? new List<PW_AvailabilitySlotDto>(),
            contactId
        );
        PW_MatchingSkillsSystem store = new PW_MatchingSkillsSystem();
        if (!store.activeSkillIds(levelBySkill.keySet()).containsAll(levelBySkill.keySet())) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A chosen skill is not an active skill');
        }
        List<SObject> removals = new List<SObject>();
        removals.addAll(store.availabilityOf(contactId));
        Map<Id, PW_Volunteer_Skill__c> kept = keptSkills(levelBySkill, store.skillsOf(contactId), removals);
        // Kept skills reuse their record, so staff verification stays; new ones get a record.
        List<PW_Volunteer_Skill__c> skills = new List<PW_Volunteer_Skill__c>();
        for (Id skillId : levelBySkill.keySet()) {
            PW_Volunteer_Skill__c skill = kept.get(skillId) ??
                new PW_Volunteer_Skill__c(PW_Contact__c = contactId, PW_Skill__c = skillId);
            skill.PW_Level__c = levelBySkill.get(skillId);
            skills.add(skill);
        }
        Savepoint beforeSave = Database.setSavepoint();
        try {
            store.saveChanges(removals, skills, slots);
            store.saveDistance(contactId, checked.maxDistanceKm);
        } catch (DmlException error) {
            Database.rollback(beforeSave);
            throw error;
        }
        PW_SkillsAndAvailabilityDto result = toDto(skills, slots);
        result.maxDistanceKm = checked.maxDistanceKm;
        return result;
    }

    /**
     * One volunteer's skills and availability, as the running user sees them.
     * @param contactId the volunteer
     * @return the volunteer's skills and availability
     */
    public PW_SkillsAndAvailabilityDto getSkillsAndAvailability(Id contactId) {
        PW_MatchingSkillsSelector selector = new PW_MatchingSkillsSelector();
        Contact person = contactId?.getSObjectType() == Contact.SObjectType ? selector.selectPerson(contactId) : null;
        if (person == null) {
            throw new PW_Exception('No such person: ' + contactId).withLabelKey(LABEL_NOT_FOUND);
        }
        PW_SkillsAndAvailabilityDto result = toDto(
            selector.selectSkills(contactId),
            selector.selectAvailability(contactId)
        );
        result.maxDistanceKm = PW_MatchingSkillsSelector.distanceOf(person);
        return result;
    }

    private static Id selfOf(PW_Identity identity) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('A signed-in person with the self scope is needed');
        }
        return identity.contactId;
    }

    // The chosen skills and levels, in the order given. A repeated skill keeps its last level.
    private static Map<Id, String> checkedSkills(List<PW_VolunteerSkillInputDto> skills) {
        Map<Id, String> levelBySkill = new Map<Id, String>();
        for (PW_VolunteerSkillInputDto skill : skills) {
            requireThat(skill?.skillId != null && LEVELS.contains(skill.level), 'A skill needs a skill and a level');
            if (skill.skillId.getSObjectType() != PW_Skill__c.SObjectType) {
                throw PW_Exception.notAuthorized('A skill Id that is not a Skill');
            }
            levelBySkill.put(skill.skillId, skill.level);
        }
        return levelBySkill;
    }

    private static List<PW_Availability__c> checkedSlots(List<PW_AvailabilitySlotDto> given, Id contactId) {
        List<PW_Availability__c> slots = new List<PW_Availability__c>();
        for (PW_AvailabilitySlotDto slot : given) {
            requireThat(slot != null && DAYS.contains(slot.dayOfWeek), 'A slot needs a day of the week');
            PW_Availability__c record = new PW_Availability__c(
                PW_Contact__c = contactId,
                PW_Day_Of_Week__c = slot.dayOfWeek,
                PW_Start_Time__c = clockTime(slot.startTime),
                PW_End_Time__c = clockTime(slot.endTime),
                PW_Effective_From__c = slot.effectiveFrom,
                PW_Effective_To__c = slot.effectiveTo
            );
            if (record.PW_End_Time__c <= record.PW_Start_Time__c) {
                throw PW_Exception.validation(LABEL_BAD_TIME, 'The end time is not after the start time');
            }
            requireThat(
                slot.effectiveTo == null || slot.effectiveTo >= (slot.effectiveFrom ?? slot.effectiveTo),
                'Dates out of order'
            );
            slots.add(record);
        }
        return slots;
    }

    // The value itself, checked for presence and size.
    private static PW_SkillsAndAvailabilityDto checkedSize(PW_SkillsAndAvailabilityDto value) {
        requireThat(value != null, 'No answers were sent');
        Integer skillCount = value.skills?.size() ?? 0;
        Integer slotCount = value.availability?.size() ?? 0;
        requireThat(skillCount <= MAX_ITEMS && slotCount <= MAX_ITEMS, 'Too many skills or slots');
        Integer km = value.maxDistanceKm ?? 1;
        requireThat(km >= 1 && km <= MAX_DISTANCE_KM, 'The travel distance is not 1 to 99999 km');
        return value;
    }

    private static Time clockTime(String text) {
        Matcher parts = CLOCK.matcher(text ?? '');
        requireThat(parts.matches(), 'Not a 24-hour clock time');
        return Time.newInstance(Integer.valueOf(parts.group(1)), Integer.valueOf(parts.group(2)), 0, 0);
    }

    private static void requireThat(Boolean condition, String detail) {
        if (!condition) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
        }
    }

    // The person's skill records to keep, by skill. Skills no longer chosen, and repeats of a
    // skill, go on the removal list.
    private static Map<Id, PW_Volunteer_Skill__c> keptSkills(
        Map<Id, String> levelBySkill,
        List<PW_Volunteer_Skill__c> current,
        List<SObject> removals
    ) {
        Map<Id, PW_Volunteer_Skill__c> kept = new Map<Id, PW_Volunteer_Skill__c>();
        for (PW_Volunteer_Skill__c existing : current) {
            if (levelBySkill.containsKey(existing.PW_Skill__c) && !kept.containsKey(existing.PW_Skill__c)) {
                kept.put(existing.PW_Skill__c, existing);
            } else {
                removals.add(existing);
            }
        }
        return kept;
    }

    private static PW_SkillsAndAvailabilityDto toDto(
        List<PW_Volunteer_Skill__c> skills,
        List<PW_Availability__c> slots
    ) {
        PW_SkillsAndAvailabilityDto result = new PW_SkillsAndAvailabilityDto();
        result.skills = new List<PW_VolunteerSkillInputDto>();
        result.availability = new List<PW_AvailabilitySlotDto>();
        for (PW_Volunteer_Skill__c skill : skills) {
            PW_VolunteerSkillInputDto view = new PW_VolunteerSkillInputDto();
            view.skillId = skill.PW_Skill__c;
            view.level = skill.PW_Level__c;
            result.skills.add(view);
        }
        for (PW_Availability__c slot : slots) {
            PW_AvailabilitySlotDto view = new PW_AvailabilitySlotDto();
            view.dayOfWeek = slot.PW_Day_Of_Week__c;
            view.startTime = clockText(slot.PW_Start_Time__c);
            view.endTime = clockText(slot.PW_End_Time__c);
            view.effectiveFrom = slot.PW_Effective_From__c;
            view.effectiveTo = slot.PW_Effective_To__c;
            result.availability.add(view);
        }
        return result;
    }

    private static String clockText(Time value) {
        if (value == null) {
            return null;
        }
        return String.valueOf(value.hour()).leftPad(2, '0') + ':' + String.valueOf(value.minute()).leftPad(2, '0');
    }
}
