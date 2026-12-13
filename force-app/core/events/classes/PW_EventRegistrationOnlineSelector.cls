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
     * @return the registrations with their party size, waitlist position, and payment hold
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
                PW_Check_In_Ref__c,
                PW_Amount_Due__c,
                PW_Payment_Status__c,
                PW_Hold_Expires__c
            FROM PW_Registration__c
            WHERE PW_Event__c IN :eventIds AND PW_Status__c IN :PW_EventRegistrationOnlineSystem.LIVE
            WITH USER_MODE
            ORDER BY PW_Waitlist_Position__c NULLS LAST, CreatedDate, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The published events PW_EventHoldJob fills: first those with a held paid seat whose Hold
     * Expires has passed unpaid, then upcoming events where someone is waiting (a safety net for a
     * freed spot no Queueable reached). promoteEventWaitlists moves nobody when there is no room.
     * @param maxEvents the most events to return
     * @return the event Ids, expired holds first
     */
    public List<Id> selectEventsToFill(Integer maxEvents) {
        Datetime now = Datetime.now();
        List<Id> found = new List<Id>();
        for (AggregateResult row : [
            SELECT PW_Event__c eventId
            FROM PW_Registration__c
            WHERE
                PW_Status__c = :PW_EventRegistrationOnlineRules.REGISTERED
                AND PW_Payment_Status__c = :PW_EventRegistrationOnlineRules.PENDING
                AND PW_Hold_Expires__c < :now
                AND PW_Event__r.PW_Status__c = :PW_EventRegistrationOnlineRules.PUBLISHED
            WITH USER_MODE
            GROUP BY PW_Event__c
            LIMIT :maxEvents
        ]) {
            found.add((Id) row.get('eventId'));
        }
        Integer room = maxEvents - found.size();
        if (room > 0) {
            for (AggregateResult row : [
                SELECT PW_Event__c eventId
                FROM PW_Registration__c
                WHERE
                    PW_Status__c = :PW_EventRegistrationOnlineRules.WAITLISTED
                    AND PW_Event__r.PW_Status__c = :PW_EventRegistrationOnlineRules.PUBLISHED
                    AND PW_Event__r.PW_End__c > :now
                    AND PW_Event__c NOT IN :found
                WITH USER_MODE
                GROUP BY PW_Event__c
                LIMIT :room
            ]) {
                found.add((Id) row.get('eventId'));
            }
        }
        return found;
    }
}
