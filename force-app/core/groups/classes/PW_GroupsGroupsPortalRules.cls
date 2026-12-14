/**
 * The rules only the portal group paths follow (red team RT-39 to RT-44): a new person may not take
 * an email any Contact uses, and those refusals are limited per leader; only an adult leader is made
 * the guardian of the minors they add; every new person needs a birthdate; the role is Member or
 * Minor; and calls that make new people are limited per leader. Staff paths do not use them.
 */
public inherited sharing class PW_GroupsGroupsPortalRules {
    private static final Integer TAKEN_EMAILS_PER_DAY = 5;
    private static final Integer DAY_SECONDS = 86400;
    private static final String TAKEN_EMAIL_RATE_KEY = 'grp:taken-email:contact:';
    private static final String LABEL_EMAIL_TAKEN = 'PW_Error_Grp_Email_Taken';
    private static final String LABEL_BIRTHDATE_NEEDED = 'PW_Error_Grp_Birthdate_Needed';
    private static final Integer NEW_PEOPLE_CALLS_PER_DAY = 10;
    @TestVisible
    private static final String NEW_PEOPLE_RATE_KEY = 'grp:new-people:contact:';

    /**
     * Refuses what only staff may do or skip: the role Leader (only staff name a group's leader,
     * through saveGroup), and a new person with no birthdate, so the under-13 and guardian rules
     * always apply (RT-43, RT-44).
     * @param members the people to add, already checked by PW_GroupsGroupsRules.checkMembers
     */
    public static void checkMembers(List<PW_MemberInputDto> members) {
        for (PW_MemberInputDto member : members) {
            if (member.role == PW_GroupsGroupsRules.ROLE_LEADER) {
                throw PW_GroupsGroupsRules.invalid('Only staff name a group\'s leader');
            }
        }
        for (PW_MemberInputDto member : members) {
            if (member.contactId == null && member.birthdate == null) {
                throw PW_Exception.validation(LABEL_BIRTHDATE_NEEDED, 'A new person needs a birthdate');
            }
        }
    }

    /**
     * Counts a call that makes new people against the leader's day, 10 a day (at most 200 new
     * people), after every other check has passed (RT-42).
     * @param leaderId the signed-in leader's Contact
     */
    public static void countNewPeople(Id leaderId) {
        PW_RateLimiter.check(NEW_PEOPLE_RATE_KEY + leaderId, NEW_PEOPLE_CALLS_PER_DAY, DAY_SECONDS);
    }

    /**
     * Says whether a group's leader may be made the guardian of the minors they add: an adult, so
     * no Birthdate under Age Needing a Guardian and no Guardian of their own. A leader with no
     * Birthdate on file counts as an adult, as every other rule treats a blank Birthdate.
     * @param leader the leader's Contact, with Birthdate and PW_Guardian__c
     * @return true when the leader is an adult
     */
    public static Boolean isAdultLeader(Contact leader) {
        return leader != null && leader.PW_Guardian__c == null && !PW_GroupsGroupsRules.isMinor(leader.Birthdate);
    }

    /**
     * Says whether an existing person counts as a minor for want of a Birthdate: one whose Guardian
     * is set (RT-43).
     * @param person the Contact, with Birthdate and PW_Guardian__c
     * @return true when they have no Birthdate and a Guardian
     */
    public static Boolean isWardWithNoBirthdate(Contact person) {
        return person.Id != null && person.Birthdate == null && person.PW_Guardian__c != null;
    }

    /**
     * Refuses new people whose email any Contact uses (the leader's own included) or who share one
     * email in the call, before anything is saved. Every call that names an email locks and saves the
     * leader's own bucket, so a used and an unused email do the same work. Each refusal counts, 5 a
     * day; past that, every call that names an email answers Rate Limited for the rest of the day, so
     * the answers stop telling which emails are in use.
     * @param leaderId the signed-in leader's Contact
     * @param members the people to add, already checked
     */
    public static void refuseTakenEmails(Id leaderId, List<PW_MemberInputDto> members) {
        List<String> emails = newPeopleEmails(members);
        if (emails.isEmpty()) {
            return;
        }
        Set<String> distinct = new Set<String>(emails);
        Boolean taken = PW_GroupsGroupsSystem.anyContactUses(distinct) || distinct.size() < emails.size();
        PW_RateLimiter.Rule rule = new PW_RateLimiter.Rule(
            TAKEN_EMAIL_RATE_KEY + leaderId,
            TAKEN_EMAILS_PER_DAY,
            DAY_SECONDS
        );
        if (!taken) {
            rule.countNothing();
        }
        if (!PW_RateLimiter.tryAcquire(new List<PW_RateLimiter.Rule>{ rule }).get(rule.key)) {
            throw PW_Exception.rateLimited('Too many emails in use asked about today');
        }
        if (taken) {
            throw PW_Exception.validation(LABEL_EMAIL_TAKEN, 'A new person\'s email is already in use');
        }
    }

    // The emails of the new people in a call, normalized, repeats kept.
    private static List<String> newPeopleEmails(List<PW_MemberInputDto> members) {
        List<String> emails = new List<String>();
        for (PW_MemberInputDto member : members) {
            if (member.contactId == null && String.isNotBlank(member.email)) {
                emails.add(PW_Digest.normalizeEmail(member.email));
            }
        }
        return emails;
    }
}
