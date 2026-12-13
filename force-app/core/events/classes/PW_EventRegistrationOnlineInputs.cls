/**
 * Checks what the portal sends to the Online part of the EventRegistration service before any
 * record is read: lengths, list sizes, email format, and the public Events page's filters.
 */
public inherited sharing class PW_EventRegistrationOnlineInputs {
    private static final Pattern EMAIL_FORMAT = Pattern.compile('[^\\s@]+@[^\\s@]+\\.[^\\s@]+');
    private static final Integer MAX_ATTENDEES = 20;
    private static final Integer MAX_ANSWERS = 50;
    private static final Integer MAX_SESSIONS = 20;
    private static final Integer MAX_FILTER_IDS = 50;
    private static final Integer MAX_SEARCH = 80;
    private static final Integer MAX_EMAIL = 80;
    private static final Integer MAX_FIRST_NAME = 40;
    private static final Integer MAX_LAST_NAME = 80;
    /** The most events one public list shows. */
    public static final Integer MAX_EVENTS = 200;

    /**
     * Refuses a booking with no event, no people, too many people or answers, or a person with no
     * name or ticket.
     * @param request the booking
     */
    public static void requireBooking(PW_RegistrationRequestDto request) {
        require(
            request != null && request.eventId != null && request.attendees != null,
            'A booking needs an event and people'
        );
        require(
            !request.attendees.isEmpty() && request.attendees.size() <= MAX_ATTENDEES,
            'A booking has 1 to 20 people'
        );
        require(request.answers == null || request.answers.size() <= MAX_ANSWERS, 'A booking has at most 50 answers');
        for (PW_AttendeeInputDto attendee : request.attendees) {
            requireAttendee(attendee);
        }
    }

    /**
     * Refuses a public booking without a good email address or with names that are too long.
     * @param request the booking
     * @return the email address, trimmed and lowercase
     */
    public static String requirePublicContact(PW_RegistrationRequestDto request) {
        String email = PW_Digest.normalizeEmail(request.email);
        require(String.isNotBlank(email) && email.length() <= MAX_EMAIL, 'A public booking needs an email address');
        require(EMAIL_FORMAT.matcher(email).matches(), 'The email address is not valid');
        require(
            fitsIn(request.firstName, MAX_FIRST_NAME) && fitsIn(request.lastName, MAX_LAST_NAME),
            'A name is too long'
        );
        return email;
    }

    /**
     * Turns the public Events page's filters into the filter the system reads with.
     * @param query the filters; null lists every upcoming event
     * @return the checked filter
     */
    public static PW_EventRegistrationOnlineSystem.PublicFilter publicFilter(PW_PublicEventQueryDto query) {
        PW_PublicEventQueryDto given = query == null ? new PW_PublicEventQueryDto() : query;
        require(fitsIn(given.searchText, MAX_SEARCH), 'The search text is too long');
        require(
            sizeOf(given.programIds) <= MAX_FILTER_IDS && sizeOf(given.chapterIds) <= MAX_FILTER_IDS,
            'Too many filters'
        );
        Date startDate = given.range?.startDate;
        Date endDate = given.range?.endDate;
        require(startDate == null || endDate == null || endDate >= startDate, 'The dates end before they start');
        Datetime now = Datetime.now();
        PW_EventRegistrationOnlineSystem.PublicFilter filter = new PW_EventRegistrationOnlineSystem.PublicFilter();
        filter.fromTime = startDate == null
            ? now
            : max(now, Datetime.newInstance(startDate, Time.newInstance(0, 0, 0, 0)));
        filter.toTime = endDate == null
            ? now.addYears(2)
            : Datetime.newInstance(endDate.addDays(1), Time.newInstance(0, 0, 0, 0));
        filter.programIds = given.programIds == null ? new Set<Id>() : new Set<Id>(given.programIds);
        filter.chapterIds = given.chapterIds == null ? new Set<Id>() : new Set<Id>(given.chapterIds);
        filter.searchText = given.searchText?.trim();
        filter.maxEvents = MAX_EVENTS;
        return filter;
    }

    private static void requireAttendee(PW_AttendeeInputDto attendee) {
        require(attendee != null && attendee.ticketTypeId != null, 'Each person needs a ticket');
        require(
            String.isNotBlank(attendee.firstName) && String.isNotBlank(attendee.lastName),
            'Each person needs a name'
        );
        require(
            fitsIn(attendee.firstName, MAX_FIRST_NAME) && fitsIn(attendee.lastName, MAX_LAST_NAME),
            'A name is too long'
        );
        require(sizeOf(attendee.sessionIds) <= MAX_SESSIONS, 'Too many sessions');
    }

    private static Boolean fitsIn(String value, Integer maxLength) {
        return value == null || value.length() <= maxLength;
    }

    private static Integer sizeOf(List<Id> ids) {
        return ids == null ? 0 : ids.size();
    }

    private static Datetime max(Datetime left, Datetime right) {
        return left > right ? left : right;
    }

    private static void require(Boolean valid, String detail) {
        if (!valid) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
        }
    }
}
