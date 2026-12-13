/**
 * Fills freed spots on events from their waitlists (D12). First releases held paid seats whose Hold
 * Expires has passed unpaid (Status Cancelled, Payment Status Expired, PW_Event_Hold_Expired), then
 * moves the line up: a free ticket is booked and gets PW_Event_Ticket; a paid ticket is held for
 * Paid Seat Hold Hours, ProviderSlots.requestCheckout saves its checkout request, and
 * PW_Event_Seat_Held tells the person the deadline.
 *
 * When the payments slot refuses the checkout request, the holds are undone with one more update
 * (no savepoint, so the budget holds), the paid person stays first in line, free tickets ahead of
 * them still move, and an Error Log names the Payment slot.
 *
 * The caller reads the events and registrations: the service in user mode, the cancel's Queueable
 * through PW_EventRegistrationOnlineSystem. Saves go through PW_EventRegistrationOnlineSystem,
 * because Waitlist Position, Hold Expires, and Payment Status are system managed.
 */
public inherited sharing class PW_EventRegistrationOnlineHolds {
    /** Payment Status of a held seat that was not paid in time. */
    public static final String EXPIRED = 'Expired';
    private static final String SOURCE = 'PW_EventRegistrationOnlineHolds: Payment slot';
    private static final Integer DEFAULT_HOLD_HOURS = 48;
    private static final List<String> RESTORED_FIELDS = new List<String>{
        'PW_Status__c',
        'PW_Waitlist_Position__c',
        'PW_Check_In_Ref__c',
        'PW_Payment_Status__c',
        'PW_Hold_Expires__c'
    };

    private final List<PW_Event__c> events;
    private final Map<Id, PW_Event__c> eventById;
    private final Map<Id, PW_Registration__c> original;
    private final List<PW_Registration__c> released = new List<PW_Registration__c>();
    private final List<PW_Registration__c> staying = new List<PW_Registration__c>();

    /**
     * Finds the held seats whose hold has run out.
     * @param events published events with their capacity, start, and Location name
     * @param live their registrations that hold a spot or wait, in waitlist order, with Amount Due,
     *     Payment Status, and Hold Expires
     */
    public PW_EventRegistrationOnlineHolds(List<PW_Event__c> events, List<PW_Registration__c> live) {
        this.events = events;
        eventById = new Map<Id, PW_Event__c>(events);
        original = new Map<Id, PW_Registration__c>(live.deepClone(true, true, true));
        Datetime now = Datetime.now();
        for (PW_Registration__c registration : live) {
            if (isExpiredHold(registration, now)) {
                released.add(registration);
            } else {
                staying.add(registration);
            }
        }
    }

    /**
     * Releases expired holds, moves each line up, asks for payment for the held seats, saves, and
     * sends the emails.
     * @return how many registrations were booked or held
     */
    public Integer fill() {
        PW_EventRegistrationOnlineWaitlist line = plan(holdUntil());
        List<PW_Registration__c> tried = withReleases(line.changed);
        PW_EventRegistrationOnlineSystem.updateRegistrations(tried);
        if (!line.held.isEmpty()) {
            try {
                PW_ProviderSlotsServices.payments()
                    .requestCheckout(new List<Id>(new Map<Id, PW_Registration__c>(line.held).keySet()));
            } catch (PW_Exception error) {
                PW_ErrorLog.log(SOURCE, error);
                line = plan(null);
                PW_EventRegistrationOnlineSystem.updateRegistrations(undo(tried, withReleases(line.changed)));
            }
        }
        PW_EventRegistrationOnlineNotices notices = new PW_EventRegistrationOnlineNotices();
        for (PW_Registration__c registration : released) {
            notices.holdExpired(registration, eventById.get(registration.PW_Event__c));
        }
        line.addTickets(notices);
        line.addHolds(notices);
        notices.send();
        return line.promoted.size() + line.held.size();
    }

    /**
     * Whether a registration is a held paid seat whose Hold Expires has passed unpaid.
     * @param registration the registration
     * @param now the time to compare with
     * @return true when the hold has run out
     */
    public static Boolean isExpiredHold(PW_Registration__c registration, Datetime now) {
        return registration.PW_Status__c == PW_EventRegistrationOnlineRules.REGISTERED &&
            registration.PW_Payment_Status__c == PW_EventRegistrationOnlineRules.PENDING &&
            registration.PW_Hold_Expires__c != null &&
            registration.PW_Hold_Expires__c < now;
    }

    // Works out the line on a fresh copy, so a second plan starts from what was read.
    private PW_EventRegistrationOnlineWaitlist plan(Datetime holdUntil) {
        return new PW_EventRegistrationOnlineWaitlist(events, staying.deepClone(true, true, true), holdUntil);
    }

    private List<PW_Registration__c> withReleases(List<PW_Registration__c> changed) {
        List<PW_Registration__c> all = new List<PW_Registration__c>();
        for (PW_Registration__c registration : released) {
            all.add(
                new PW_Registration__c(
                    Id = registration.Id,
                    PW_Status__c = PW_EventRegistrationOnlineRules.CANCELLED,
                    PW_Payment_Status__c = EXPIRED
                )
            );
        }
        all.addAll(changed);
        return all;
    }

    // One update that puts every row the first plan touched back as it was read, then applies the
    // second plan.
    private List<PW_Registration__c> undo(List<PW_Registration__c> tried, List<PW_Registration__c> wanted) {
        Map<Id, PW_Registration__c> byId = new Map<Id, PW_Registration__c>();
        for (PW_Registration__c registration : tried) {
            byId.put(registration.Id, restored(original.get(registration.Id)));
        }
        for (PW_Registration__c registration : wanted) {
            PW_Registration__c target = byId.containsKey(registration.Id)
                ? byId.get(registration.Id)
                : new PW_Registration__c(Id = registration.Id);
            Map<String, Object> values = registration.getPopulatedFieldsAsMap();
            for (String field : RESTORED_FIELDS) {
                if (values.containsKey(field)) {
                    target.put(field, values.get(field));
                }
            }
            byId.put(registration.Id, target);
        }
        return byId.values();
    }

    private static PW_Registration__c restored(PW_Registration__c read) {
        PW_Registration__c row = new PW_Registration__c(Id = read.Id);
        for (String field : RESTORED_FIELDS) {
            row.put(field, read.get(field));
        }
        return row;
    }

    private static Datetime holdUntil() {
        PW_Settings__mdt current = PW_EventRegistrationOnlineRules.settings();
        Decimal hours = current?.PW_Paid_Hold_Hours__c;
        return Datetime.now().addHours(hours == null ? DEFAULT_HOLD_HOURS : hours.intValue());
    }
}
