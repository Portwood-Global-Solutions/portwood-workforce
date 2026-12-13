/**
 * Portal and public reads and writes of skills and availability: the public skill catalog, and the
 * signed-in volunteer's own skills, weekly availability, and how far they will travel.
 *
 * Why system mode and without sharing: the portal guest user holds no object permissions and no
 * sharing (by design, see the guest-safe endpoint standards), yet a visitor must see the skill
 * catalog and a signed-in volunteer must read and replace their own skills and availability. Only
 * PW_MatchingSkillsService calls this class. The catalog read returns only active skills and is
 * mapped to an allow-listed DTO. Every per-person read and write is limited to the Contact of an
 * identity PW_IdentityResolver has already resolved: reads filter by that Contact, and the service
 * builds every new record with that Contact and only removes records these reads returned.
 */
public without sharing class PW_MatchingSkillsSystem {
    /** Most skills in the public catalog. */
    public static final Integer MAX_SKILLS = 2000;

    /**
     * The active skills, by name.
     * @return the skills
     */
    public List<PW_Skill__c> activeSkills() {
        return [
            SELECT Id, Name, PW_Category__c
            FROM PW_Skill__c
            WHERE PW_Active__c = TRUE
            WITH SYSTEM_MODE
            ORDER BY Name ASC, Id ASC
            LIMIT :MAX_SKILLS
        ];
    }

    /**
     * Which of some skill Ids are active skills.
     * @param skillIds the skill Ids a volunteer chose
     * @return the Ids that are active skills
     */
    public Set<Id> activeSkillIds(Set<Id> skillIds) {
        return new Map<Id, PW_Skill__c>(
                [
                    SELECT Id
                    FROM PW_Skill__c
                    WHERE Id IN :skillIds AND PW_Active__c = TRUE
                    WITH SYSTEM_MODE
                    LIMIT :MAX_SKILLS
                ]
            )
            .keySet();
    }

    /**
     * One person's skills.
     * @param contactId the signed-in person's Contact
     * @return the skills
     */
    public List<PW_Volunteer_Skill__c> skillsOf(Id contactId) {
        return (List<PW_Volunteer_Skill__c>) query(PW_MatchingSkillsSelector.VOLUNTEER_SKILL_QUERY, contactId);
    }

    /**
     * One person's weekly availability.
     * @param contactId the signed-in person's Contact
     * @return the availability slots
     */
    public List<PW_Availability__c> availabilityOf(Id contactId) {
        return (List<PW_Availability__c>) query(PW_MatchingSkillsSelector.AVAILABILITY_QUERY, contactId);
    }

    /**
     * Saves a replacement of one person's skills and availability. Empty lists are skipped.
     * @param removals the person's records to remove, read by this class
     * @param skills the person's skills to add or change
     * @param slots the person's new availability
     */
    public void saveChanges(
        List<SObject> removals,
        List<PW_Volunteer_Skill__c> skills,
        List<PW_Availability__c> slots
    ) {
        if (!removals.isEmpty()) {
            Database.delete(removals, AccessLevel.SYSTEM_MODE);
        }
        if (!skills.isEmpty()) {
            Database.upsert(skills, AccessLevel.SYSTEM_MODE);
        }
        if (!slots.isEmpty()) {
            Database.insert(slots, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * How far one person will travel.
     * @param contactId the signed-in person's Contact
     * @return the distance in kilometers, or null for any distance
     */
    public Integer distanceOf(Id contactId) {
        List<Contact> people = (List<Contact>) query(PW_MatchingSkillsSelector.PERSON_QUERY, contactId);
        return people.isEmpty() ? null : PW_MatchingSkillsSelector.distanceOf(people[0]);
    }

    /**
     * Saves how far one person will travel.
     * @param contactId the signed-in person's Contact
     * @param km the distance in kilometers, or null for any distance
     */
    public void saveDistance(Id contactId, Integer km) {
        Database.update(new Contact(Id = contactId, PW_Max_Distance_Km__c = km), AccessLevel.SYSTEM_MODE);
    }

    private static List<SObject> query(String soql, Id contactId) {
        return Database.queryWithBinds(soql, PW_MatchingSkillsSelector.personBinds(contactId), AccessLevel.SYSTEM_MODE);
    }
}
