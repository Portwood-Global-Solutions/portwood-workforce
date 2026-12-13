/**
 * The Swaps part of the Swaps service: a person offers a shift they cannot make, an eligible person
 * claims it, and a coordinator approves (or it approves itself when Approve Swaps Automatically is
 * on). Approval moves the booking (PW_SwapMoves), so the shift's filled count does not change.
 * Nothing here assumes the people are volunteers; any worker's booking can be swapped.
 *
 * Portal operations get an identity already resolved by PW_GuestSwapsResource and read and write
 * through PW_SwapsSwapsSystem, limited to that identity's Contact. Staff operations run in user mode
 * through PW_SwapsSwapsSelector. Emails go out after the change commits (PW_SwapNotices).
 */
public with sharing class PW_SwapsSwapsService implements PW_ISwapsSwapsService {
    private static final Integer MAX_OFFERS = 200;
    private static final Integer MAX_EXPIRED = 2000;
    private static final Integer MAX_NOTE = 255;

    /**
     * The signed-in person offers one of their confirmed shifts to others. Offering it again gives
     * back the open offer.
     * @param identity the resolved portal identity
     * @param assignmentId the person's booking
     * @param note an optional note for whoever claims it, at most 255 characters
     * @return the offer
     */
    public PW_SwapOfferDto offerMyShift(PW_Identity identity, Id assignmentId, String note) {
        Id me = PW_SwapRules.requireSelf(identity);
        PW_SwapRules.checkNote(note, MAX_NOTE);
        Id bookingId = PW_SwapRules.ofType(assignmentId, PW_Assignment__c.SObjectType);
        PW_Assignment__c booking = bookingId == null ? null : PW_SwapsSwapsSystem.bookingOfContact(bookingId, me);
        if (booking == null) {
            throw PW_SwapRules.labeled(PW_SwapRules.NOT_YOURS, 'The booking is not the signed-in person\'s');
        }
        if (booking.PW_Status__c != PW_SwapRules.CONFIRMED) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Only a confirmed booking can be offered');
        }
        PW_SwapRules.refuseTooLate(booking.PW_Shift__r);
        PW_Shift_Swap__c swap = PW_SwapsSwapsSystem.openOfferOn(booking.Id);
        if (swap == null) {
            swap = new PW_Shift_Swap__c(
                PW_Offered_Booking__c = booking.Id,
                PW_Status__c = PW_SwapRules.OFFERED,
                PW_Offered_On__c = Datetime.now(),
                PW_Note__c = String.isBlank(note) ? null : note.trim()
            );
            PW_SwapsSwapsSystem.insertOffer(swap);
            swap.PW_Offered_Booking__r = booking;
        }
        return toOffer(swap);
    }

    /**
     * Offered shifts the signed-in person may claim: not their own, not too soon, not at a time
     * they are already booked, visible to them, and cleared by Eligibility.
     * @param identity the resolved portal identity
     * @return the offers, soonest first
     */
    public List<PW_SwapOfferDto> listSwapOffers(PW_Identity identity) {
        Id me = PW_SwapRules.requireSelf(identity);
        List<PW_Shift_Swap__c> offers = PW_SwapsSwapsSystem.offersFor(me, PW_SwapRules.cutoffFromNow(), MAX_OFFERS);
        List<PW_SwapOfferDto> views = new List<PW_SwapOfferDto>();
        if (offers.isEmpty()) {
            return views;
        }
        Map<Id, PW_Shift__c> shifts = new Map<Id, PW_Shift__c>();
        for (PW_Shift_Swap__c offer : offers) {
            shifts.put(PW_SwapRules.shiftOf(offer).Id, PW_SwapRules.shiftOf(offer));
        }
        Set<Id> visible = PW_SwapClaims.visibleShifts(me, shifts.values());
        Set<String> cleared = PW_SwapEligibility.cleared(new Set<Id>{ me }, visible);
        List<PW_Assignment__c> mine = PW_SwapsSwapsSystem.liveBookingsBetween(
            me,
            PW_SwapRules.shiftOf(offers[0]).PW_Start__c,
            PW_SwapRules.latestEnd(shifts.values())
        );
        for (PW_Shift_Swap__c offer : offers) {
            PW_Shift__c shift = PW_SwapRules.shiftOf(offer);
            if (cleared.contains(PW_SwapEligibility.key(me, shift.Id)) && !PW_SwapClaims.overlaps(mine, shift)) {
                views.add(toOffer(offer));
            }
        }
        return views;
    }

    /**
     * The signed-in person claims an offered shift. It waits for a coordinator unless the org
     * approves swaps automatically.
     * @param identity the resolved portal identity
     * @param swapId the offer
     * @return the swap, Claimed or Approved
     */
    public PW_SwapOfferDto claimSwap(PW_Identity identity, Id swapId) {
        Id me = PW_SwapRules.requireSelf(identity);
        Id offerId = PW_SwapRules.ofType(swapId, PW_Shift_Swap__c.SObjectType);
        PW_Shift_Swap__c swap = offerId == null ? null : PW_SwapsSwapsSystem.swapForUpdate(offerId);
        PW_SwapClaims.refuseClaim(swap, me);
        swap.PW_Status__c = PW_SwapRules.CLAIMED;
        swap.PW_Claimant__c = me;
        swap.PW_Claimed_On__c = Datetime.now();
        swap.PW_Claimant__r = PW_SwapsSwapsSystem.personOf(me);
        PW_SwapNotices notices = new PW_SwapNotices(null);
        PW_SwapMoves moves = new PW_SwapMoves();
        if (PW_SwapRules.autoApprove()) {
            moves.approve(swap, null);
        } else {
            notices.add(swap, swap.PW_Offered_Booking__r.PW_Contact__c, 'PW_Swap_Claimed');
        }
        PW_SwapsSwapsSystem.save(moves.approved.isEmpty() ? new List<SObject>{ swap } : moves.changed(), moves.created);
        moves.announce(notices);
        notices.enqueue();
        return toOffer(swap);
    }

    /**
     * The signed-in person takes back an offer nobody has claimed.
     * @param identity the resolved portal identity
     * @param swapId the offer
     * @return the swap, Withdrawn
     */
    public PW_SwapOfferDto withdrawMyOffer(PW_Identity identity, Id swapId) {
        Id me = PW_SwapRules.requireSelf(identity);
        Id offerId = PW_SwapRules.ofType(swapId, PW_Shift_Swap__c.SObjectType);
        PW_Shift_Swap__c swap = offerId == null ? null : PW_SwapsSwapsSystem.swapForUpdate(offerId);
        if (swap?.PW_Offered_Booking__r.PW_Contact__c != me) {
            throw PW_SwapRules.labeled(PW_SwapRules.NOT_YOURS, 'The swap is not the signed-in person\'s');
        }
        if (swap.PW_Status__c == PW_SwapRules.CLAIMED || swap.PW_Status__c == PW_SwapRules.APPROVED) {
            throw PW_SwapRules.labeled(PW_SwapRules.ALREADY_CLAIMED, 'The swap is ' + swap.PW_Status__c);
        }
        if (swap.PW_Status__c == PW_SwapRules.OFFERED) {
            swap.PW_Status__c = 'Withdrawn';
            PW_SwapsSwapsSystem.save(new List<SObject>{ swap }, new List<SObject>());
        }
        return toOffer(swap);
    }

    /**
     * Claimed swaps waiting for a coordinator, read in user mode.
     * @return the swaps, soonest shift first
     */
    public List<PW_SwapOfferDto> listSwapsForApproval() {
        List<PW_SwapOfferDto> views = new List<PW_SwapOfferDto>();
        for (PW_Shift_Swap__c swap : new PW_SwapsSwapsSelector().claimed()) {
            views.add(toOffer(swap));
        }
        return views;
    }

    /**
     * Approves or declines claimed swaps, in user mode. One result per swap, in the order given;
     * repeated and blank Ids are left out.
     * @param decision the swaps, the outcome, and an optional note for the email
     * @return the outcome for each swap
     */
    public List<PW_RecordResultDto> decideSwaps(PW_SwapDecisionDto decision) {
        return PW_SwapDecisions.decide(decision);
    }

    /**
     * Expires offers and claims on shifts that have started.
     * @param asOf the time to compare with; now when null
     * @return how many swaps expired
     */
    public Integer expireSwaps(Datetime asOf) {
        List<PW_Shift_Swap__c> stale = PW_SwapsSwapsSystem.staleSwaps(asOf ?? Datetime.now(), MAX_EXPIRED);
        for (PW_Shift_Swap__c swap : stale) {
            swap.PW_Status__c = 'Expired';
        }
        PW_SwapsSwapsSystem.save(stale, new List<SObject>());
        return stale.size();
    }

    private static PW_SwapOfferDto toOffer(PW_Shift_Swap__c swap) {
        PW_Shift__c shift = PW_SwapRules.shiftOf(swap);
        PW_SwapOfferDto offer = new PW_SwapOfferDto();
        offer.swapId = swap.Id;
        offer.assignmentId = swap.PW_Offered_Booking__c;
        offer.shiftId = shift.Id;
        offer.shiftName = shift.Name;
        offer.startsAt = shift.PW_Start__c;
        offer.offeredByName = swap.PW_Offered_Booking__r.PW_Contact__r?.Name;
        offer.claimedByName = swap.PW_Claimant__r?.Name;
        offer.status = swap.PW_Status__c;
        offer.note = swap.PW_Note__c;
        return offer;
    }
}
