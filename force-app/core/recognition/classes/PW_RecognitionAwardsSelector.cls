/**
 * Every query of the Recognition Awards part. Each query runs in user mode, so the running user's
 * object, field, and sharing access decide what comes back. Values always go in bind variables.
 */
public inherited sharing class PW_RecognitionAwardsSelector {
    private static final Integer MAX_MILESTONES = 1000;

    /**
     * Reads the people an award pass looks at.
     * @param contactIds the people
     * @return the Contacts the user can see, with first name and Volunteer Since
     */
    public List<Contact> people(Set<Id> contactIds) {
        return [
            SELECT Id, FirstName, PW_Volunteer_Since__c
            FROM Contact
            WHERE Id IN :contactIds
            WITH USER_MODE
            ORDER BY Id
        ];
    }

    /**
     * Reads the active milestones, smallest threshold first.
     * @return the milestones with their badge
     */
    public List<PW_Milestone__c> activeMilestones() {
        return [
            SELECT
                Id,
                Name,
                PW_Milestone_Type__c,
                PW_Threshold__c,
                PW_Badge__c,
                PW_Badge__r.PW_Active__c,
                PW_Thank_You_Note__c,
                PW_Email_Award__c
            FROM PW_Milestone__c
            WHERE PW_Active__c = TRUE
            WITH USER_MODE
            ORDER BY PW_Milestone_Type__c, PW_Threshold__c, Name
            LIMIT :MAX_MILESTONES
        ];
    }

    /**
     * Reads the milestones these people already reached.
     * @param contactIds the people
     * @return the Volunteer Milestones with Contact and Milestone
     */
    public List<PW_Volunteer_Milestone__c> reachedBy(Set<Id> contactIds) {
        return [
            SELECT Id, PW_Contact__c, PW_Milestone__c
            FROM PW_Volunteer_Milestone__c
            WHERE PW_Contact__c IN :contactIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads the badges these people already earned.
     * @param contactIds the people
     * @return the Volunteer Badges with Contact and Badge
     */
    public List<PW_Volunteer_Badge__c> earnedBy(Set<Id> contactIds) {
        return [
            SELECT Id, PW_Contact__c, PW_Badge__c
            FROM PW_Volunteer_Badge__c
            WHERE PW_Contact__c IN :contactIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads one active badge.
     * @param badgeId the badge
     * @return the badge, or null when it is gone, retired, or hidden from the user
     */
    public PW_Badge__c activeBadge(Id badgeId) {
        List<PW_Badge__c> badges = [
            SELECT Id
            FROM PW_Badge__c
            WHERE Id = :badgeId AND PW_Active__c = TRUE
            WITH USER_MODE
            LIMIT 1
        ];
        return badges.isEmpty() ? null : badges[0];
    }

    /**
     * Reads people with any Volunteer Badge they already have for one badge.
     * @param contactIds the people
     * @param badgeId the badge
     * @return the Contacts the user can see, each with its PW_Badges__r for that badge
     */
    public List<Contact> peopleWithBadge(Set<Id> contactIds, Id badgeId) {
        return [
            SELECT Id, (SELECT Id FROM PW_Badges__r WHERE PW_Badge__c = :badgeId LIMIT 1)
            FROM Contact
            WHERE Id IN :contactIds
            WITH USER_MODE
        ];
    }

    /**
     * Reads Volunteer Milestones for their certificates.
     * @param volunteerMilestoneIds the Volunteer Milestones
     * @return each with the person's name and the milestone's name and reach date
     */
    public List<PW_Volunteer_Milestone__c> forCertificates(Set<Id> volunteerMilestoneIds) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Contact__r.FirstName,
                PW_Contact__r.LastName,
                PW_Milestone__c,
                PW_Milestone__r.Name,
                PW_Reached_On__c
            FROM PW_Volunteer_Milestone__c
            WHERE Id IN :volunteerMilestoneIds
            WITH USER_MODE
            ORDER BY Id
        ];
    }
}
