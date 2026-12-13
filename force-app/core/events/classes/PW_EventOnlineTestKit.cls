/**
 * Shared setup for the EventRegistration Online tests: events, tickets, registrations, and people
 * from PW_TestDataFactory, booking requests, and test doubles for Messaging and the payments slot.
 */
@IsTest(critical=true)
public class PW_EventOnlineTestKit {
    /** The checkout request key the payments double answers with. */
    public static final String REQUEST_KEY = 'checkout-1';
    /** The registrations the payments double was asked to check out. */
    public static List<Id> paymentsAsked = new List<Id>();
    /** When true, the payments double fails like a slot that is not ready. */
    public static Boolean paymentsFail = false;
    /** When true, the Messaging double refuses every send, like a day past the email limit. */
    public static Boolean sendsFail = false;
    private static final String PUBLISHED = 'Published';

    /**
     * The running user.
     * @return the user to run tests as
     */
    public static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    /**
     * Swaps in the Messaging and payments doubles.
     * @return the Messaging double, which records each send
     */
    public static FakeSends useFakes() {
        FakeSends sends = new FakeSends();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', sends);
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsPaymentsService', new FakePayments());
        return sends;
    }

    /**
     * A signed-in portal identity.
     * @param contactId the volunteer's Contact
     * @return the identity
     */
    public static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    /**
     * A published public event on the portal.
     * @param name the event name
     * @param daysAway how many days from now it starts
     * @param extra field values that override the defaults
     * @return the saved event
     */
    public static PW_Event__c event(String name, Integer daysAway, Map<String, Object> extra) {
        PW_TestDataFactoryEvents.EventBuilder builder = PW_TestDataFactoryEvents.event()
            .withStatus(PUBLISHED)
            .withStart(Datetime.now().addDays(daysAway))
            .withEnd(Datetime.now().addDays(daysAway).addHours(4))
            .put('Name', name)
            .put('PW_Show_On_Portal__c', true)
            .put('PW_Visibility__c', 'Public');
        for (String field : extra.keySet()) {
            builder.put(field, extra.get(field));
        }
        return builder.insertOne();
    }

    /**
     * A published public event 21 days from now.
     * @param name the event name
     * @return the saved event
     */
    public static PW_Event__c event(String name) {
        return event(name, 21, new Map<String, Object>());
    }

    /**
     * An active free ticket type.
     * @param eventId the event
     * @param name the ticket name
     * @param extra field values that override the defaults
     * @return the saved ticket type
     */
    public static PW_Ticket_Type__c ticket(Id eventId, String name, Map<String, Object> extra) {
        PW_TestDataFactoryEvents.TicketTypeBuilder builder = PW_TestDataFactoryEvents.ticketType()
            .withEvent(eventId)
            .put('Name', name)
            .put('PW_Price__c', 0)
            .put('PW_Active__c', true);
        for (String field : extra.keySet()) {
            builder.put(field, extra.get(field));
        }
        return builder.insertOne();
    }

    /**
     * A registration for one person.
     * @param eventId the event
     * @param status the Registration Status
     * @param extra field values that override the defaults, such as PW_Registrant__c
     * @return the saved registration
     */
    public static PW_Registration__c registration(Id eventId, String status, Map<String, Object> extra) {
        PW_TestDataFactoryEvents.RegistrationBuilder builder = PW_TestDataFactoryEvents.registration()
            .withEvent(eventId)
            .withStatus(status)
            .withPartySize(1);
        for (String field : extra.keySet()) {
            builder.put(field, extra.get(field));
        }
        return builder.insertOne();
    }

    /**
     * A Contact.
     * @param first the first name
     * @param last the last name
     * @param email the email address
     * @return the saved Contact
     */
    public static Contact person(String first, String last, String email) {
        return PW_TestDataFactory.contact().withEmail(email).put('FirstName', first).put('LastName', last).insertOne();
    }

    /**
     * A booking request that does not ask for the waitlist.
     * @param eventId the event
     * @param attendees the people
     * @return the request
     */
    public static PW_RegistrationRequestDto request(Id eventId, List<PW_AttendeeInputDto> attendees) {
        PW_RegistrationRequestDto request = new PW_RegistrationRequestDto();
        request.eventId = eventId;
        request.attendees = attendees;
        request.joinWaitlist = false;
        return request;
    }

    /**
     * One adult in a booking, with no sessions.
     * @param first the first name
     * @param last the last name
     * @param ticketTypeId the ticket
     * @return the attendee
     */
    public static PW_AttendeeInputDto attendee(String first, String last, Id ticketTypeId) {
        PW_AttendeeInputDto person = new PW_AttendeeInputDto();
        person.firstName = first;
        person.lastName = last;
        person.ticketTypeId = ticketTypeId;
        person.minor = false;
        person.sessionIds = new List<Id>();
        return person;
    }

