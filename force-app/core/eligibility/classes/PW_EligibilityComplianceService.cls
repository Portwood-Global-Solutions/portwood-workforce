/**
 * The Compliance part of the Eligibility service: the green, amber, or red badge on each person,
 * with every requirement behind it. Staff calls read in user mode through
 * PW_EligibilityComplianceSelector; the portal's own-summary call reads through
 * PW_EligibilityComplianceSystem, limited to the signed-in person's Contact.
 *
 * Every active requirement a person meets on their own record counts: Waiver, Training,
 * Certification, and Background Check. Minimum Age and Skill depend on the shift or role, so
 * PW_EligibilityChecksService checks those. The rules are plain and deterministic:
 * - A Waiver requirement is met by a signature of any version in the same waiver series (any
 *   signature at all when it names no waiver).
 * - A Training requirement is met by a Training credential from its course (or with its credential
 *   name when it names no course, or any Training credential when it names neither).
 * - A Certification requirement is met by a credential with its credential name (or its own name).
 * - A Background Check requirement is met by a Clear check or a Background Check credential.
 * When several records fit, the best one wins: Met, then Expiring, Pending, Expired, Missing; on a
 * tie, the one that lasts longer. The badge is Red when a blocking requirement is Missing, Expired,
 * or still Pending; Amber when anything expires within the org's expiry reminder days or a
 * reminder-only requirement is not met; Green otherwise.
 *
 * Each record and each requirement is reduced to match keys once, so a call costs people times
 * requirements map lookups, not a scan of every record.
 */
