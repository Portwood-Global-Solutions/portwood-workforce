/**
 * One badge given by hand to many people, for Recognition.awardBadge (REC-001). Saves in user mode.
 */
public inherited sharing class PW_RecognitionAwardsBadges {
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_VALIDATION = 'PW_Error_Validation';

    private final Id badgeId;
    private final Map<Id, PW_RecordResultDto> byContact = new Map<Id, PW_RecordResultDto>();

    /**
     * A gift of one badge.
     * @param badgeId the badge
     */
    public PW_RecognitionAwardsBadges(Id badgeId) {
        this.badgeId = badgeId;
    }

    /**
     * Gives the badge to each person who does not have it yet. One failed save does not stop
     * the others.
     * @param people the people the user can see, with the badge if they already have it
     */
    public void give(List<Contact> people) {
        List<PW_Volunteer_Badge__c> fresh = new List<PW_Volunteer_Badge__c>();
        for (Contact person : people) {
            List<PW_Volunteer_Badge__c> already = person.PW_Badges__r;
            if (already.isEmpty()) {
                fresh.add(
                    new PW_Volunteer_Badge__c(
                        PW_Contact__c = person.Id,
                        PW_Badge__c = badgeId,
                        PW_Earned_On__c = Date.today(),
                        PW_Given_By__c = UserInfo.getUserId()
                    )
                );
            } else {
                byContact.put(person.Id, outcome(already[0].Id, null));
            }
        }
        List<Database.SaveResult> saved = fresh.isEmpty()
            ? new List<Database.SaveResult>()
            : Database.insert(fresh, false, AccessLevel.USER_MODE);
        for (Integer index = 0; index < saved.size(); index++) {
            Id contactId = fresh[index].PW_Contact__c;
            byContact.put(
                contactId,
                saved[index].isSuccess() ? outcome(saved[index].getId(), null) : outcome(contactId, LABEL_VALIDATION)
            );
        }
    }

    /**
     * The result for one person asked; someone the user cannot see was not found.
     * @param contactId the person
     * @return the result
     */
    public PW_RecordResultDto resultFor(Id contactId) {
        return byContact.get(contactId) ?? outcome(contactId, LABEL_NOT_FOUND);
    }

    private PW_RecordResultDto outcome(Id recordId, String errorKey) {
        PW_RecordResultDto result = new PW_RecordResultDto();
        result.recordId = recordId;
        result.success = errorKey == null;
        result.errorKey = errorKey;
        return result;
    }
}
