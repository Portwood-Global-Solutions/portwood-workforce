/**
 * Moves waitlisted registrations into freed event spots, oldest place first, stopping at the first
 * party that does not fit so nobody is skipped, and renumbers everyone still waiting from 1. A free
 * ticket is booked at once; a paid ticket is held for payment until a given time (D12), or, with no
 * hold time, stays first in line.
 */
public inherited sharing class PW_EventRegistrationOnlineWaitlist {
    /** The changes to save: moved-up registrations and new places in line. */
    public List<PW_Registration__c> changed { get; private set; }
    /** The registrations that moved up, with their new QR codes, for the ticket emails. */
    public List<PW_Registration__c> promoted { get; private set; }
    /** The paid registrations now held for payment, for the checkout request and the hold emails. */
    public List<PW_Registration__c> held { get; private set; }
    private final Datetime holdUntil;
    private final Map<Id, PW_Event__c> eventById;
    private final Map<Id, Integer> heldByEvent = new Map<Id, Integer>();
    private final Map<Id, List<PW_Registration__c>> lineByEvent = new Map<Id, List<PW_Registration__c>>();

    /**
     * Works out who moves up.
     * @param events the events with Capacity and Reserved Spots
     * @param live their registrations that hold a spot or wait, in waitlist order, without any
     *     that are leaving, such as a held seat whose hold ran out
     * @param holdUntil when a paid seat's hold ends; null keeps a paid ticket first in line
     */
    public PW_EventRegistrationOnlineWaitlist(
        List<PW_Event__c> events,
        List<PW_Registration__c> live,
        Datetime holdUntil
    ) {
        changed = new List<PW_Registration__c>();
        promoted = new List<PW_Registration__c>();
        held = new List<PW_Registration__c>();
        this.holdUntil = holdUntil;
        eventById = new Map<Id, PW_Event__c>(events);
        for (PW_Registration__c registration : live) {
            if (eventById.containsKey(registration.PW_Event__c)) {
                sort(registration);
            }
        }
        for (Id eventId : lineByEvent.keySet()) {
            moveUp(lineByEvent.get(eventId), spotsLeft(eventById.get(eventId)));
        }
    }

    /**
     * Queues a ticket email for each registration that moved up.
     * @param notices the emails to add to
     */
    public void addTickets(PW_EventRegistrationOnlineNotices notices) {
        for (PW_Registration__c registration : promoted) {
            notices.ticket(registration, eventById.get(registration.PW_Event__c));
        }
    }

    /**
     * Queues the hold email, with the payment deadline, for each paid seat now held.
     * @param notices the emails to add to
     */
    public void addHolds(PW_EventRegistrationOnlineNotices notices) {
        for (PW_Registration__c registration : held) {
            notices.seatHeld(registration, eventById.get(registration.PW_Event__c));
        }
    }

    private void sort(PW_Registration__c registration) {
        Id eventId = registration.PW_Event__c;
        if (registration.PW_Status__c != PW_EventRegistrationOnlineRules.WAITLISTED) {
            Integer held = heldByEvent.containsKey(eventId) ? heldByEvent.get(eventId) : 0;
            heldByEvent.put(eventId, held + PW_EventRegistrationOnlineUsage.partyOf(registration));
            return;
        }
        if (!lineByEvent.containsKey(eventId)) {
            lineByEvent.put(eventId, new List<PW_Registration__c>());
        }
        lineByEvent.get(eventId).add(registration);
    }

    private Integer spotsLeft(PW_Event__c event) {
        if (event.PW_Capacity__c == null) {
            return null;
        }
        Integer held = heldByEvent.containsKey(event.Id) ? heldByEvent.get(event.Id) : 0;
        Integer reserved = event.PW_Reserved_Spots__c == null ? 0 : event.PW_Reserved_Spots__c.intValue();
        return event.PW_Capacity__c.intValue() - held - reserved;
    }

    private void moveUp(List<PW_Registration__c> line, Integer spotsLeft) {
        Integer left = spotsLeft;
        Integer place = 0;
        for (PW_Registration__c registration : line) {
            Integer party = PW_EventRegistrationOnlineUsage.partyOf(registration);
            if (place == 0 && mayMove(registration) && PW_EventRegistrationOnlineUsage.fits(left, party)) {
                left = left == null ? null : left - party;
                moveIn(registration);
            } else {
                place++;
                renumber(registration, place);
            }
        }
    }

    private Boolean mayMove(PW_Registration__c registration) {
        return holdUntil != null || !isPaid(registration);
    }

    private static Boolean isPaid(PW_Registration__c registration) {
        return (registration.PW_Amount_Due__c ?? 0) > 0;
    }

    private void moveIn(PW_Registration__c registration) {
        if (isPaid(registration)) {
            hold(registration);
        } else {
            promote(registration);
        }
    }

    private void hold(PW_Registration__c registration) {
        registration.PW_Status__c = PW_EventRegistrationOnlineRules.REGISTERED;
        registration.PW_Check_In_Ref__c = PW_EventRegistrationOnlineRules.newTicketCode();
        registration.PW_Payment_Status__c = PW_EventRegistrationOnlineRules.PENDING;
        registration.PW_Hold_Expires__c = holdUntil;
        held.add(registration);
        changed.add(
            new PW_Registration__c(
                Id = registration.Id,
                PW_Status__c = registration.PW_Status__c,
                PW_Waitlist_Position__c = null,
                PW_Check_In_Ref__c = registration.PW_Check_In_Ref__c,
                PW_Payment_Status__c = registration.PW_Payment_Status__c,
                PW_Hold_Expires__c = registration.PW_Hold_Expires__c
            )
        );
    }

    private void promote(PW_Registration__c registration) {
        registration.PW_Status__c = PW_EventRegistrationOnlineRules.REGISTERED;
        registration.PW_Check_In_Ref__c = PW_EventRegistrationOnlineRules.newTicketCode();
        promoted.add(registration);
        changed.add(
            new PW_Registration__c(
                Id = registration.Id,
                PW_Status__c = registration.PW_Status__c,
                PW_Waitlist_Position__c = null,
                PW_Check_In_Ref__c = registration.PW_Check_In_Ref__c
            )
        );
    }

    private void renumber(PW_Registration__c registration, Integer place) {
        if (registration.PW_Waitlist_Position__c != place) {
            changed.add(new PW_Registration__c(Id = registration.Id, PW_Waitlist_Position__c = place));
        }
    }
}
