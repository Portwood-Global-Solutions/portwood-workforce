/**
 * The input and age rules of the Groups part of the Groups service: the shape of what callers send
 * (types, lengths, formats, list sizes), who counts as a minor, and when a group's leader joins it.
 *
 * A person younger than Age Needing a Guardian (Portwood Settings, default 18) is a minor. A child
 * younger than 13 can only be added to a group as a Minor.
 */
public inherited sharing class PW_GroupsGroupsRules {
    /** Member Type for the person who books for the group. */
    public static final String ROLE_LEADER = 'Leader';
    /** Member Type for an adult member. */
    public static final String ROLE_MEMBER = 'Member';
    /** Member Type for a minor, whose guardian signs for them. */
    public static final String ROLE_MINOR = 'Minor';
    /** The youngest age that may be added as anything but a Minor. */
    public static final Integer YOUNGEST_ACCOUNT_AGE = 13;

    private static final Set<String> ROLES = new Set<String>{ ROLE_LEADER, ROLE_MEMBER, ROLE_MINOR };
    private static final Set<String> KINDS = new Set<String>{
        'Family',
        'Company Team',
        'School',
        'Faith Group',
        'Community Group',
        'Other'
    };
    private static final Integer MAX_GROUP_NAME = 80;
    private static final Integer MAX_FIRST_NAME = 40;
    private static final Integer MAX_LAST_NAME = 80;
    private static final Integer MAX_EMAIL = 80;
    private static final Integer DEFAULT_GUARDIAN_AGE = 18;
    private static final String EMAIL_FORMAT = '[^@\\s]+@[^@\\s]+\\.[^@\\s]+';
    private static final String SETTINGS_RECORD = 'Default';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';

    @TestVisible
    private static Integer guardianAgeOverride;

    /**
     * Refuses a group draft that is missing a name or kind, or holds a wrong Id. The leader is optional
     * (A22), but one that is given must be a Contact Id.
     * @param draft the group draft
     */
    public static void checkDraft(PW_GroupDraftDto draft) {
        Boolean named = draft != null && fits(draft.name, MAX_GROUP_NAME);
        if (!named || !KINDS.contains(draft.kind) || !idsFit(draft)) {
            throw invalid('The group draft is incomplete or too long');
        }
    }

    /**
     * The Leader member a saved group needs: none when the group has no leader (A22) or the leader is
     * already one of its members, otherwise a new Leader member who joins today.
     * @param groupId the saved group
     * @param leaderContactId the group's leader, or null
     * @param memberContactIds the Contacts already in the group
     * @return the Group Member to save, or null when there is none
     */
    public static PW_Group_Member__c leaderMember(Id groupId, Id leaderContactId, Set<Id> memberContactIds) {
        if (leaderContactId == null || memberContactIds.contains(leaderContactId)) {
            return null;
        }
        return new PW_Group_Member__c(
            PW_Volunteer_Group__c = groupId,
            PW_Contact__c = leaderContactId,
            PW_Member_Type__c = ROLE_LEADER,
            PW_Joined_On__c = Date.today()
        );
    }

    /**
     * Refuses a member list that is empty, too long, or holds a person who is not valid.
     * @param members the people to add
     * @param maxItems the most people one call may add
     */
    public static void checkMembers(List<PW_MemberInputDto> members, Integer maxItems) {
        if (members == null || members.isEmpty() || members.size() > maxItems) {
            throw invalid('Between 1 and ' + maxItems + ' members are required');
        }
        for (PW_MemberInputDto member : members) {
            if (!validMember(member)) {
                throw invalid('A member is incomplete or not valid');
            }
        }
    }

    /**
     * Says whether an Id is given and is of the expected object.
     * @param value the Id
     * @param expected the object it must be
     * @return true when the Id fits
     */
    public static Boolean isIdOf(Id value, Schema.SObjectType expected) {
        return value != null && value.getSObjectType() == expected;
    }

    private static Boolean isBlankOrIdOf(Id value, Schema.SObjectType expected) {
        return value == null || value.getSObjectType() == expected;
    }

    /**
     * The Contact Ids the members name.
     * @param members the people to add
     * @return their Contact Ids
     */
    public static Set<Id> contactIdsOf(List<PW_MemberInputDto> members) {
        Set<Id> ids = new Set<Id>();
        for (PW_MemberInputDto member : members) {
            if (member.contactId != null) {
                ids.add(member.contactId);
            }
        }
        return ids;
    }

    /**
     * A person's age in whole years on a day.
     * @param birthdate the date of birth
     * @param onDay the day to count to
     * @return the age in whole years
     */
    public static Integer ageOn(Date birthdate, Date onDay) {
        Integer age = onDay.year() - birthdate.year();
        return birthdate.addYears(age) > onDay ? age - 1 : age;
    }

    /**
     * Says whether someone born on a day is younger than an age today.
     * @param birthdate the date of birth, or null
     * @param years the age
     * @return true when the birthdate is known and the person is younger
     */
    public static Boolean isUnder(Date birthdate, Integer years) {
        return birthdate != null && ageOn(birthdate, Date.today()) < years;
    }

    /**
     * Says whether someone born on a day is a minor: younger than Age Needing a Guardian.
     * @param birthdate the date of birth, or null
     * @return true for a minor
     */
    public static Boolean isMinor(Date birthdate) {
        return isUnder(birthdate, guardianAge());
    }

    /**
     * The Not Found error for a record outside the caller's reach, the same answer as for one that
     * does not exist (A21), so it tells nothing about the Id and never signs anyone out.
     * @param detail technical detail for logs
     * @return the exception to throw
     */
    public static PW_Exception notFound(String detail) {
        return new PW_Exception(detail).withLabelKey(LABEL_NOT_FOUND);
    }

    /**
     * The validation error with the plain-language "something needs a fix" message.
     * @param detail technical detail for logs
     * @return the exception to throw
     */
    public static PW_Exception invalid(String detail) {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
    }

    private static Integer guardianAge() {
        if (guardianAgeOverride != null) {
            return guardianAgeOverride;
        }
        Decimal configured = PW_Settings__mdt.getInstance(SETTINGS_RECORD)?.PW_Guardian_Age__c;
        return configured == null || configured < 1 ? DEFAULT_GUARDIAN_AGE : configured.intValue();
    }

    private static Boolean idsFit(PW_GroupDraftDto draft) {
        return isBlankOrIdOf(draft.leaderContactId, Contact.SObjectType) &&
            isBlankOrIdOf(draft.accountId, Account.SObjectType) &&
            isBlankOrIdOf(draft.groupId, PW_Volunteer_Group__c.SObjectType);
    }

    private static Boolean validMember(PW_MemberInputDto member) {
        if (member == null || !ROLES.contains(member.role) || member.birthdate > Date.today()) {
            return false;
        }
        return member.contactId == null ? validNewPerson(member) : isIdOf(member.contactId, Contact.SObjectType);
    }

    private static Boolean validNewPerson(PW_MemberInputDto member) {
        Boolean minorWithoutBirthdate = member.role == ROLE_MINOR && member.birthdate == null;
        Boolean validEmail =
            String.isBlank(member.email) ||
            (fits(member.email, MAX_EMAIL) && Pattern.matches(EMAIL_FORMAT, member.email.trim()));
        return !minorWithoutBirthdate &&
            validEmail &&
            fits(member.lastName, MAX_LAST_NAME) &&
            (String.isBlank(member.firstName) || fits(member.firstName, MAX_FIRST_NAME));
    }

    private static Boolean fits(String value, Integer maxLength) {
        return String.isNotBlank(value) && value.trim().length() <= maxLength;
    }
}