    /**
     * A booking for one person.
     * @param eventId the event
     * @param ticketTypeId the ticket
     * @return the request
     */
    public static PW_RegistrationRequestDto oneTicket(Id eventId, Id ticketTypeId) {
        return request(eventId, new List<PW_AttendeeInputDto>{ attendee('Noa', 'Park', ticketTypeId) });
    }

    /**
     * A public booking for one person.
     * @param eventId the event
     * @param ticketTypeId the ticket
     * @param email the email address
     * @return the request
     */
    public static PW_RegistrationRequestDto publicBooking(Id eventId, Id ticketTypeId, String email) {
        PW_RegistrationRequestDto booking = oneTicket(eventId, ticketTypeId);
        booking.email = email;
        return booking;
    }

    /**
     * The registrations on an event, oldest first, with their attendees.
     * @param eventId the event
     * @return the registrations
     */
    public static List<PW_Registration__c> registrationsOn(Id eventId) {
        return [
            SELECT
                Id,
                PW_Registrant__c,
                PW_Registrant__r.Name,
                PW_Status__c,
                PW_Source__c,
                PW_Party_Size__c,
                PW_Check_In_Ref__c,
                PW_Waitlist_Position__c,
                PW_Amount_Due__c,
                PW_Payment_Status__c,
                (SELECT PW_Contact__c, PW_Guest_Name__c, PW_Session_Choices__c FROM PW_Attendees__r ORDER BY Name)
            FROM PW_Registration__c
            WHERE PW_Event__c = :eventId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Id
        ];
    }

    /**
     * A registration as saved now.
     * @param registrationId the registration
     * @return its status, QR code, and waitlist place
     */
    public static PW_Registration__c reload(Id registrationId) {
        return [
            SELECT Id, PW_Status__c, PW_Check_In_Ref__c, PW_Waitlist_Position__c
            FROM PW_Registration__c
            WHERE Id = :registrationId
            WITH SYSTEM_MODE
        ];
    }

    /**
     * The label key of a refusal.
     * @param error the error
     * @return its label key, or its type for an error that is not a PW_Exception
     */
    public static String refusal(Exception error) {
        return error instanceof PW_Exception ? ((PW_Exception) error).getLabelKey() : error.getTypeName();
    }

    /**
     * Checks that a signed-in booking is refused with a label key.
     * @param contactId the volunteer's Contact
     * @param booking the booking
     * @param labelKey the expected refusal
     */
    public static void assertRefused(Id contactId, PW_RegistrationRequestDto booking, String labelKey) {
        try {
            new PW_EventRegistrationOnlineService().registerMe(signedIn(contactId), booking);
            Assert.fail('The booking should be refused with ' + labelKey);
        } catch (PW_Exception error) {
            Assert.areEqual(labelKey, error.getLabelKey(), 'The booking is refused with ' + labelKey);
        }
    }

    /**
     * Records the templated sends instead of sending them.
     */
    public class FakeSends implements PW_IMessagingSendsService {
        /** The sends asked for so far. */
        public final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Not used.
         * @param query unused
         * @return null
         */
        public PW_AudiencePreviewDto previewAudience(PW_AudienceQueryDto query) {
            return null;
        }

        /**
         * Not used.
         * @param draft unused
         * @return null
         */
        public PW_SendResultDto sendMessage(PW_MessageDraftDto draft) {
            return null;
        }

        /**
         * Not used.
         * @param batchId unused
         * @return 0
         */
        public Integer stopSend(Id batchId) {
            return 0;
        }

        /**
         * Not used.
         * @return null
         */
        public List<PW_PendingSendDto> listPendingSends() {
            return null;
        }

        /**
         * Records the sends.
         * @param sends the sends
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            if (sendsFail) {
                throw new PW_Exception('Daily limit reached').withLabelKey('PW_Error_Msg_Daily_Limit');
            }
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used.
         * @param asOf unused
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }

        /**
         * Not used.
         * @param asOf unused
         * @return 0
         */
        public Integer sendReminders(Datetime asOf) {
            return 0;
        }
    }

    /**
     * Records checkout requests, or fails them like a payments slot that is not ready.
     */
    public class FakePayments implements PW_IProviderSlotsPaymentsService {
        /**
         * Records the request, or fails when paymentsFail is set.
         * @param registrationIds the registrations
         * @return one published request
         */
        public List<PW_ProviderRequestResultDto> requestCheckout(List<Id> registrationIds) {
            if (paymentsFail) {
                throw new PW_Exception('Slot not ready').withLabelKey('PW_Error_Prv_Slot_Not_Ready');
            }
            paymentsAsked.addAll(registrationIds);
            PW_ProviderRequestResultDto result = new PW_ProviderRequestResultDto();
            result.requestKey = REQUEST_KEY;
            result.published = true;
            return new List<PW_ProviderRequestResultDto>{ result };
        }

        /**
         * Not used.
         * @param results unused
         * @return no results
         */
        public List<PW_RecordResultDto> recordPaymentResults(List<PW_PaymentResultDto> results) {
            return new List<PW_RecordResultDto>();
        }
    }
}
