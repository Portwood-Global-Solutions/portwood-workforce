/**
 * One award pass of Recognition.evaluateAwards (REC-001): what each person already has, what they
 * have reached, and what is new. Writes are user-mode DML; only the Thanked stamp goes through
 * PW_RecognitionAwardsSystem.
 */
public inherited sharing class PW_RecognitionAwardsPass {
    private static final String TEMPLATE_REACHED = 'PW_Milestone_Reached';
    private static final String TYPE_FIRST_SHIFT = 'First Shift';

    /** The people the pass looks at, by Contact Id. */
    public final Map<Id, Contact> people;
    /** One result per person, by Contact Id. */
    public final Map<Id, PW_AwardResultDto> results = new Map<Id, PW_AwardResultDto>();
    private final Map<Id, PW_HoursTotalsDto> totals = new Map<Id, PW_HoursTotalsDto>();
    private final Set<String> had = new Set<String>();
    private final List<PW_Volunteer_Milestone__c> milestones = new List<PW_Volunteer_Milestone__c>();
    private final List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
    private final List<PW_Volunteer_Badge__c> badges = new List<PW_Volunteer_Badge__c>();

    /**
     * Starts a pass with an empty result for each person.
     * @param found the people the user can see
     */
    public PW_RecognitionAwardsPass(List<Contact> found) {
        people = new Map<Id, Contact>(found);
        for (Contact person : found) {
            PW_AwardResultDto result = new PW_AwardResultDto();
            result.contactId = person.Id;
            result.milestoneIds = new List<Id>();
            result.badgeIds = new List<Id>();
            results.put(person.Id, result);
        }
    }

    /**
     * Learns each person's totals and what they already have.
     * @param hours the hours totals
     * @param reached the milestones already reached
     * @param earned the badges already earned
     */
    public void know(
        List<PW_HoursTotalsDto> hours,
        List<PW_Volunteer_Milestone__c> reached,
        List<PW_Volunteer_Badge__c> earned
    ) {
        List<PW_HoursTotalsDto> answered = hours ?? new List<PW_HoursTotalsDto>();
        for (PW_HoursTotalsDto total : answered) {
            totals.put(total.contactId, total);
        }
        for (PW_Volunteer_Milestone__c row : reached) {
            had.add('' + row.PW_Contact__c + row.PW_Milestone__c);
        }
        for (PW_Volunteer_Badge__c row : earned) {
            had.add('' + row.PW_Contact__c + row.PW_Badge__c);
        }
    }

    /**
     * Gives each person every active milestone they reached and do not have yet.
     * @param active the active milestones
     */
    public void consider(List<PW_Milestone__c> active) {
        for (Contact person : people.values()) {
            considerFor(person, active);
        }
    }

    private void considerFor(Contact person, List<PW_Milestone__c> active) {
        for (PW_Milestone__c milestone : active) {
            Decimal need = milestone.PW_Milestone_Type__c == TYPE_FIRST_SHIFT ? 1 : milestone.PW_Threshold__c;
            Boolean isNew = !had.contains('' + person.Id + milestone.Id);
            if (isNew && need > 0 && progress(person, milestone.PW_Milestone_Type__c) >= need) {
                give(person, milestone);
            }
        }
    }

    private Decimal progress(Contact person, String type) {
        PW_HoursTotalsDto total = totals.get(person.Id) ?? new PW_HoursTotalsDto();
        switch on type {
            when 'Hours' {
                return total.lifetimeHours ?? 0;
            }
            when 'Years' {
                return yearsSince(person.PW_Volunteer_Since__c);
            }
            when else {
                return total.shiftsCompleted ?? 0;
            }
        }
    }

    private void give(Contact person, PW_Milestone__c milestone) {
        PW_AwardResultDto result = results.get(person.Id);
        milestones.add(
            new PW_Volunteer_Milestone__c(
                PW_Contact__c = person.Id,
                PW_Milestone__c = milestone.Id,
                PW_Reached_On__c = Date.today()
            )
        );
        result.milestoneIds.add(milestone.Id);
        PW_TemplatedSendDto send = sendTo(person.Id, TEMPLATE_REACHED, null);
        send.mergeValues.put('firstName', person.FirstName ?? '');
        send.mergeValues.put('milestoneName', milestone.Name);
        send.mergeValues.put('thankYouNote', milestone.PW_Thank_You_Note__c ?? '');
        sends.add(send);
        Id badgeId = milestone.PW_Badge__r?.PW_Active__c == true ? milestone.PW_Badge__c : null;
        if (badgeId != null && had.add('' + person.Id + badgeId)) {
            badges.add(
                new PW_Volunteer_Badge__c(
                    PW_Contact__c = person.Id,
                    PW_Badge__c = badgeId,
                    PW_Earned_On__c = Date.today()
                )
            );
            result.badgeIds.add(badgeId);
        }
    }

    /**
     * Saves the new milestones and badges, sends a thank-you for each milestone, and marks
     * Thanked the ones whose send was accepted.
     */
    public void save() {
        if (milestones.isEmpty()) {
            return;
        }
        Database.insert(milestones, AccessLevel.USER_MODE);
        if (!badges.isEmpty()) {
            Database.insert(badges, AccessLevel.USER_MODE);
        }
        for (Integer index = 0; index < sends.size(); index++) {
            sends[index].relatedRecordId = milestones[index].Id;
        }
        List<PW_RecordResultDto> sent = PW_MessagingServices.sends().sendTemplated(sends);
        Set<Id> thanked = new Set<Id>();
        for (Integer index = 0; index < sent.size(); index++) {
            if (sent[index].success == true) {
                thanked.add(milestones[index].Id);
            }
        }
        PW_RecognitionAwardsSystem.markThanked(thanked);
    }

    private static PW_TemplatedSendDto sendTo(Id contactId, String templateKey, Id relatedRecordId) {
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.contactId = contactId;
        send.templateKey = templateKey;
        send.relatedRecordId = relatedRecordId;
        send.mergeValues = new Map<String, String>();
        return send;
    }

    // Whole years since a date, counting a year only once its anniversary has come.
    private static Integer yearsSince(Date since) {
        if (since == null) {
            return 0;
        }
        Date today = Date.today();
        Date anniversary = Date.newInstance(today.year(), since.month(), since.day());
        return today.year() - since.year() - (anniversary > today ? 1 : 0);
    }
}
