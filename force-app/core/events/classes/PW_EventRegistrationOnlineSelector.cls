/**
 * User-mode reads for the event waitlist when staff or a system job fill freed spots: events with
 * their spot limits, and the registrations that hold a spot or a place in line. Portal reads go
 * through PW_EventRegistrationOnlineSystem instead, because the guest user has no object access.
 */
public inherited sharing class PW_EventRegistrationOnlineSelector {
    private static final Integer MAX_ROWS = 10000;

    /**
     * Published events with their capacity, held spots, and waitlist switch.
     * @param eventIds the events
     * @return the published events among them
     */
    public List<PW_Event__c> selectPublishedEvents(Set<Id> eventIds) {
        return [
            SELECT
                Id,
                Name,
                PW_Start__c,
                PW_Capacity__c,
                PW_Reserved_Spots__c,
                PW_Waitlist_Enabled__c,
                PW_Location__r.Name
            FROM PW_Event__c
            WHERE Id IN :eventIds AND PW_Status__c = :PW_EventRegistrationOnlineRules.PUBLISHED
            WITH USER_MODE
            LIMIT :eventIds.size()
        ];
    }

    /**
     * The registrations on the events that hold a spot or wait in line, oldest place first.
     * @param eventIds the events
     * @return the registrations with their party size and waitlist position
     */
    public List<PW_Registration__c> selectLiveRegistrations(Set<Id> eventIds) {
        return [
            SELECT
                Id,
                PW_Event__c,
                PW_Registrant__c,
                PW_Status__c,
                PW_Party_Size__c,
                PW_Waitlist_Position__c,
                PW_Check_In_Ref__c
            FROM PW_Registration__c
            WHERE PW_Event__c IN :eventIds AND PW_Status__c IN :PW_EventRegistrationOnlineSystem.LIVE
            WITH USER_MODE
            ORDER BY PW_Waitlist_Position__c NULLS LAST, CreatedDate, Id
            LIMIT :MAX_ROWS
        ];
    }
}
