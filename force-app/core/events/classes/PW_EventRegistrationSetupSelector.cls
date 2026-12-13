/**
 * Reads for the Setup part of EventRegistration, in user mode with bind variables. An event comes
 * back with its sessions, ticket types, and counted registrations in one query, so the staff
 * views stay within their query budgets. Those child queries and the location name are why this
 * selector writes its own SOQL instead of using PW_Selector's field list.
 */
public inherited sharing class PW_EventRegistrationSetupSelector {
    /** Registration statuses that take a seat. */
    private static final Set<String> SEATED = new Set<String>{ 'Registered', 'Attended' };
    /** Registration statuses that count toward an event's numbers. */
    private static final Set<String> COUNTED = new Set<String>{ 'Registered', 'Waitlisted', 'Attended' };
    /** The most events one staff list returns. */
    @TestVisible
    private static final Integer MAX_EVENTS = 2000;
    private static final String CAMPAIGN_FIELD = 'PW_Campaign__c, ';
    private static final String EVENT_FIELDS =
        'SELECT Id, Name, PW_Program__c, PW_Event_Type__c, PW_Status__c, PW_Start__c, PW_End__c, ' +
        'PW_Capacity__c, {campaign}PW_Location__r.Name, ' +
        '(SELECT Id FROM PW_Sessions__r), ' +
        '(SELECT Id, Name, PW_Price__c, PW_Capacity__c, PW_Active__c FROM PW_Ticket_Types__r ' +
        'ORDER BY PW_Price__c ASC, Name ASC), ' +
        '(SELECT PW_Status__c, PW_Party_Size__c FROM PW_Registrations__r WHERE PW_Status__c IN :counted) ' +
        'FROM PW_Event__c WHERE ';

    /**
     * Events by Id, with their sessions, ticket types, and counted registrations.
     * @param eventIds the events
     * @return the events the running user can see
     */
    public List<PW_Event__c> selectWithChildren(Set<Id> eventIds) {
        Map<String, Object> binds = new Map<String, Object>{ 'counted' => COUNTED, 'eventIds' => eventIds };
        return Database.queryWithBinds(eventFields() + 'Id IN :eventIds', binds, AccessLevel.USER_MODE);
    }

    /**
     * Events that start in a time window, soonest first, with the same children as
     * selectWithChildren. Empty filters in the query match everything.
     * @param fromTime the window's start, inclusive
     * @param toTime the window's end, exclusive
     * @param query the statuses, programs, and chapter to keep
     * @return at most MAX_EVENTS events the running user can see
     */
    public List<PW_Event__c> selectStartingBetween(Datetime fromTime, Datetime toTime, PW_EventQueryDto query) {
        Set<String> statuses = query.statuses == null ? new Set<String>() : new Set<String>(query.statuses);
        Set<Id> programIds = query.programIds == null ? new Set<Id>() : new Set<Id>(query.programIds);
        List<String> conditions = new List<String>{ 'PW_Start__c >= :fromTime', 'PW_Start__c < :toTime' };
        if (!statuses.isEmpty()) {
            conditions.add('PW_Status__c IN :statuses');
        }
        if (!programIds.isEmpty()) {
            conditions.add('PW_Program__c IN :programIds');
        }
        if (query.chapterId != null) {
            conditions.add('PW_Program__r.PW_Chapter__c = :chapterId');
        }
        Map<String, Object> binds = new Map<String, Object>{
            'counted' => COUNTED,
            'fromTime' => fromTime,
            'toTime' => toTime,
            'statuses' => statuses,
            'programIds' => programIds,
            'chapterId' => query.chapterId
        };
        String soql =
            eventFields() +
            String.join(conditions, ' AND ') +
            ' ORDER BY PW_Start__c ASC, Id ASC LIMIT ' +
            MAX_EVENTS;
        return Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
    }

    /**
     * The event's Campaign, when the running user may see the Campaign field.
     * @param event an event from this selector
     * @return the Campaign Id, or null when there is none or the field is hidden
     */
    public Id campaignOf(PW_Event__c event) {
        return event.isSet(PW_Event__c.PW_Campaign__c) ? event.PW_Campaign__c : null;
    }

    /**
     * The event query's field list. A user who cannot read Campaigns cannot see the Campaign
     * lookup, and a user mode query that names it fails, so it is left out for that user.
     * @return the SELECT clause up to WHERE
     */
    private static String eventFields() {
        String campaign = Schema.SObjectType.PW_Event__c.fields.PW_Campaign__c.isAccessible() ? CAMPAIGN_FIELD : '';
        return EVENT_FIELDS.replace('{campaign}', campaign);
    }

    /**
     * Whether the running user can see a program.
     * @param programId the program
     * @return true when the program exists and is visible
     */
    public Boolean programVisible(Id programId) {
        return ![SELECT Id FROM PW_Program__c WHERE Id = :programId WITH USER_MODE LIMIT 1].isEmpty();
    }

    /**
     * A location's name, when the running user can see it.
     * @param locationId the location
     * @return the location, or null when it does not exist or is hidden
     */
    public PW_Location__c selectLocation(Id locationId) {
        List<PW_Location__c> rows = [SELECT Id, Name FROM PW_Location__c WHERE Id = :locationId WITH USER_MODE LIMIT 1];
        return rows.isEmpty() ? null : rows[0];
    }

    /**
     * A campaign's member statuses.
     * @param campaignId the campaign
     * @return its statuses, lowest sort order first
     */
    public List<CampaignMemberStatus> selectMemberStatuses(Id campaignId) {
        return [
            SELECT Id, Label, HasResponded, SortOrder
            FROM CampaignMemberStatus
            WHERE CampaignId = :campaignId
            WITH USER_MODE
            ORDER BY SortOrder ASC
        ];
    }

    /**
     * Registrations on events that have a Campaign, with what a Campaign Member needs.
     * @param registrationIds the registrations
     * @return the registrations the running user can see whose event has a Campaign
     */
    public List<PW_Registration__c> selectRegistrationsWithCampaign(Set<Id> registrationIds) {
        return [
            SELECT Id, PW_Registrant__c, PW_Status__c, PW_Event__r.PW_Campaign__c
            FROM PW_Registration__c
            WHERE Id IN :registrationIds AND PW_Event__r.PW_Campaign__c != NULL
            WITH USER_MODE
            ORDER BY CreatedDate ASC, Id ASC
        ];
    }

    /**
     * Campaign Members for some contacts on some campaigns.
     * @param campaignIds the campaigns
     * @param contactIds the contacts
     * @return the members the running user can see
     */
    public List<CampaignMember> selectCampaignMembers(Set<Id> campaignIds, Set<Id> contactIds) {
        return [
            SELECT Id, CampaignId, ContactId, Status
            FROM CampaignMember
            WHERE CampaignId IN :campaignIds AND ContactId IN :contactIds
            WITH USER_MODE
        ];
    }

    /**
     * Seats taken on each ticket type: Registered and Attended bookings, party size included (a
     * booking with no party size is one seat).
     * @param ticketTypeIds the ticket types
     * @return seats taken by ticket type Id; a ticket type with none is left out
     */
    public Map<Id, Integer> selectSeatsTaken(Set<Id> ticketTypeIds) {
        Map<Id, Integer> taken = new Map<Id, Integer>();
        for (AggregateResult row : [
            SELECT
                PW_Ticket_Type__c ticket,
                SUM(PW_Party_Size__c) people,
                COUNT(Id) bookings,
                COUNT(PW_Party_Size__c) sized
            FROM PW_Registration__c
            WHERE PW_Ticket_Type__c IN :ticketTypeIds AND PW_Status__c IN :SEATED
            WITH USER_MODE
            GROUP BY PW_Ticket_Type__c
        ]) {
            Decimal people = (Decimal) row.get('people');
            Integer unsized = (Integer) row.get('bookings') - (Integer) row.get('sized');
            taken.put((Id) row.get('ticket'), (people == null ? 0 : people.intValue()) + unsized);
        }
        return taken;
    }
}
