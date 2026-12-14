/**
 * Mirrors event registrations to Campaign Members, for EventRegistration.syncCampaignMembers.
 * Each registrant gets one member on the event's Campaign, with the registration's status as the
 * member status, so running it again changes nothing. Registrations on events with no Campaign
 * are left out. Two queries and at most two saves, in user mode, for up to 200 registrations.
 */
public with sharing class PW_EventCampaignMemberSync {
    /** The most registrations one call may sync. */
    @TestVisible
    private static final Integer MAX_REGISTRATIONS = 200;
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';

    private final PW_EventRegistrationSetupSelector selector = new PW_EventRegistrationSetupSelector();

    /**
     * Creates or updates one Campaign Member per registrant on each event's Campaign.
     * @param registrationIds the registrations, at most 200
     * @return how many registrants are mirrored
     */
    public Integer sync(List<Id> registrationIds) {
        Set<Id> ids = registrationIds == null ? new Set<Id>() : new Set<Id>(registrationIds);
        ids.remove(null);
        if (ids.size() > MAX_REGISTRATIONS) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'At most ' + MAX_REGISTRATIONS + ' registrations a call');
        }
        if (ids.isEmpty() || !Schema.SObjectType.PW_Event__c.fields.PW_Campaign__c.isAccessible()) {
            return 0;
        }
        Map<String, CampaignMember> wanted = new Map<String, CampaignMember>();
        for (PW_Registration__c registration : selector.selectRegistrationsWithCampaign(ids)) {
            CampaignMember member = new CampaignMember(
                CampaignId = registration.PW_Event__r.PW_Campaign__c,
                ContactId = registration.PW_Registrant__c,
                Status = registration.PW_Status__c
            );
            wanted.put(keyOf(member), member);
        }
        Integer mirrored = wanted.size();
        save(wanted);
        return mirrored;
    }

    private void save(Map<String, CampaignMember> wanted) {
        Set<Id> campaignIds = new Set<Id>();
        Set<Id> contactIds = new Set<Id>();
        for (CampaignMember member : wanted.values()) {
            campaignIds.add(member.CampaignId);
            contactIds.add(member.ContactId);
        }
        List<CampaignMember> updates = new List<CampaignMember>();
        for (CampaignMember existing : selector.selectCampaignMembers(campaignIds, contactIds)) {
            CampaignMember member = wanted.remove(keyOf(existing));
            if (member != null && member.Status != existing.Status) {
                updates.add(new CampaignMember(Id = existing.Id, Status = member.Status));
            }
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.USER_MODE);
        }
        if (!wanted.isEmpty()) {
            Database.insert(wanted.values(), AccessLevel.USER_MODE);
        }
    }

    private static String keyOf(CampaignMember member) {
        return String.valueOf(member.CampaignId) + ':' + String.valueOf(member.ContactId);
    }
}
