/**
 * The rules only the portal group paths follow (red team RT-39 and RT-40): a new person may not take
 * an email any Contact uses, those refusals are limited per leader, and only an adult leader is made
 * the guardian of the minors they add. Staff paths do not use them.
 */
public inherited sharing class PW_GroupsGroupsPortalRules {
    private static final Integer TAKEN_EMAILS_PER_DAY = 5;
    private static final Integer DAY_SECONDS = 86400;
    private static final String TAKEN_EMAIL_RATE_KEY = 'grp:taken-email:contact:';
    private static final String LABEL_EMAIL_TAKEN = 'PW_Error_Idn_Email_Taken';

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
