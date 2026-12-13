/**
 * Sets Thanked (PW_Notified__c) on Volunteer Milestones once their thank-you was accepted for sending.
 * Without sharing and in system mode because Thanked is system managed: no permission set may edit
 * it, so only Portwood sets it. It changes that one field on records the award pass just inserted in
 * user mode, and nothing else.
 */
public without sharing class PW_RecognitionAwardsSystem {
    /**
     * Marks these Volunteer Milestones Thanked.
     * @param volunteerMilestoneIds the Volunteer Milestones whose thank-you was sent
     */
    public static void markThanked(Set<Id> volunteerMilestoneIds) {
        List<PW_Volunteer_Milestone__c> thanked = new List<PW_Volunteer_Milestone__c>();
        for (Id volunteerMilestoneId : volunteerMilestoneIds) {
            thanked.add(new PW_Volunteer_Milestone__c(Id = volunteerMilestoneId, PW_Notified__c = true));
        }
        if (!thanked.isEmpty()) {
            Database.update(thanked, AccessLevel.SYSTEM_MODE);
        }
    }
}
