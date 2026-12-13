/**
 * Staff reads of one volunteer's skills and weekly availability, in user mode. Object, field, and
 * sharing access are enforced for the running user; a record type the user may not read at all is
 * returned empty rather than failing the call.
 *
 * The query text lives here as constants so the portal's system-mode reads in
 * PW_MatchingSkillsSystem run exactly the same queries. Every value is a bind.
 */
public inherited sharing class PW_MatchingSkillsSelector {
    /** Most skills or availability slots read for one person. */
    public static final Integer MAX_ROWS = 200;

    /** One person's skills, oldest first. */
    public static final String VOLUNTEER_SKILL_QUERY =
        'SELECT Id, PW_Skill__c, PW_Level__c FROM PW_Volunteer_Skill__c ' +
        'WHERE PW_Contact__c = :contactId ORDER BY CreatedDate ASC, Id ASC LIMIT :maxRows';

    /** One person's weekly availability, Monday first. */
    public static final String AVAILABILITY_QUERY =
        'SELECT Id, PW_Day_Of_Week__c, PW_Start_Time__c, PW_End_Time__c, PW_Effective_From__c, ' +
        'PW_Effective_To__c FROM PW_Availability__c WHERE PW_Contact__c = :contactId ' +
        'ORDER BY PW_Day_Of_Week__c ASC, PW_Start_Time__c ASC, Id ASC LIMIT :maxRows';

    /** One person, with how far they will travel. */
    public static final String PERSON_QUERY = 'SELECT Id, PW_Max_Distance_Km__c FROM Contact WHERE Id = :contactId LIMIT 1';

    /** One person, for a user who may not read how far they will travel. */
    public static final String PERSON_ONLY_QUERY = 'SELECT Id FROM Contact WHERE Id = :contactId LIMIT 1';

    /**
     * Whether the running user can see a person.
     * @param contactId the person
     * @return true when the Contact exists and the user can read it
     * @throws PW_Exception.NotAuthorizedException when the user cannot read Contacts at all
     */
    public Boolean canSeePerson(Id contactId) {
        return selectPerson(contactId) != null;
    }

    /**
     * One person, as the running user sees them. How far they will travel is read only when the
     * user may read it.
     * @param contactId the person
     * @return the Contact, or null when it is gone or the user cannot see it
     * @throws PW_Exception.NotAuthorizedException when the user cannot read Contacts at all
     */
    public Contact selectPerson(Id contactId) {
        if (!Schema.SObjectType.Contact.isAccessible()) {
            throw PW_Exception.notAuthorized('The user cannot read people');
        }
        String soql = Schema.SObjectType.Contact.fields.PW_Max_Distance_Km__c.isAccessible()
            ? PERSON_QUERY
            : PERSON_ONLY_QUERY;
        List<Contact> people = Database.queryWithBinds(soql, personBinds(contactId), AccessLevel.USER_MODE);
        return people.isEmpty() ? null : people[0];
    }

    /**
     * How far a person will travel, when it was read.
     * @param person a Contact from selectPerson or PW_MatchingSkillsSystem
     * @return the distance in kilometers, or null for any distance
     */
    public static Integer distanceOf(Contact person) {
        Decimal km = (Decimal) person?.getPopulatedFieldsAsMap().get('PW_Max_Distance_Km__c');
        return km?.intValue();
    }

    /**
     * One person's skills, as the running user sees them.
     * @param contactId the person
     * @return the skills
     */
    public List<PW_Volunteer_Skill__c> selectSkills(Id contactId) {
        return (List<PW_Volunteer_Skill__c>) readIfAllowed(
            PW_Volunteer_Skill__c.SObjectType,
            VOLUNTEER_SKILL_QUERY,
            contactId
        );
    }

    /**
     * One person's weekly availability, as the running user sees it.
     * @param contactId the person
     * @return the availability slots
     */
    public List<PW_Availability__c> selectAvailability(Id contactId) {
        return (List<PW_Availability__c>) readIfAllowed(PW_Availability__c.SObjectType, AVAILABILITY_QUERY, contactId);
    }

    /**
     * Binds for a per-person query.
     * @param contactId the person
     * @return the binds
     */
    public static Map<String, Object> personBinds(Id contactId) {
        return new Map<String, Object>{ 'contactId' => contactId, 'maxRows' => MAX_ROWS };
    }

    private static List<SObject> readIfAllowed(Schema.SObjectType objectType, String soql, Id contactId) {
        if (!objectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible()) {
            return new List<SObject>();
        }
        return Database.queryWithBinds(soql, personBinds(contactId), AccessLevel.USER_MODE);
    }
}
