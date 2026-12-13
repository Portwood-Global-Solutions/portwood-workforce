/**
 * The Views part of the Recognition service: a volunteer's milestones and badges for staff (in
 * user mode, through PW_RecognitionViewsSelector) and for the signed-in volunteer (through
 * PW_RecognitionViewsSystem, limited to the resolved Contact), recent awards, milestones reached in
 * a year, and the opt-in leaderboard. Reached through PW_RecognitionServices.views().
 */
public with sharing class PW_RecognitionViewsService implements PW_IRecognitionViewsService {
    /** Rank by lifetime hours; any other scope ranks by hours this year. */
    public static final String SCOPE_ALL_TIME = 'AllTime';
    /** Shown on the leaderboard. */
    public static final String CHOICE_SHOWN = 'Shown';
    /** Hidden from the leaderboard. */
    public static final String CHOICE_HIDDEN = 'Hidden';
    /** How many people the leaderboard lists. */
    public static final Integer LEADERBOARD_SIZE = 50;

    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_FEATURE_OFF = 'PW_Error_Feature_Off';
    private static final String SETTINGS_RECORD = 'Default';
    private static final Integer MAX_DAYS = 90;
    private static final Integer MIN_YEAR = 1900;
    private static final Integer MAX_YEAR = 4000;
    private static final Date LAST_DAY = Date.newInstance(MAX_YEAR, 12, 31);
    private static final List<Schema.SObjectType> RECOGNITION_OBJECTS = new List<Schema.SObjectType>{
        Contact.SObjectType,
        PW_Milestone__c.SObjectType,
        PW_Volunteer_Milestone__c.SObjectType,
        PW_Volunteer_Badge__c.SObjectType
    };

    @TestVisible
    private static Boolean leaderboardOnOverride;

    private final PW_RecognitionViewsSelector selector = new PW_RecognitionViewsSelector();

    /**
     * One volunteer's milestones and badges, for staff.
     * @param contactId the volunteer
     * @return the summary
     */
    public PW_RecognitionSummaryDto getRecognition(Id contactId) {
        Contact person = contactId == null || !canReadRecognition() ? null : selector.contactById(contactId);
        if (person == null) {
            throw new PW_Exception('No such Contact, or no access to recognition').withLabelKey(LABEL_NOT_FOUND);
        }
        Summary summary = new Summary(person);
        summary.addMilestones(selector.milestonesReachedBy(contactId));
        summary.addBadges(selector.badgesEarnedBy(contactId));
        return summary.finish(selector.activeHoursMilestones());
    }

    /**
     * Milestones reached in one calendar year, newest first.
     * @param query the year, and whether to leave out milestones that have a certificate
     * @return the reached milestones
     */
    public List<PW_ReachedMilestoneDto> listReachedMilestones(PW_ReachedMilestoneQueryDto query) {
        Integer year = query?.year;
        if (!inRange(year, MIN_YEAR, MAX_YEAR)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A year from 1900 to 4000 is needed');
        }
        Date fromDate = Date.newInstance(year, 1, 1);
        Date toDate = Date.newInstance(year, 12, 31);
        List<PW_Volunteer_Milestone__c> reached = query.withoutCertificateOnly == true
            ? selector.milestonesWithoutCertificateBetween(fromDate, toDate)
            : selector.milestonesReachedBetween(fromDate, toDate);
        Map<Id, PW_FileLinkDto> files = selector.certificateLinks(reached);
        List<PW_ReachedMilestoneDto> result = new List<PW_ReachedMilestoneDto>();
        for (PW_Volunteer_Milestone__c row : reached) {
            PW_ReachedMilestoneDto item = new PW_ReachedMilestoneDto();
            item.volunteerMilestoneId = row.Id;
            item.contactId = row.PW_Contact__c;
            item.contactName = row.PW_Contact__r.Name;
            item.milestoneName = row.PW_Milestone__r.Name;
            item.reachedOn = row.PW_Reached_On__c;
            item.certificate = files.get(row.Id);
            result.add(item);
        }
        return result;
    }

    /**
     * Milestones and badges given in the last few days, newest first.
     * @param days 1 to 90
     * @return the awards
     */
    public List<PW_RecentAwardDto> listRecentAwards(Integer days) {
        if (!inRange(days, 1, MAX_DAYS)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'days must be 1 to 90');
        }
        Date fromDate = Date.today().addDays(-days);
        List<PW_Volunteer_Milestone__c> milestones = selector.milestonesReachedBetween(fromDate, Date.today());
        Map<Id, PW_FileLinkDto> files = selector.certificateLinks(milestones);
        Map<String, PW_RecentAwardDto> byOrder = new Map<String, PW_RecentAwardDto>();
        for (PW_Volunteer_Milestone__c row : milestones) {
            PW_RecentAwardDto award = recentAward(row, row.PW_Reached_On__c, byOrder);
            award.awardName = row.PW_Milestone__r.Name;
            award.certificate = files.get(row.Id);
        }
        for (PW_Volunteer_Badge__c row : selector.badgesEarnedSince(fromDate)) {
            recentAward(row, row.PW_Earned_On__c, byOrder).awardName = row.PW_Badge__r.Name;
        }
        List<String> order = new List<String>(byOrder.keySet());
        order.sort();
        List<PW_RecentAwardDto> result = new List<PW_RecentAwardDto>();
        for (String key : order) {
            result.add(byOrder.get(key));
        }
        return result;
    }

    /**
     * The signed-in volunteer's milestones and badges.
     * @param identity the resolved portal identity
     * @return the summary, for the resolved Contact only
     */
    public PW_RecognitionSummaryDto getMyRecognition(PW_Identity identity) {
        Id contactId = signedInContact(identity);
        Contact person = PW_RecognitionViewsSystem.person(contactId);
        Summary summary = new Summary(person);
        summary.addMilestones(PW_RecognitionViewsSystem.myMilestones(contactId));
        summary.addBadges(PW_RecognitionViewsSystem.myBadges(contactId));
        return summary.finish(PW_RecognitionViewsSystem.hoursMilestones());
    }

    /**
     * The opt-in leaderboard. People who chose Hidden never appear. Names are first name and last
     * initial; no record Id or contact detail leaves the org. Equal hours share a rank.
     * @param identity the resolved portal identity
     * @param scope ThisYear or AllTime; anything else ranks this year
     * @return the entries, best first
     */
    public List<PW_LeaderboardEntryDto> getLeaderboard(PW_Identity identity, String scope) {
        Id me = signedInContact(identity);
        if (!leaderboardOn()) {
            throw new PW_Exception('The leaderboard is turned off').withLabelKey(LABEL_FEATURE_OFF);
        }
        return scope == SCOPE_ALL_TIME
            ? PW_RecognitionViewsSystem.leaderboardAllTime(me, LEADERBOARD_SIZE)
            : PW_RecognitionViewsSystem.leaderboardThisYear(me, LEADERBOARD_SIZE);
    }

    /**
     * Shows or hides the signed-in volunteer on the leaderboard. Changes only their own Contact.
     * @param identity the resolved portal identity
     * @param choice Shown or Hidden
     * @return the saved choice
     */
    public String setLeaderboardChoice(PW_Identity identity, String choice) {
        Id contactId = signedInContact(identity);
        if (choice != CHOICE_SHOWN && choice != CHOICE_HIDDEN) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'choice must be Shown or Hidden');
        }
        if (choice == CHOICE_SHOWN) {
            PW_RecognitionViewsSystem.showOnLeaderboard(contactId);
        } else {
            PW_RecognitionViewsSystem.hideFromLeaderboard(contactId);
        }
        return choice;
    }

    // Adds a recent award under a key that sorts newest first, then by record Id.
    private static PW_RecentAwardDto recentAward(SObject row, Date awardedOn, Map<String, PW_RecentAwardDto> byOrder) {
        Contact person = (Contact) row.getSObject('PW_Contact__r');
        PW_RecentAwardDto award = new PW_RecentAwardDto();
        award.contactId = person.Id;
        award.contactName = person.Name;
        award.awardedOn = awardedOn;
        byOrder.put(String.valueOf(awardedOn.daysBetween(LAST_DAY)).leftPad(8, '0') + row.Id, award);
        return award;
    }

    private static Boolean inRange(Integer value, Integer low, Integer high) {
        return value != null && value >= low && value <= high;
    }

    private static Boolean leaderboardOn() {
        if (leaderboardOnOverride != null) {
            return leaderboardOnOverride;
        }
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        return settings?.PW_Leaderboard_Enabled__c == true;
    }

    private static Id signedInContact(PW_Identity identity) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('A signed-in volunteer is needed');
        }
        return identity.contactId;
    }

    private static Boolean canReadRecognition() {
        for (Schema.SObjectType objectType : RECOGNITION_OBJECTS) {
            if (!objectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible()) {
                return false;
            }
        }
        return true;
    }

    /**
     * Builds a RecognitionSummary from a person's reached milestones and earned badges, and finds
     * the next hours milestone they have not reached.
     */
    private class Summary {
        private final PW_RecognitionSummaryDto dto = new PW_RecognitionSummaryDto();
        private final Decimal hours;
        private final Set<Id> reachedIds = new Set<Id>();

        /**
         * Starts a summary.
         * @param person the Contact with its lifetime hours
         */
        Summary(Contact person) {
            dto.contactId = person.Id;
            dto.milestones = new List<PW_MilestoneViewDto>();
            dto.badges = new List<PW_BadgeViewDto>();
            hours = person.PW_Lifetime_Hours__c == null ? 0 : person.PW_Lifetime_Hours__c;
        }

        /**
         * Adds reached milestones, in the order given.
         * @param rows Volunteer Milestones with their Milestone's fields
         */
        void addMilestones(List<PW_Volunteer_Milestone__c> rows) {
            for (PW_Volunteer_Milestone__c row : rows) {
                reachedIds.add(row.PW_Milestone__c);
                PW_MilestoneViewDto view = new PW_MilestoneViewDto();
                view.milestoneId = row.PW_Milestone__c;
                view.name = row.PW_Milestone__r.Name;
                view.reachedOn = row.PW_Reached_On__c;
                setThreshold(view, row.PW_Milestone__r.PW_Milestone_Type__c, row.PW_Milestone__r.PW_Threshold__c);
                dto.milestones.add(view);
            }
        }

        /**
         * Adds earned badges, in the order given.
         * @param rows Volunteer Badges with their Badge's fields
         */
        void addBadges(List<PW_Volunteer_Badge__c> rows) {
            for (PW_Volunteer_Badge__c row : rows) {
                PW_BadgeViewDto badge = new PW_BadgeViewDto();
                badge.badgeId = row.PW_Badge__c;
                badge.name = row.PW_Badge__r.Name;
                badge.description = row.PW_Badge__r.PW_Description__c;
                badge.iconKey = row.PW_Badge__r.PW_Icon_Name__c;
                badge.earnedOn = row.PW_Earned_On__c;
                dto.badges.add(badge);
            }
        }

        /**
         * Sets the next hours milestone above the person's hours that they have not reached.
         * @param hoursMilestones active hours milestones, lowest first
         * @return the summary
         */
        PW_RecognitionSummaryDto finish(List<PW_Milestone__c> hoursMilestones) {
            for (PW_Milestone__c milestone : hoursMilestones) {
                if (milestone.PW_Threshold__c > hours && !reachedIds.contains(milestone.Id)) {
                    dto.nextMilestoneName = milestone.Name;
                    dto.hoursToNext = milestone.PW_Threshold__c - hours;
                    break;
                }
            }
            return dto;
        }

        private void setThreshold(PW_MilestoneViewDto view, String milestoneType, Decimal threshold) {
            Integer whole = threshold?.intValue();
            switch on milestoneType {
                when 'Hours' {
                    view.thresholdHours = threshold;
                }
                when 'Shifts' {
                    view.thresholdShifts = whole;
                }
                when 'First Shift' {
                    view.thresholdShifts = 1;
                }
                when 'Years' {
                    view.thresholdYears = whole;
                }
            }
        }
    }
}
