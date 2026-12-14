/**
 * The Door part of the EventRegistration service: staff scan QR tickets at the door and register
 * people who walk up. Every read and write runs in user mode, through
 * PW_EventRegistrationDoorSelector for reads.
 */
public with sharing class PW_EventRegistrationDoorService implements PW_IEventRegistrationDoorService {
    /** The longest ticket code a scanner may send. */
    public static final Integer MAX_CODE = 64;
    /** The most people in one walk-up party. */
    public static final Integer MAX_PARTY = 20;

    private static final String REGISTERED = 'Registered';
    private static final String ATTENDED = 'Attended';
    private static final String WAITLISTED = 'Waitlisted';
    // 32 letters and digits that are hard to mix up, so a random byte maps to one without bias.
    private static final String CODE_CHARS = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    private static final Integer CODE_LENGTH = 10;
    private static final String HEX = '0123456789abcdef';
    private static final Map<String, String> SCAN_LABELS = new Map<String, String>{
        'Admitted' => 'events.scan.admitted',
        'AlreadyAdmitted' => 'events.scan.alreadyAdmitted',
        'WrongEvent' => 'events.scan.wrongEvent',
        'Cancelled' => 'events.scan.cancelled',
        'NotFound' => 'events.scan.notFound'
    };

    /**
     * Checks a scanned QR ticket against the event. Admitting marks the Registration Attended and
     * stamps each Attendee's check-in time.
     * @param eventId the event at the door
     * @param ticketCode the code inside the QR image
     * @return what the scanner shows
     */
    public PW_ScanResultDto scanTicket(Id eventId, String ticketCode) {
        String code = ticketCode?.trim().toUpperCase();
        if (eventId?.getSObjectType() != PW_Event__c.SObjectType || String.isBlank(code) || code.length() > MAX_CODE) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'A scan needs an event and a code of 1 to 64 characters'
            );
        }
        PW_Registration__c registration = new PW_EventRegistrationDoorSelector().selectByTicketCode(code);
        String outcome = outcomeOf(registration, eventId);
        if (outcome == 'Admitted') {
            admit(registration);
        }
        PW_ScanResultDto result = new PW_ScanResultDto();
        result.outcome = outcome;
        result.messageKey = SCAN_LABELS.get(outcome);
        if (outcome != 'NotFound' && outcome != 'WrongEvent') {
            result.registrationId = registration.Id;
            result.partyName = registration.PW_Registrant__r?.Name;
            result.partySize = registration.PW_Party_Size__c?.intValue();
        }
        return result;
    }

    /**
     * Registers someone at the door: finds or creates their Contact, then saves a Walk-Up
     * Registration with one Attendee per person.
     * @param request the walk-up's answers
     * @return the booking
     */
    public PW_RegistrationResultDto registerWalkUp(PW_RegistrationRequestDto request) {
        WalkUp walkUp = new WalkUp(request);
        PW_Event__c event = new PW_EventRegistrationDoorSelector()
            .selectEventWithTickets(request.eventId, walkUp.ticketTypeIds());
        String status = walkUp.statusAt(event);
        Contact registrant = walkUp.registrant();
        PW_Registration__c registration = walkUp.registration(registrant, status);
        registration.PW_Check_In_Ref__c = status == REGISTERED ? newTicketCode() : null;
        Database.insert(registration, AccessLevel.USER_MODE);
        Database.insert(walkUp.attendees(registration, registrant), AccessLevel.USER_MODE);
        PW_RegistrationResultDto result = new PW_RegistrationResultDto();
        result.registrationId = registration.Id;
        result.status = status;
        result.ticketCode = registration.PW_Check_In_Ref__c;
        result.paymentRequired = registration.PW_Amount_Due__c > 0;
        return result;
    }

    private static String outcomeOf(PW_Registration__c registration, Id eventId) {
        if (registration == null) {
            return 'NotFound';
        }
        if (registration.PW_Event__c != eventId) {
            return 'WrongEvent';
        }
        if (registration.PW_Status__c == ATTENDED) {
            return 'AlreadyAdmitted';
        }
        // Only a booked ticket gets in; a cancelled, waitlisted, or no-show ticket shows as cancelled.
        return registration.PW_Status__c == REGISTERED ? 'Admitted' : 'Cancelled';
    }

    private static void admit(PW_Registration__c registration) {
        Datetime now = Datetime.now();
        List<PW_Attendee__c> attendees = new List<PW_Attendee__c>();
        for (PW_Attendee__c attendee : registration.PW_Attendees__r) {
            attendees.add(new PW_Attendee__c(Id = attendee.Id, PW_Checked_In_At__c = now));
        }
        Database.update(new PW_Registration__c(Id = registration.Id, PW_Status__c = ATTENDED), AccessLevel.USER_MODE);
        if (!attendees.isEmpty()) {
            Database.update(attendees, AccessLevel.USER_MODE);
        }
    }

    /**
     * A new QR ticket code: 10 random letters and digits.
     * @return the code
     */
    @TestVisible
    private static String newTicketCode() {
        String hex = EncodingUtil.convertToHex(Crypto.generateAesKey(128));
        String code = '';
        for (Integer i = 0; i < CODE_LENGTH; i++) {
            // Two hex digits make one byte; its low 5 bits pick one of the 32 characters.
            Integer index = Math.mod(
                HEX.indexOf(hex.substring(i * 2, i * 2 + 1)) * 16 + HEX.indexOf(hex.substring(i * 2 + 1, i * 2 + 2)),
                32
            );
            code += CODE_CHARS.substring(index, index + 1);
        }
        return code;
    }

    /**
     * One walk-up registration: its checks, the spots it needs, and the records it makes.
     */
    private with sharing class WalkUp {
        private final PW_RegistrationRequestDto request;
        private final Map<Id, Integer> wantedByTicket = new Map<Id, Integer>();
        private Decimal amountDue = 0;

        /**
         * Checks the answers: an event, 1 to 20 people each with a name and ticket type, and a
         * valid email address when one is given.
         * @param request the walk-up's answers
         */
        WalkUp(PW_RegistrationRequestDto request) {
            this.request = request;
            Boolean valid =
                request?.eventId?.getSObjectType() == PW_Event__c.SObjectType && isValidParty(request.attendees);
            if (!valid || !isValidEmail(request.email)) {
                throw PW_Exception.validation(
                    PW_Exception.LABEL_VALIDATION,
                    'A walk-up needs an event and 1 to 20 named people'
                );
            }
            for (PW_AttendeeInputDto attendee : request.attendees) {
                wantedByTicket.put(attendee.ticketTypeId, (wantedByTicket.get(attendee.ticketTypeId) ?? 0) + 1);
            }
        }

        /**
         * The ticket types the party asks for.
         * @return their Ids
         */
        Set<Id> ticketTypeIds() {
            return wantedByTicket.keySet();
        }

        /**
         * Says whether the party gets in or joins the waitlist, and works out what they owe.
         * @param event the event with the asked-for ticket types
         * @return Registered or Waitlisted
         */
        String statusAt(PW_Event__c event) {
            if (event?.PW_Status__c != 'Published' || event.PW_Ticket_Types__r.size() != wantedByTicket.size()) {
                throw PW_Exception.validation(
                    PW_Exception.LABEL_VALIDATION,
                    'The event is not open or a ticket type is not its own'
                );
            }
            Boolean full = isFull(event);
            if (full && !(request.joinWaitlist == true && event.PW_Waitlist_Enabled__c)) {
                throw PW_Exception.validation('PW_Error_Evt_Sold_Out', 'The ticket or event is full');
            }
            return full ? WAITLISTED : REGISTERED;
        }

        /**
         * Says whether the event, or any ticket type asked for, has too few spots left for the
         * party, and adds up what the party owes.
         * @param event the event with the asked-for ticket types
         * @return true when the party does not fit
         */
        private Boolean isFull(PW_Event__c event) {
            Map<Id, Integer> held = new PW_EventRegistrationDoorSelector().countHeld(wantedByTicket.keySet());
            Boolean full = exceeds(event.PW_Registered_Count__c, request.attendees.size(), event.PW_Capacity__c);
            for (PW_Ticket_Type__c ticketType : event.PW_Ticket_Types__r) {
                Integer wanted = wantedByTicket.get(ticketType.Id);
                full |= exceeds(held.get(ticketType.Id), wanted, ticketType.PW_Capacity__c);
                amountDue += (ticketType.PW_Price__c ?? 0) * wanted;
            }
            return full;
        }

        private Boolean exceeds(Decimal taken, Integer wanted, Decimal capacity) {
            return capacity != null && (taken ?? 0) + wanted > capacity;
        }

        /**
         * The person the booking is for: the Contact with the email address when there is one,
         * else a new Contact named after the booking (or its first person).
         * @return the saved Contact
         */
        Contact registrant() {
            String email = request.email?.trim();
            Contact known = String.isBlank(email)
                ? null
                : new PW_EventRegistrationDoorSelector().selectContactByEmail(email);
            if (known != null) {
                return known;
            }
            PW_AttendeeInputDto first = request.attendees[0];
            Boolean named = String.isNotBlank(request.lastName);
            Contact person = new Contact(
                FirstName = named ? request.firstName : first.firstName,
                LastName = named ? request.lastName : first.lastName,
                Email = email
            );
            Database.insert(person, AccessLevel.USER_MODE);
            return person;
        }

        /**
         * The Walk-Up registration, unsaved.
         * @param registrant the person it is for
         * @param status Registered or Waitlisted
         * @return the registration
         */
        PW_Registration__c registration(Contact registrant, String status) {
            return new PW_Registration__c(
                PW_Event__c = request.eventId,
                PW_Registrant__c = registrant.Id,
                PW_Ticket_Type__c = request.attendees[0].ticketTypeId,
                PW_Status__c = status,
                PW_Party_Size__c = request.attendees.size(),
                PW_Source__c = 'Walk-Up',
                PW_Registered_On__c = Datetime.now(),
                PW_Amount_Due__c = amountDue,
                PW_Payment_Status__c = amountDue > 0 ? 'Pending' : 'Not Needed'
            );
        }

        /**
         * One Attendee per person; the first is the registrant.
         * @param registration the saved registration
         * @param registrant the person it is for
         * @return the unsaved Attendees
         */
        List<PW_Attendee__c> attendees(PW_Registration__c registration, Contact registrant) {
            List<PW_Attendee__c> records = new List<PW_Attendee__c>();
            for (PW_AttendeeInputDto attendee : request.attendees) {
                records.add(
                    new PW_Attendee__c(
                        PW_Registration__c = registration.Id,
                        PW_Contact__c = records.isEmpty() ? registrant.Id : null,
                        PW_Guest_Name__c = (attendee.firstName + ' ' + attendee.lastName).trim().abbreviate(120),
                        PW_Ticket_Type__c = attendee.ticketTypeId,
                        PW_Session_Choices__c = attendee.sessionIds == null
                            ? null
                            : String.join(attendee.sessionIds, ',')
                    )
                );
            }
            return records;
        }

        private Boolean isValidParty(List<PW_AttendeeInputDto> party) {
            Boolean valid = party != null && !party.isEmpty() && party.size() <= MAX_PARTY;
            for (PW_AttendeeInputDto attendee : valid ? party : new List<PW_AttendeeInputDto>()) {
                valid &=
                    attendee != null &&
                    String.isNotBlank(attendee.lastName) &&
                    attendee.ticketTypeId?.getSObjectType() == PW_Ticket_Type__c.SObjectType;
            }
            return valid;
        }

        private Boolean isValidEmail(String email) {
            return String.isBlank(email) ||
                (email.length() <= 80 && Pattern.matches('[^@\\s]+@[^@\\s]+\\.[^@\\s]+', email.trim()));
        }
    }
}
