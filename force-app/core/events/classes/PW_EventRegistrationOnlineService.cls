/**
 * The Online part of the EventRegistration service: public event pages, bookings by email or by a
 * signed-in volunteer, My Tickets, cancelling, and the event waitlist.
 *
 * Portal and public operations read and write through PW_EventRegistrationOnlineSystem, because
 * the guest user has no object access; each one first ties the records it touches to the resolved
 * identity's Contact (or to the Contact a public booking's email names). Filling freed spots for
 * staff and system jobs reads through PW_EventRegistrationOnlineSelector in user mode. The rules
 * live in PW_EventRegistrationOnlineInputs, PW_EventRegistrationOnlineRules, and
 * PW_EventRegistrationOnlineWaitlist; answers are built by PW_EventRegistrationOnlineViews.
 */
public with sharing class PW_EventRegistrationOnlineService implements PW_IEventRegistrationOnlineService {
    /** The answer every public booking gets, so it never shows whether an email is known. */
    public static final String CHECK_EMAIL_KEY = 'events.register.checkEmail';

    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String LABEL_NOT_PUBLISHED = 'PW_Error_Evt_Not_Published';
    private static final Integer MAX_TICKETS = 200;

    /**
     * Published events for the public Events page and the website embed.
     * @param query the filters; null lists every upcoming event
     * @return one allow-listed page per event
     */
    public List<PW_PublicEventViewDto> listPublicEvents(PW_PublicEventQueryDto query) {
        return publicViews(
            PW_EventRegistrationOnlineSystem.publicEvents(PW_EventRegistrationOnlineInputs.publicFilter(query))
        );
    }

    /**
     * One published event page.
     * @param eventId the event
     * @return its allow-listed page
     */
    public PW_PublicEventViewDto getPublicEvent(Id eventId) {
        List<PW_Event__c> events = PW_EventRegistrationOnlineSystem.eventsById(new Set<Id>{ eventId });
        if (events.isEmpty() || !PW_EventRegistrationOnlineRules.isShownToEveryone(events[0])) {
            throw PW_Exception.validation(LABEL_NOT_PUBLISHED, 'The event is not published for everyone');
        }
        return publicViews(events)[0];
    }

    /**
     * Books an event with only an email address. Known and unknown emails get the same answer, and
     * the ticket or waitlist email tells the person what happened.
     * @param request the booking
     * @return the same answer for every caller
     */
    public PW_SubmitResultDto registerPublic(PW_RegistrationRequestDto request) {
        PW_EventRegistrationOnlineInputs.requireBooking(request);
        String email = PW_EventRegistrationOnlineInputs.requirePublicContact(request);
        PW_EventRegistrationOnlineLimits.countPublicBooking(email);
        PW_Event__c event = PW_EventRegistrationOnlineRules.requireOpen(
            PW_EventRegistrationOnlineSystem.eventsById(new Set<Id>{ request.eventId })
        );
        PW_EventRegistrationOnlineRules.requirePublic(event);
        PW_EventRegistrationOnlineBooking booking = plan(event, request);
        PW_AttendeeInputDto lead = request.attendees[0];
        Id contactId = PW_EventRegistrationOnlineSystem.contactForEmail(
            email,
            String.isBlank(request.firstName) ? lead.firstName : request.firstName,
            String.isBlank(request.lastName) ? lead.lastName : request.lastName
        );
        book(booking, contactId, event);
        PW_SubmitResultDto answer = new PW_SubmitResultDto();
        answer.accepted = true;
        answer.messageKey = CHECK_EMAIL_KEY;
        return answer;
    }

    /**
     * The signed-in volunteer books an event for themselves and their party. The first attendee is
     * the volunteer; the others are their guests.
     * @param identity the resolved portal identity
     * @param request the booking; its email and names are ignored
     * @return the booking or the waitlist place, and whether payment is still needed
     */
    public PW_RegistrationResultDto registerMe(PW_Identity identity, PW_RegistrationRequestDto request) {
        Id contactId = requireContact(identity);
        PW_EventRegistrationOnlineInputs.requireBooking(request);
        PW_EventRegistrationOnlineLimits.countPersonBooking(contactId);
        PW_Event__c event = PW_EventRegistrationOnlineRules.requireOpen(
            PW_EventRegistrationOnlineSystem.eventsById(new Set<Id>{ request.eventId })
        );
        PW_EventRegistrationOnlineRules.requireMayBook(event, contactId);
        PW_EventRegistrationOnlineBooking booking = plan(event, request);
        String checkoutKey = book(booking, contactId, event);
        return answer(booking.registration, checkoutKey);
    }

    /**
     * The signed-in volunteer cancels a booking; the event's waitlist moves up.
     * @param identity the resolved portal identity
     * @param registrationId the volunteer's registration
     * @return the cancelled registration
     */
    public PW_RegistrationResultDto cancelMyRegistration(PW_Identity identity, Id registrationId) {
        Id contactId = requireContact(identity);
        List<PW_Registration__c> found = PW_EventRegistrationOnlineSystem.registrationsById(
            new Set<Id>{ registrationId }
        );
        if (found.isEmpty()) {
            throw new PW_Exception('No such registration').withLabelKey(LABEL_NOT_FOUND);
        }
        PW_Registration__c mine = found[0];
        if (mine.PW_Registrant__c != contactId) {
            throw new PW_Exception('No such registration').withLabelKey(LABEL_NOT_FOUND);
        }
        if (
            mine.PW_Status__c != PW_EventRegistrationOnlineRules.REGISTERED &&
            mine.PW_Status__c != PW_EventRegistrationOnlineRules.WAITLISTED
        ) {
            return answer(mine, null);
        }
        Set<Id> eventIds = new Set<Id>{ mine.PW_Event__c };
        PW_EventRegistrationOnlineWaitlist line = new PW_EventRegistrationOnlineWaitlist(
            PW_EventRegistrationOnlineSystem.eventsById(eventIds),
            PW_EventRegistrationOnlineSystem.liveRegistrations(eventIds),
            new Set<Id>{ mine.Id }
        );
        mine.PW_Status__c = PW_EventRegistrationOnlineRules.CANCELLED;
        List<PW_Registration__c> changed = new List<PW_Registration__c>{
            new PW_Registration__c(Id = mine.Id, PW_Status__c = mine.PW_Status__c, PW_Waitlist_Position__c = null)
        };
        changed.addAll(line.changed);
        PW_EventRegistrationOnlineSystem.updateRegistrations(changed);
        PW_EventRegistrationOnlineNotices notices = new PW_EventRegistrationOnlineNotices().cancelled(mine);
        line.addTickets(notices);
        notices.send();
        return answer(mine, null);
    }

    /**
     * The signed-in volunteer's tickets, newest event first, with the QR code and who is in the
     * party.
     * @param identity the resolved portal identity
     * @return one ticket per registration
     */
    public List<PW_TicketViewDto> listMyTickets(PW_Identity identity) {
        Id contactId = requireContact(identity);
        return PW_EventRegistrationOnlineViews.tickets(
            PW_EventRegistrationOnlineSystem.registrationsFor(contactId, MAX_TICKETS)
        );
    }

    /**
     * Fills freed spots on events from their waitlists, oldest place first, and renumbers the rest.
     * @param eventIds the events, at most 200
     * @return how many registrations moved up
     */
    public Integer promoteEventWaitlists(List<Id> eventIds) {
        if (eventIds == null || eventIds.isEmpty()) {
            return 0;
        }
        if (eventIds.size() > PW_EventRegistrationOnlineInputs.MAX_EVENTS) {
            throw new PW_Exception('Too many events').withLabelKey(LABEL_TOO_MANY);
        }
        Set<Id> ids = new Set<Id>(eventIds);
        PW_EventRegistrationOnlineSelector selector = new PW_EventRegistrationOnlineSelector();
        PW_EventRegistrationOnlineWaitlist line = new PW_EventRegistrationOnlineWaitlist(
            selector.selectPublishedEvents(ids),
            selector.selectLiveRegistrations(ids),
            new Set<Id>()
        );
        // Waitlist Position is system managed, so no permission set may edit it: save in system mode
        // after the user-mode reads above have shown the caller may see these registrations.
        PW_EventRegistrationOnlineSystem.updateRegistrations(line.changed);
        PW_EventRegistrationOnlineNotices notices = new PW_EventRegistrationOnlineNotices();
        line.addTickets(notices);
        notices.send();
        return line.promoted.size();
    }

    // The answer for a booking: the ticket, or the place in line when the person is waitlisted.
    private static PW_RegistrationResultDto answer(PW_Registration__c registration, String checkoutKey) {
        PW_RegistrationResultDto result = PW_EventRegistrationOnlineViews.result(registration, checkoutKey);
        result.waitlistPosition = registration.PW_Status__c == PW_EventRegistrationOnlineRules.WAITLISTED
            ? registration.PW_Waitlist_Position__c?.intValue()
            : null;
        return result;
    }

    private static Id requireContact(PW_Identity identity) {
        if (identity?.contactId == null) {
            throw PW_Exception.notAuthorized('No signed-in identity');
        }
        return identity.contactId;
    }

    private static PW_EventRegistrationOnlineBooking plan(PW_Event__c event, PW_RegistrationRequestDto request) {
        PW_EventRegistrationOnlineUsage usage = new PW_EventRegistrationOnlineUsage(
            PW_EventRegistrationOnlineSystem.liveRegistrations(new Set<Id>{ event.Id })
        );
        return PW_EventRegistrationOnlineRules.plan(event, request, usage);
    }

    // Saves the booking, asks for payment when a spot is taken and money is due, and sends the
    // ticket or waitlist email. A failed checkout request undoes the booking.
    private static String book(PW_EventRegistrationOnlineBooking booking, Id contactId, PW_Event__c event) {
        booking.setRegistrant(contactId);
        if (!booking.needsCheckout()) {
            PW_EventRegistrationOnlineSystem.saveBooking(booking);
            new PW_EventRegistrationOnlineNotices().booked(booking.registration, event).send();
            return null;
        }
        Savepoint beforeBooking = Database.setSavepoint();
        try {
            PW_EventRegistrationOnlineSystem.saveBooking(booking);
            return PW_ProviderSlotsServices.payments().requestCheckout(new List<Id>{ booking.registration.Id })[0]
                .requestKey;
        } catch (Exception error) {
            Database.rollback(beforeBooking);
            throw error;
        }
    }

    private static List<PW_PublicEventViewDto> publicViews(List<PW_Event__c> events) {
        if (events.isEmpty()) {
            return new List<PW_PublicEventViewDto>();
        }
        PW_EventRegistrationOnlineUsage usage = new PW_EventRegistrationOnlineUsage(
            PW_EventRegistrationOnlineSystem.liveRegistrations(new Map<Id, PW_Event__c>(events).keySet())
        );
        String base = PW_PortalAddress.baseUrl();
        return PW_EventRegistrationOnlineViews.publicEvents(
            events,
            usage,
            String.isBlank(base) ? '' : base.removeEnd('/') + '/'
        );
    }
}