public with sharing class PW_EligibilityComplianceService implements PW_IEligibilityComplianceService {
    public static final String TYPE_WAIVER = 'Waiver';
    public static final String TYPE_TRAINING = 'Training';
    public static final String TYPE_OUTSIDE_CARD = 'Certification';
    public static final String TYPE_BACKGROUND_CHECK = 'Background Check';

    public static final String BADGE_GREEN = 'Green';
    public static final String BADGE_AMBER = 'Amber';
    public static final String BADGE_RED = 'Red';

    public static final String STATE_MET = 'Met';
    public static final String STATE_EXPIRING = 'Expiring';
    public static final String STATE_PENDING = 'Pending';
    public static final String STATE_EXPIRED = 'Expired';
    public static final String STATE_MISSING = 'Missing';

    /** What the person does next, by requirement type. Screens turn the key into words and a link. */
    public static final Map<String, String> ACTION_KEYS = new Map<String, String>{
        TYPE_WAIVER => 'signWaiver',
        TYPE_TRAINING => 'takeCourse',
        TYPE_OUTSIDE_CARD => 'addCredential',
        TYPE_BACKGROUND_CHECK => 'startBackgroundCheck'
    };

    /** Most people in one call. */
    public static final Integer MAX_PEOPLE = 200;
    private static final Decimal DEFAULT_REMINDER_DAYS = 30;
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String CURRENT = 'Current';

    // Record statuses that mean the record counts now (subject to its date), or has run out.
    // Every other counted status (Pending, Requested, In Progress, and so on) is Pending.
    private static final Map<String, String> STATUS_STATES = new Map<String, String>{
        'Valid' => CURRENT,
        'Clear' => CURRENT,
        'Expired' => STATE_EXPIRED
    };

    private static final Set<String> NO_ACTION_STATES = new Set<String>{ STATE_MET, STATE_PENDING };

    // Higher is better: the best fitting record decides a requirement's state.
    private static final Map<String, Integer> STATE_RANK = new Map<String, Integer>{
        STATE_MISSING => 0,
        STATE_EXPIRED => 1,
        STATE_PENDING => 2,
        STATE_EXPIRING => 3,
        STATE_MET => 4
    };

    // The badge an item gives when it is blocking. A reminder-only item gives Amber at worst.
    private static final Map<String, String> BLOCKING_BADGES = new Map<String, String>{
        STATE_MET => BADGE_GREEN,
        STATE_EXPIRING => BADGE_AMBER,
        STATE_PENDING => BADGE_RED,
        STATE_EXPIRED => BADGE_RED,
        STATE_MISSING => BADGE_RED
    };
    private static final Map<String, Integer> BADGE_RANK = new Map<String, Integer>{
        BADGE_GREEN => 0,
        BADGE_AMBER => 1,
        BADGE_RED => 2
    };

    /**
     * The compliance badge and requirement list for each person the running user can see.
     * @param contactIds Contact ids, at most 200
     * @return one summary per person, in the order asked, leaving out people the user cannot see
     */
    public List<PW_ComplianceSummaryDto> getComplianceSummary(List<Id> contactIds) {
        Set<Id> asked = validPeople(contactIds);
        Map<Id, PW_ComplianceSummaryDto> byPerson = summarize(
            new PW_EligibilityComplianceSelector().selectForPeople(asked)
        );
        List<PW_ComplianceSummaryDto> summaries = new List<PW_ComplianceSummaryDto>();
        for (Id contactId : asked) {
            if (byPerson.containsKey(contactId)) {
                summaries.add(byPerson.get(contactId));
            }
        }
        return summaries;
    }

    /**
     * The signed-in person's own badge and to-dos.
     * @param identity the resolved portal identity
     * @return the person's summary
     */
    public PW_ComplianceSummaryDto getMyComplianceSummary(PW_Identity identity) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('A signed-in person with the self scope is needed');
        }
        ComplianceRecords records = new PW_EligibilityComplianceSystem().selectForPerson(identity.contactId);
        return summarize(records).get(identity.contactId);
    }

    /**
     * The records one summary call reads, filled by the selector (staff) or the system class
     * (portal): the people, the requirements, and every waiver signature, credential, and
     * background check that may meet them.
     */
    public class ComplianceRecords {
        public Set<Id> contactIds = new Set<Id>();
        public List<PW_Requirement__c> requirements = new List<PW_Requirement__c>();
        public List<SObject> evidence = new List<SObject>();
    }

    // One record that may meet a requirement, reduced to what the rules need.
    private class Evidence {
        String state;
        Date expiresOn;

        Evidence(String state, Date expiresOn) {
            this.state = state;
            this.expiresOn = expiresOn;
        }
    }

    private static Set<Id> validPeople(List<Id> contactIds) {
        if (contactIds == null || contactIds.isEmpty()) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Pick at least one person');
        }
        if (contactIds.size() > MAX_PEOPLE) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'More than ' + MAX_PEOPLE + ' people');
        }
        Set<Id> people = new Set<Id>();
        for (Id contactId : contactIds) {
            people.add(requireContactId(contactId));
        }
        return people;
    }

    private static Id requireContactId(Id contactId) {
        if (contactId == null || contactId.getSObjectType() != Contact.SObjectType) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Every Id must be a Contact');
        }
        return contactId;
    }

    private static Map<Id, PW_ComplianceSummaryDto> summarize(ComplianceRecords records) {
        Matcher matcher = new Matcher(records);
        Map<Id, PW_ComplianceSummaryDto> byPerson = new Map<Id, PW_ComplianceSummaryDto>();
        for (Id contactId : records.contactIds) {
            byPerson.put(contactId, summaryFor(contactId, records.requirements, matcher.bestByRequirement(contactId)));
        }
        return byPerson;
    }

    private static PW_ComplianceSummaryDto summaryFor(
        Id contactId,
        List<PW_Requirement__c> requirements,
        Map<Id, Evidence> best
    ) {
        PW_ComplianceSummaryDto summary = new PW_ComplianceSummaryDto();
        summary.contactId = contactId;
        summary.items = new List<PW_RequirementStatusDto>();
        summary.badge = BADGE_GREEN;
        for (PW_Requirement__c requirement : requirements) {
            PW_RequirementStatusDto item = itemFor(requirement, best.get(requirement.Id));
            summary.items.add(item);
            summary.badge = worseBadge(summary.badge, badgeFor(item));
            summary.nextExpiry = earlier(summary.nextExpiry, item);
        }
        return summary;
    }

    private static PW_RequirementStatusDto itemFor(PW_Requirement__c requirement, Evidence best) {
        PW_RequirementStatusDto item = new PW_RequirementStatusDto();
        item.requirementId = requirement.Id;
        item.requirementType = requirement.PW_Requirement_Type__c;
        item.name = requirement.Name;
        item.blocking = requirement.PW_Blocking__c;
        item.state = best?.state ?? STATE_MISSING;
        item.expiresOn = best?.expiresOn;
        // Met needs nothing, and Pending waits on staff or the provider, not the person.
        item.actionKey = NO_ACTION_STATES.contains(item.state) ? null : ACTION_KEYS.get(item.requirementType);
        return item;
    }

    // The matching rules: each record and each requirement reduced to match keys.
    private class Matcher {
        private final Date today = Date.today();
        private final Date soon = today.addDays(reminderDays());
        private final Map<Id, String> keyByRequirement = new Map<Id, String>();
        // The best record for each person and match key, keyed by Contact Id and match key.
        private final Map<String, Evidence> bestByPersonKey = new Map<String, Evidence>();

        Matcher(ComplianceRecords records) {
            for (PW_Requirement__c requirement : records.requirements) {
                keyByRequirement.put(requirement.Id, requirementKey(requirement));
            }
            for (SObject record : records.evidence) {
                keepBest((Id) record.get('PW_Contact__c'), recordKeys(record), evidenceFor(record));
            }
        }

        // For one person, the best record for each requirement (none when nothing fits).
        Map<Id, Evidence> bestByRequirement(Id contactId) {
            Map<Id, Evidence> best = new Map<Id, Evidence>();
            for (Id requirementId : keyByRequirement.keySet()) {
                best.put(requirementId, bestByPersonKey.get(contactId + '|' + keyByRequirement.get(requirementId)));
            }
            return best;
        }

        void keepBest(Id contactId, Set<String> keys, Evidence candidate) {
            for (String key : keys) {
                String personKey = contactId + '|' + key;
                if (isBetter(candidate, bestByPersonKey.get(personKey))) {
                    bestByPersonKey.put(personKey, candidate);
                }
            }
        }

        // A current record is Met, Expiring, or Expired by its date; other statuses map as given.
        Evidence evidenceFor(SObject record) {
            Date expiresOn = (Date) record.get('PW_Expires_On__c');
            String state = STATUS_STATES.get((String) record.get('PW_Status__c'));
            if (state == null) {
                return new Evidence(STATE_PENDING, expiresOn);
            }
            if (state == STATE_EXPIRED || (expiresOn != null && expiresOn < today)) {
                return new Evidence(STATE_EXPIRED, expiresOn);
            }
            if (expiresOn == null) {
                return new Evidence(STATE_MET, null);
            }
            return new Evidence(expiresOn <= soon ? STATE_EXPIRING : STATE_MET, expiresOn);
        }

        // Every requirement key a record can meet.
        Set<String> recordKeys(SObject record) {
            if (record instanceof PW_Waiver_Acceptance__c) {
                PW_Waiver_Acceptance__c waiver = (PW_Waiver_Acceptance__c) record;
                return new Set<String>{
                    'waiver',
                    'waiver:' + waiver.PW_Waiver_Template__c,
                    'waiver:' + waiver.PW_Waiver_Template__r?.PW_Series__c
                };
            }
            if (record instanceof PW_Background_Check__c) {
                return new Set<String>{ 'check' };
            }
            return qualificationKeys((PW_Qualification__c) record);
        }

        Set<String> qualificationKeys(PW_Qualification__c credential) {
            String name = normalized(credential.PW_Qualification_Name__c);
            Set<String> keys = new Set<String>{ 'card:' + name };
            if (credential.PW_Qualification_Type__c == TYPE_BACKGROUND_CHECK) {
                keys.add('check');
            }
            if (credential.PW_Qualification_Type__c == TYPE_TRAINING) {
                keys.addAll(new Set<String>{ 'training', 'training:' + credential.PW_Course__c, 'training:' + name });
            }
            return keys;
        }

        // The one key a requirement is met by.
        String requirementKey(PW_Requirement__c requirement) {
            String type = requirement.PW_Requirement_Type__c;
            if (type == TYPE_WAIVER) {
                return waiverKey(requirement);
            }
            if (type == TYPE_BACKGROUND_CHECK) {
                return 'check';
            }
            if (type == TYPE_TRAINING) {
                return trainingKey(requirement.PW_Course__c, normalized(requirement.PW_Qualification_Name__c));
            }
            return 'card:' + normalized(requirement.PW_Qualification_Name__c ?? requirement.Name);
        }

        String waiverKey(PW_Requirement__c requirement) {
            if (requirement.PW_Waiver_Template__c == null) {
                return 'waiver';
            }
            String series = requirement.PW_Waiver_Template__r?.PW_Series__c;
            return 'waiver:' + (series ?? String.valueOf(requirement.PW_Waiver_Template__c));
        }

        String trainingKey(Id courseId, String name) {
            if (courseId != null) {
                return 'training:' + courseId;
            }
            return String.isEmpty(name) ? 'training' : 'training:' + name;
        }

        String normalized(String name) {
            return (name ?? '').trim().toLowerCase();
        }

        Boolean isBetter(Evidence candidate, Evidence best) {
            if (best == null) {
                return true;
            }
            Integer candidateRank = STATE_RANK.get(candidate.state);
            Integer bestRank = STATE_RANK.get(best.state);
            if (candidateRank != bestRank) {
                return candidateRank > bestRank;
            }
            // Same state: the one that lasts longer wins, and no end date lasts longest.
            return best.expiresOn != null && (candidate.expiresOn == null || candidate.expiresOn > best.expiresOn);
        }
    }

    private static String badgeFor(PW_RequirementStatusDto item) {
        String badge = BLOCKING_BADGES.get(item.state);
        return badge == BADGE_RED && item.blocking != true ? BADGE_AMBER : badge;
    }

    private static String worseBadge(String current, String candidate) {
        return BADGE_RANK.get(candidate) > BADGE_RANK.get(current) ? candidate : current;
    }

    // The soonest end date among items that count now.
    private static Date earlier(Date current, PW_RequirementStatusDto item) {
        Boolean counts = STATE_RANK.get(item.state) > STATE_RANK.get(STATE_PENDING) && item.expiresOn != null;
        if (!counts || (current != null && current <= item.expiresOn)) {
            return current;
        }
        return item.expiresOn;
    }

    private static Integer reminderDays() {
        Decimal days = PW_Settings__mdt.getInstance('Default')?.PW_Expiry_Reminder_Days__c;
        return (days ?? DEFAULT_REMINDER_DAYS).intValue();
    }
}
