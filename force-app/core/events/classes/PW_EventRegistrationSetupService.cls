/**
 * The Setup part of EventRegistration: build, publish, and list events. Every query and save runs
 * in user mode, so the running user's object, field, and sharing access apply. Every answer is
 * checked before the first save, so a refused call changes nothing.
 */
public with sharing class PW_EventRegistrationSetupService implements PW_IEventRegistrationSetupService {
    private static final String STATUS_PUBLISHED = 'Published';
    private static final Integer MAX_ITEMS = 200;
    private static final Datetime EARLIEST = Datetime.newInstanceGmt(1900, 1, 1);
    private static final Datetime LATEST = Datetime.newInstanceGmt(4000, 1, 1);

    private final PW_EventRegistrationSetupSelector selector = new PW_EventRegistrationSetupSelector();
    private final Views views = new Views();

    /**
     * Saves the New event wizard's answers: the event, its sessions, and its ticket types. Sessions
     * left out of a later save are removed; ticket types left out are turned off, so bookings
     * keep their ticket.
     * @param draft the wizard's answers
     * @return the saved event
     */
    public PW_EventViewDto saveEventDraft(PW_EventDraftDto draft) {
        requireAccess();
        new DraftChecks().validateDraft(draft);
        PW_Event__c existing = draft.eventId == null ? null : findEvent(draft.eventId, PW_Exception.LABEL_VALIDATION);
        Children children = new Children(existing);
        children.requireOwn(draft);
        String locationName = checkReferences(draft, existing);
        PW_Event__c event = children.toEvent(draft);
        if (existing == null) {
            Database.insert(event, AccessLevel.USER_MODE);
        }
        children.save(event, draft);
        PW_EventTicketTypeViews tickets = new PW_EventTicketTypeViews(event.Id, children.tickets);
        return views.withTickets(tickets).toView(event, locationName, children.registrations());
    }

    /**
     * Publishes an event. A paid ticket needs the payments slot ready; an event with a Campaign gets
     * its Campaign turned on and its Campaign Member Statuses set.
     * @param eventId the event
     * @return the published event
     */
    public PW_EventViewDto publishEvent(Id eventId) {
        requireAccess();
        PW_Event__c event = findEvent(eventId, 'PW_Error_Not_Found');
        requireSellable(event.PW_Ticket_Types__r);
        List<SObject> updates = new List<SObject>{ new PW_Event__c(Id = event.Id, PW_Status__c = STATUS_PUBLISHED) };
        List<SObject> inserts = new List<SObject>();
        Id campaignId = selector.campaignOf(event);
        if (campaignId != null) {
            updates.add(new Campaign(Id = campaignId, IsActive = true));
            inserts = planMemberStatuses(campaignId, updates);
        }
        Database.update(updates, AccessLevel.USER_MODE);
        Database.insert(inserts, AccessLevel.USER_MODE);
        event.PW_Status__c = STATUS_PUBLISHED;
        PW_EventTicketTypeViews tickets = new PW_EventTicketTypeViews(new List<PW_Event__c>{ event });
        return views.withTickets(tickets).toView(event, event.PW_Location__r?.Name, event.PW_Registrations__r);
    }

    /**
     * Events for staff that start in a date range, with registration counts.
     * @param query the range and filters
     * @return the events, soonest first
     */
    public List<PW_EventViewDto> listEvents(PW_EventQueryDto query) {
        requireAccess();
        PW_EventQueryDto checked = new DraftChecks().validateQuery(query);
        Datetime fromTime = Datetime.newInstance(checked.range.startDate, Time.newInstance(0, 0, 0, 0));
        Datetime toTime = Datetime.newInstance(checked.range.endDate.addDays(1), Time.newInstance(0, 0, 0, 0));
        List<PW_EventViewDto> answer = new List<PW_EventViewDto>();
        List<PW_Event__c> events = selector.selectStartingBetween(fromTime, toTime, checked);
        views.withTickets(new PW_EventTicketTypeViews(events));
        for (PW_Event__c event : events) {
            answer.add(views.toView(event, event.PW_Location__r?.Name, event.PW_Registrations__r));
        }
        return answer;
    }

    /**
     * Mirrors registrations to Campaign Members when the event has a Campaign (PW_EventCampaignMemberSync).
     * @param registrationIds the registrations, at most 200
     * @return how many registrants are mirrored
     */
    public Integer syncCampaignMembers(List<Id> registrationIds) {
        return new PW_EventCampaignMemberSync().sync(registrationIds);
    }

    private static void requireAccess() {
        if (!PW_Event__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible()) {
            throw PW_Exception.notAuthorized('The running user cannot read events');
        }
    }

    private PW_Event__c findEvent(Id eventId, String missingLabel) {
        List<PW_Event__c> rows = selector.selectWithChildren(new Set<Id>{ eventId });
        if (rows.isEmpty()) {
            throw new PW_Exception('Event not found').withLabelKey(missingLabel);
        }
        return rows[0];
    }

    private String checkReferences(PW_EventDraftDto draft, PW_Event__c existing) {
        Boolean programOk = existing == null
            ? selector.programVisible(draft.programId)
            : existing.PW_Program__c == draft.programId;
        PW_Location__c location = selector.selectLocation(draft.locationId);
        Boolean locationOk = (draft.locationId == null) == (location == null);
        if (new List<Boolean>{ programOk, locationOk }.contains(false)) {
            throw invalid('The program or the place is not one the user can use');
        }
        return location?.Name;
    }

    private static void requireSellable(List<PW_Ticket_Type__c> tickets) {
        Boolean selling = false;
        Boolean paid = false;
        for (PW_Ticket_Type__c ticket : tickets) {
            selling |= ticket.PW_Active__c;
            paid |= ticket.PW_Active__c && ticket.PW_Price__c > 0;
        }
        if (!selling) {
            throw new PW_Exception('The event has no active ticket type').withLabelKey('PW_Error_Evt_No_Tickets');
        }
        if (paid && !paymentSlotReady()) {
            throw new PW_Exception('The payments slot is not ready').withLabelKey('PW_Error_Prv_Slot_Not_Ready');
        }
    }

    private static Boolean paymentSlotReady() {
        Map<String, Boolean> readySlots = new Map<String, Boolean>();
        for (PW_SlotStatusDto status : PW_ProviderSlotsServices.slots().getSlotStatuses()) {
            readySlots.put(status.slot, status.ready);
        }
        return readySlots.get('Payment') == true;
    }

    private List<SObject> planMemberStatuses(Id campaignId, List<SObject> updates) {
        Map<String, Boolean> missing = new Map<String, Boolean>{
            'Registered' => false,
            'Waitlisted' => false,
            'Attended' => true,
            'No Show' => false,
            'Cancelled' => false
        };
        for (CampaignMemberStatus status : selector.selectMemberStatuses(campaignId)) {
            Boolean responded = missing.remove(status.Label);
            if (responded != null) {
                updates.add(new CampaignMemberStatus(Id = status.Id, HasResponded = responded));
            }
        }
        List<SObject> inserts = new List<SObject>();
        // Salesforce puts each new status after the ones the campaign already has.
        for (String label : missing.keySet()) {
            inserts.add(
                new CampaignMemberStatus(CampaignId = campaignId, Label = label, HasResponded = missing.get(label))
            );
        }
        return inserts;
    }

    private static PW_Exception invalid(String detail) {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
    }

    /**
     * Checks the wizard's answers and list queries before anything is saved. Each check adds one
     * yes-or-no to a list of problems, so one look at the list decides.
     */
    private inherited sharing class DraftChecks {
        private final Set<String> eventTypes = new Set<String>{ 'Volunteer', 'Attendee', 'Both' };
        private final List<Boolean> problems = new List<Boolean>();
        private final List<Boolean> backwards = new List<Boolean>();

        private void validateDraft(PW_EventDraftDto draft) {
            if (draft == null) {
                throw invalid('No answers');
            }
            draft.sessions = draft.sessions == null ? new List<PW_SessionDraftDto>() : draft.sessions;
            draft.ticketTypes = draft.ticketTypes == null ? new List<PW_TicketTypeDraftDto>() : draft.ticketTypes;
            problems.add(draft.programId == null);
            problems.add(!eventTypes.contains(draft.eventType));
            problems.add(draft.capacity < 1);
            problems.add(!isWebLink(draft.virtualLink));
            problems.add(draft.registrationCloses < draft.registrationOpens);
            problems.add(draft.sessions.size() > MAX_ITEMS);
            problems.add(draft.ticketTypes.size() > MAX_ITEMS);
            checkNameAndTimes(draft.name, draft.startsAt, draft.endsAt);
            for (PW_SessionDraftDto session : draft.sessions) {
                checkNameAndTimes(session.name, session.startsAt, session.endsAt);
                problems.add(session.capacity < 1);
                problems.add(tooLong(session.room, 80));
                problems.add(tooLong(session.speaker, 120));
            }
            for (PW_TicketTypeDraftDto ticket : draft.ticketTypes) {
                checkNameAndTimes(ticket.name, EARLIEST, LATEST);
                problems.add(ticket.price == null);
                problems.add(ticket.price < 0);
                problems.add(ticket.capacity < 1);
                problems.add(ticket.minimumAge < 0);
                problems.add(ticket.salesEnd < ticket.salesStart);
            }
            decide();
        }

        private PW_EventQueryDto validateQuery(PW_EventQueryDto input) {
            PW_EventQueryDto query = input == null ? new PW_EventQueryDto() : input;
            query.range = query.range == null ? new PW_DateRangeDto() : query.range;
            problems.add(query.range.startDate == null);
            problems.add(query.range.endDate == null);
            problems.add(query.range.endDate < query.range.startDate);
            decide();
            return query;
        }

        private void checkNameAndTimes(String name, Datetime startsAt, Datetime endsAt) {
            problems.add(String.isBlank(name));
            problems.add(tooLong(name, 80));
            problems.add(startsAt == null);
            problems.add(endsAt == null);
            backwards.add(endsAt <= startsAt);
        }

        private Boolean isWebLink(String link) {
            return link == null || Pattern.matches('(?i)https?://\\S{1,247}', link);
        }

        private Boolean tooLong(String value, Integer maxLength) {
            return value != null && value.trim().length() > maxLength;
        }

        private void decide() {
            if (problems.contains(true)) {
                throw invalid('An answer is missing or out of range');
            }
            if (backwards.contains(true)) {
                throw new PW_Exception('Ends before it starts').withLabelKey('PW_Error_Shf_Ends_Before_Start');
            }
        }
    }

    /**
     * Turns the wizard's answers into the event, its sessions, and its ticket types, and saves them
     * in at most three statements.
     */
    private inherited sharing class Children {
        private final PW_Event__c existing;
        private final List<SObject> inserts = new List<SObject>();
        private final List<SObject> updates = new List<SObject>();
        private final Set<Id> keptIds = new Set<Id>();

        private final Set<Id> oldSessions = new Set<Id>();
        private final Set<Id> oldTickets = new Set<Id>();
        /** The event's ticket types as saved, for the answer. */
        private final List<PW_Ticket_Type__c> tickets = new List<PW_Ticket_Type__c>();

        private Children(PW_Event__c existing) {
            this.existing = existing;
            if (existing != null) {
                oldSessions.addAll(new Map<Id, PW_Event_Session__c>(existing.PW_Sessions__r).keySet());
                oldTickets.addAll(new Map<Id, PW_Ticket_Type__c>(existing.PW_Ticket_Types__r).keySet());
            }
        }

        private List<PW_Registration__c> registrations() {
            return existing == null ? new List<PW_Registration__c>() : existing.PW_Registrations__r;
        }

        private void requireOwn(PW_EventDraftDto draft) {
            Set<Id> claimed = new Set<Id>();
            for (PW_SessionDraftDto row : draft.sessions) {
                claimed.add(row.sessionId);
            }
            for (PW_TicketTypeDraftDto row : draft.ticketTypes) {
                claimed.add(row.ticketTypeId);
            }
            claimed.remove(null);
            Set<Id> own = oldSessions.clone();
            own.addAll(oldTickets);
            if (!own.containsAll(claimed)) {
                throw invalid('A session or ticket type belongs to another event');
            }
        }

        private PW_Event__c toEvent(PW_EventDraftDto draft) {
            PW_Event__c event = existing == null
                ? new PW_Event__c(PW_Program__c = draft.programId, PW_Status__c = 'Draft')
                : new PW_Event__c(Id = existing.Id, PW_Status__c = existing.PW_Status__c);
            event.Name = draft.name.trim();
            event.PW_Event_Type__c = draft.eventType;
            event.PW_Start__c = draft.startsAt;
            event.PW_End__c = draft.endsAt;
            event.PW_Location__c = draft.locationId;
            event.PW_Virtual_Link__c = draft.virtualLink;
            event.PW_Capacity__c = draft.capacity;
            event.PW_Registration_Opens__c = draft.registrationOpens;
            event.PW_Registration_Closes__c = draft.registrationCloses;
            return event;
        }

        private void save(PW_Event__c event, PW_EventDraftDto draft) {
            if (existing != null) {
                updates.add(event);
            }
            for (PW_SessionDraftDto row : draft.sessions) {
                PW_Event_Session__c session = new PW_Event_Session__c(
                    Id = row.sessionId,
                    Name = row.name.trim(),
                    PW_Start__c = row.startsAt
                );
                session.PW_End__c = row.endsAt;
                session.PW_Room__c = row.room;
                session.PW_Capacity__c = row.capacity;
                session.PW_Speaker__c = row.speaker;
                route(session, event.Id);
            }
            for (PW_TicketTypeDraftDto row : draft.ticketTypes) {
                PW_Ticket_Type__c ticket = new PW_Ticket_Type__c(
                    Id = row.ticketTypeId,
                    Name = row.name.trim(),
                    PW_Price__c = row.price
                );
                ticket.PW_Capacity__c = row.capacity;
                ticket.PW_Sales_Start__c = row.salesStart;
                ticket.PW_Sales_End__c = row.salesEnd;
                ticket.PW_Requires_Waiver__c = row.requiresWaiver == true;
                ticket.PW_Minimum_Age__c = row.minimumAge;
                ticket.PW_Active__c = true;
                tickets.add(ticket);
                route(ticket, event.Id);
            }
            oldTickets.removeAll(keptIds);
            for (Id ticketId : oldTickets) {
                updates.add(new PW_Ticket_Type__c(Id = ticketId, PW_Active__c = false));
            }
            oldSessions.removeAll(keptIds);
            Database.update(updates, AccessLevel.USER_MODE);
            Database.insert(inserts, AccessLevel.USER_MODE);
            Database.delete(new List<Id>(oldSessions), true, AccessLevel.USER_MODE);
        }

        private void route(SObject child, Id eventId) {
            keptIds.add(child.Id);
            if (child.Id == null) {
                child.put('PW_Event__c', eventId);
                inserts.add(child);
            } else {
                updates.add(child);
            }
        }
    }

    /**
     * Builds the staff view of an event, with its counts and its portal page.
     */
    private inherited sharing class Views {
        private String portalBase;

        private PW_EventTicketTypeViews tickets;

        private Views withTickets(PW_EventTicketTypeViews tickets) {
            this.tickets = tickets;
            return this;
        }

        private PW_EventViewDto toView(PW_Event__c event, String locationName, List<PW_Registration__c> registrations) {
            PW_EventViewDto view = new PW_EventViewDto();
            view.eventId = event.Id;
            view.name = event.Name;
            view.eventType = event.PW_Event_Type__c;
            view.status = event.PW_Status__c;
            view.startsAt = event.PW_Start__c;
            view.endsAt = event.PW_End__c;
            view.locationName = locationName;
            view.capacity = event.PW_Capacity__c?.intValue();
            view.registered = 0;
            view.waitlisted = 0;
            view.checkedIn = 0;
            view.ticketTypes = tickets.forEvent(event.Id);
            for (PW_Registration__c registration : registrations) {
                count(view, registration.PW_Status__c, registration.PW_Party_Size__c);
            }
            if (view.status == STATUS_PUBLISHED) {
                view.publicUrl = portalBase() + '/#/events/' + event.Id;
            }
            return view;
        }

        private void count(PW_EventViewDto view, String status, Decimal partySize) {
            Integer people = partySize == null ? 1 : partySize.intValue();
            switch on status {
                when 'Waitlisted' {
                    view.waitlisted += people;
                }
                when 'Attended' {
                    view.registered += people;
                    view.checkedIn += people;
                }
                when else {
                    view.registered += people;
                }
            }
        }

        private String portalBase() {
            if (portalBase == null) {
                String base = PW_PortalAddress.baseUrl();
                portalBase = base == null ? '' : base.removeEnd('/');
            }
            return portalBase;
        }
    }
}
