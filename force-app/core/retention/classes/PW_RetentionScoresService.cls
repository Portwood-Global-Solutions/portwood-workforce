/**
 * The Scores part of the Retention service: reliability and lapse risk, the Active and Inactive
 * lifecycle, nudges to lapsed volunteers, and donor flags. Every number in the formulas is a
 * Portwood Setting (see score/contracts/retention.yaml). Every read and write runs in user mode,
 * through PW_RetentionScoresSelector for reads; the jobs run as the admin who scheduled them.
 * Reached through PW_RetentionServices.scores().
 */
public with sharing class PW_RetentionScoresService implements PW_IRetentionScoresService {
    /** The nudge templates sendNudges sends. */
    public static final Set<String> NUDGES = new Set<String>{ 'PW_We_Miss_You', 'PW_New_Shifts_Nudge' };

    private static final String HIGH = 'High';
    private static final String MEDIUM = 'Medium';
    private static final String LOW = 'Low';
    private static final String ACTIVE = 'Active';
    private static final String INACTIVE = 'Inactive';
    private static final List<String> RISK_ORDER = new List<String>{ LOW, MEDIUM, HIGH };
    private static final List<String> SOURCES = new List<String>{ 'Portwood', 'NPSP', 'Nonprofit Cloud' };
    private static final Integer DEFAULT_LIMIT = 50;
    private static final Integer MAX_NOTE = 2000;
    private static final Integer TOO_MANY = PW_RetentionScoresSelector.PAGE;

    @TestVisible
    private static PW_Settings__mdt settingsOverride;

    private final PW_RetentionScoresSelector selector = new PW_RetentionScoresSelector();

    /**
     * Volunteers at or above a lapse risk, with a suggested nudge each.
     * @param filter the minimum risk, programs, chapter, and how many
     * @return the volunteers, highest risk first
     */
    public List<PW_VolunteerRiskDto> listAtRiskVolunteers(PW_RiskFilterDto filter) {
        Integer floor = RISK_ORDER.indexOf(filter?.minimumRisk ?? MEDIUM);
        Integer limitCount = filter?.limitCount ?? DEFAULT_LIMIT;
        if (floor < 0 || limitCount < 1 || limitCount > TOO_MANY) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'A risk filter needs a lapse risk and 1 to 200 people'
            );
        }
        Set<String> risks = new Set<String>();
        for (Integer index = floor; index < RISK_ORDER.size(); index++) {
            risks.add(RISK_ORDER[index]);
        }
        filter.limitCount = limitCount;
        List<Contact> people = selector.atRisk(risks, filter);
        Rules rules = new Rules(settings(), Date.today());
        Map<Id, Integer> cancellations = selector.cancellationsSince(
            new Map<Id, Contact>(people).keySet(),
            rules.windowStart
        );
        List<PW_VolunteerRiskDto> result = new List<PW_VolunteerRiskDto>();
        for (Contact person : people) {
            result.add(riskOf(person, rules, cancellations.get(person.Id) ?? 0));
        }
        return result;
    }

    /**
     * Computes and saves reliability, lapse risk, no-shows, and last shift date for some people.
     * @param contactIds up to 200 people
     * @return how many people were scored
     */
    public Integer scoreVolunteers(List<Id> contactIds) {
        Set<Id> ids = idsOf(contactIds);
        if (ids.isEmpty()) {
            return 0;
        }
        Rules rules = new Rules(settings(), Date.today());
        Map<Id, Tally> tallies = new Map<Id, Tally>();
        for (Id contactId : ids) {
            tallies.put(contactId, new Tally());
        }
        for (PW_Assignment__c row : selector.countedSince(ids, rules.windowStart)) {
            tallies.get(row.PW_Contact__c).add(row, rules.cutoffHours);
        }
        Map<Id, Datetime> lastShift = selector.lastCompletedShift(ids);
        Map<Id, Date> lastEntry = selector.lastTimeEntry(ids);
        List<Contact> changes = new List<Contact>();
        for (Id contactId : ids) {
            Tally tally = tallies.get(contactId);
            Date lastServed = latest(lastShift.get(contactId)?.date(), lastEntry.get(contactId));
            Integer score = tally.score();
            changes.add(
                new Contact(
                    Id = contactId,
                    PW_Reliability_Score__c = score,
                    PW_No_Show_Count__c = tally.noShows,
                    PW_Last_Shift_Date__c = lastServed,
                    PW_Lapse_Risk__c = rules.lapseRisk(score, lastServed)
                )
            );
        }
        Database.update(changes, AccessLevel.USER_MODE);
        return changes.size();
    }

    /**
     * Moves Active volunteers whose last shift is longer ago than Days Until Lapsed to Inactive, and
     * Inactive volunteers with a shift since then back to Active. Prospects, applicants, and Do Not
     * Place are never touched.
     * @param asOf the day to measure from
     * @return how many moved each way, up to 2,000 each per pass
     */
    public PW_LifecycleResultDto runLifecycle(Date asOf) {
        Rules rules = new Rules(settings(), asOf ?? Date.today());
        List<Contact> changes = new List<Contact>();
        for (Contact person : selector.lapsedActive(rules.lapsedBefore)) {
            changes.add(new Contact(Id = person.Id, PW_Volunteer_Status__c = INACTIVE));
        }
        Integer inactivated = changes.size();
        for (Contact person : selector.returnedInactive(rules.lapsedBefore)) {
            changes.add(new Contact(Id = person.Id, PW_Volunteer_Status__c = ACTIVE));
        }
        if (!changes.isEmpty()) {
            Database.update(changes, AccessLevel.USER_MODE);
        }
        PW_LifecycleResultDto result = new PW_LifecycleResultDto();
        result.inactivated = inactivated;
        result.reactivated = changes.size() - inactivated;
        return result;
    }

    /**
     * Sends a nudge template, with an optional personal note, to people who opted in to news email,
     * and stamps Last Nudged On for each person reached. Others get a result that says why.
     * @param request up to 200 people, the template, and the note
     * @return one result per person, in the order given
     */
    public List<PW_RecordResultDto> sendNudges(PW_NudgeRequestDto request) {
        List<Id> asked = request?.contactIds ?? new List<Id>();
        if (asked.size() > TOO_MANY) {
            throw new PW_Exception('More than 200 people').withLabelKey('PW_Error_Too_Many');
        }
        Boolean valid =
            !asked.isEmpty() &&
            NUDGES.contains(request.templateKey) &&
            (request.personalNote ?? '').length() <= MAX_NOTE;
        if (!valid) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A nudge needs people and a nudge template');
        }
        Nudge nudge = new Nudge(request, selector.nudgeTargets(idsOf(asked)));
        if (nudge.sends.isEmpty()) {
            throw new PW_Exception('No one can be reached').withLabelKey('PW_Error_Msg_No_Recipients');
        }
        return nudge.send(asked);
    }

    /**
     * Flags people who also give, from received Portwood gifts or, when installed, won NPSP
     * donations or paid Nonprofit Cloud gifts, read dynamically.
     * @param contactIds up to 200 people
     * @return one flag per person
     */
    public List<PW_DonorFlagDto> refreshDonorFlags(List<Id> contactIds) {
        Set<Id> ids = idsOf(contactIds);
        Map<String, Map<Id, Date>> bySource = ids.isEmpty()
            ? new Map<String, Map<Id, Date>>()
            : selector.lastGiftBySource(ids);
        List<PW_DonorFlagDto> result = new List<PW_DonorFlagDto>();
        List<Contact> changes = new List<Contact>();
        for (Id contactId : ids) {
            PW_DonorFlagDto flag = flagFor(contactId, bySource);
            result.add(flag);
            changes.add(new Contact(Id = contactId, PW_Is_Donor__c = flag.donor));
        }
        if (!changes.isEmpty()) {
            Database.update(changes, AccessLevel.USER_MODE);
        }
        return result;
    }

    // The first source with a gift wins: Portwood, then NPSP, then Nonprofit Cloud.
    private static PW_DonorFlagDto flagFor(Id contactId, Map<String, Map<Id, Date>> bySource) {
        PW_DonorFlagDto flag = new PW_DonorFlagDto();
        flag.contactId = contactId;
        flag.source = 'None';
        for (String source : SOURCES) {
            Date last = bySource.get(source)?.get(contactId);
            if (last != null) {
                flag.source = source;
                flag.lastGiftDate = last;
                break;
            }
        }
        flag.donor = flag.lastGiftDate != null;
        return flag;
    }

    private static Set<Id> idsOf(List<Id> contactIds) {
        Set<Id> ids = new Set<Id>(contactIds ?? new List<Id>());
        ids.remove(null);
        if (ids.size() > TOO_MANY) {
            throw new PW_Exception('More than 200 people').withLabelKey('PW_Error_Too_Many');
        }
        return ids;
    }

    // Nulls sort first, so the later of two dates, or the one that is set, ends up last.
    private static Date latest(Date first, Date second) {
        List<Date> both = new List<Date>{ first, second };
        both.sort();
        return both[1];
    }

    private static PW_VolunteerRiskDto riskOf(Contact person, Rules rules, Integer cancellations) {
        PW_VolunteerRiskDto risk = new PW_VolunteerRiskDto();
        risk.contactId = person.Id;
        risk.name = person.Name;
        risk.reliabilityScore = person.PW_Reliability_Score__c?.intValue();
        risk.reliabilityTier = rules.tier(risk.reliabilityScore);
        risk.lapseRisk = person.PW_Lapse_Risk__c;
        risk.lastServedOn = person.PW_Last_Shift_Date__c;
        risk.lastNudgedOn = person.PW_Last_Nudged_On__c?.date();
        risk.noShows = person.PW_No_Show_Count__c?.intValue() ?? 0;
        risk.cancellations = cancellations;
        risk.suggestedNudgeKey = person.PW_Lapse_Risk__c == HIGH ? 'PW_We_Miss_You' : 'PW_New_Shifts_Nudge';
        return risk;
    }

    private static PW_Settings__mdt settings() {
        return settingsOverride ?? PW_Settings__mdt.getInstance('Default') ?? new PW_Settings__mdt();
    }

    /**
     * The formulas, with their numbers from Portwood Settings.
     */
    private class Rules {
        final Integer windowDays;
        final Integer cutoffHours;
        final Integer reliableAt;
        final Integer atRiskBelow;
        final Integer lapseDays;
        final Date today;
        final Datetime windowStart;
        final Date lapsedBefore;

        /**
         * Reads the numbers, with the documented defaults.
         * @param settings Portwood Settings
         * @param today the day to measure from
         */
        Rules(PW_Settings__mdt settings, Date today) {
            windowDays = settings.PW_Reliability_Window_Days__c?.intValue() ?? 180;
            cutoffHours = settings.PW_Cancel_Cutoff_Hours__c?.intValue() ?? 24;
            reliableAt = settings.PW_Reliable_Percent__c?.intValue() ?? 90;
            atRiskBelow = settings.PW_At_Risk_Percent__c?.intValue() ?? 70;
            lapseDays = settings.PW_Lapse_Days__c?.intValue() ?? 120;
            this.today = today;
            windowStart = Datetime.newInstance(today.addDays(-windowDays), Time.newInstance(0, 0, 0, 0));
            lapsedBefore = today.addDays(-lapseDays);
        }

        /**
         * The tier for a score.
         * @param score 0 to 100, or null
         * @return Reliable, Steady, At Risk, or null
         */
        String tier(Integer score) {
            if (score == null) {
                return null;
            }
            if (score >= reliableAt) {
                return 'Reliable';
            }
            return score < atRiskBelow ? 'At Risk' : 'Steady';
        }

        /**
         * Lapse risk from recency and tier.
         * @param score the reliability score, or null
         * @param lastServed the last shift date, or null
         * @return High, Medium, or Low
         */
        String lapseRisk(Integer score, Date lastServed) {
            // Someone who never served has no recency to measure, only a tier.
            Integer days = lastServed == null ? 0 : lastServed.daysBetween(today);
            String tierNow = tier(score);
            if (days * 4 >= lapseDays * 3 || tierNow == 'At Risk') {
                return HIGH;
            }
            if (days * 2 >= lapseDays || tierNow == 'Steady') {
                return MEDIUM;
            }
            return LOW;
        }
    }

    /**
     * One person's counted assignments in the window.
     */
    private class Tally {
        Integer completed = 0;
        Integer noShows = 0;
        Integer lateCancels = 0;

        /**
         * Counts one assignment; a cancellation counts only when it came inside the cutoff.
         * @param row the assignment with its shift's start
         * @param cutoffHours Cancel Cutoff (Hours Before)
         */
        void add(PW_Assignment__c row, Integer cutoffHours) {
            if (row.PW_Status__c == 'Completed') {
                completed++;
            } else if (row.PW_Status__c == 'No Show') {
                noShows++;
            } else if (isLate(row.PW_Cancelled_On__c, row.PW_Shift__r.PW_Start__c, cutoffHours)) {
                lateCancels++;
            }
        }

        private Boolean isLate(Datetime cancelledOn, Datetime starts, Integer cutoffHours) {
            return cancelledOn != null && starts != null && cancelledOn.addHours(cutoffHours) > starts;
        }

        /**
         * 100 times Completed over Completed, No Show, and late-cancelled; blank with none.
         * @return the score, or null
         */
        Integer score() {
            Integer counted = completed + noShows + lateCancels;
            return counted == 0 ? null : Math.round(100.0 * completed / counted);
        }
    }

    /**
     * One nudge send: who can be reached, and the sends for them.
     */
    private inherited sharing class Nudge {
        final Map<Id, Contact> people;
        final List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();

        /**
         * Builds a send for each person who opted in to news email and has an address.
         * @param request the nudge request
         * @param people the people by Id
         */
        Nudge(PW_NudgeRequestDto request, Map<Id, Contact> people) {
            this.people = people;
            Map<String, String> values = new Map<String, String>{
                'personalNote' => request.personalNote ?? '',
                'findLink' => PW_PortalAddress.baseUrl() ?? ''
            };
            for (Contact person : people.values()) {
                if (reachable(person)) {
                    PW_TemplatedSendDto send = new PW_TemplatedSendDto();
                    send.contactId = person.Id;
                    send.templateKey = request.templateKey;
                    send.mergeValues = values;
                    sends.add(send);
                }
            }
        }

        private Boolean reachable(Contact person) {
            return person.PW_Email_Opt_In__c && !person.HasOptedOutOfEmail && String.isNotBlank(person.Email);
        }

        /**
         * Sends, stamps Last Nudged On for each person reached, and answers in the order asked.
         * @param asked the people, in the order given
         * @return one result per person
         */
        List<PW_RecordResultDto> send(List<Id> asked) {
            Map<Id, PW_RecordResultDto> byContact = new Map<Id, PW_RecordResultDto>();
            List<PW_RecordResultDto> sent = PW_MessagingServices.sends().sendTemplated(sends);
            List<Contact> reached = new List<Contact>();
            for (Integer index = 0; index < sends.size(); index++) {
                PW_RecordResultDto result = sent[index];
                result.recordId = sends[index].contactId;
                byContact.put(result.recordId, result);
                if (result.success == true) {
                    reached.add(new Contact(Id = result.recordId, PW_Last_Nudged_On__c = Datetime.now()));
                }
            }
            if (!reached.isEmpty()) {
                Database.update(reached, AccessLevel.USER_MODE);
            }
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (Id contactId : asked) {
                results.add(byContact.get(contactId) ?? skipped(contactId));
            }
            return results;
        }

        private PW_RecordResultDto skipped(Id contactId) {
            PW_RecordResultDto result = new PW_RecordResultDto();
            result.recordId = contactId;
            result.success = false;
            result.errorKey = people.containsKey(contactId)
                ? 'PW_Error_Msg_No_Recipients'
                : PW_Exception.LABEL_NOT_AUTHORIZED;
            return result;
        }
    }
}
