/**
 * The CheckIn part of the Kiosk service: a kiosk finds people on today's list at its place, checks
 * them in and out, registers walk-ups, scans event tickets, and hands out equipment. Every caller is
 * a kiosk's portal session that the generated PW_GuestKioskResource has already resolved; each
 * operation reads the kiosk's own device and acts only on its place and today, its event, and the
 * equipment kept at its location. Records are read and saved through PW_KioskCheckInSystem; answers
 * are allow-listed DTOs with first names and last initials. Reached through
 * PW_KioskServices.checkIn().
 */
public with sharing class PW_KioskCheckInService implements PW_IKioskCheckInService {
    /** Label key: a real assignment on another place's or another day's list. */
    public static final String LABEL_NOT_HERE = 'PW_Error_Ksk_Not_Here';
    /** Label key: no more of that item is free. */
    public static final String LABEL_EQUIPMENT_OUT = 'PW_Error_Ksk_Equipment_Out';
    /** Label key: check-out before check-in. */
    public static final String LABEL_NOT_CHECKED_IN = 'PW_Error_Hrs_Not_Checked_In';
    /** The most walk-ups one kiosk registers in an hour. */
    public static final Integer WALK_INS_PER_HOUR = 30;

    private static final String CHECKED_IN = 'Checked In';
    private static final String COMPLETED = 'Completed';
    private static final String CONFIRMED = 'Confirmed';
    private static final String MODE_WALK_INS = 'Walk-Ins';
    private static final String MODE_TICKETS = 'Tickets';
    private static final Integer MAX_SEARCH = 80;
    private static final Integer MAX_CODE = 64;
    private static final Integer HOUR_SECONDS = 3600;
    private static final PW_KioskCheckInSystem.Desk DESK = new PW_KioskCheckInSystem.Desk();
    private static final String CHECK_OUT = 'CheckOut';
    private static final Set<String> ACTIONS = new Set<String>{ CHECK_OUT, 'Return' };
    private static final Integer MAX_ITEMS = 20;
    private static final Map<String, String> SCAN_LABELS = new Map<String, String>{
        'Admitted' => 'events.scan.admitted',
        'AlreadyAdmitted' => 'events.scan.alreadyAdmitted',
        'WrongEvent' => 'events.scan.wrongEvent',
        'Cancelled' => 'events.scan.cancelled',
        'NotFound' => 'events.scan.notFound'
    };

    /**
     * People on today's list at this kiosk whose first or last name starts with the text, or
     * everyone on the shift whose QR poster code is the text.
     * @param identity a kiosk's identity
     * @param searchText 1 to 80 characters
     * @return the matches, first name and last initial only
     */
    public List<PW_KioskSearchResultDto> searchRoster(PW_Identity identity, String searchText) {
        String text = searchText?.trim();
        if (String.isBlank(text) || text.length() > MAX_SEARCH) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Search needs 1 to 80 characters');
        }
        List<PW_Assignment__c> rows = PW_KioskCheckInSystem.rosterMatches(kioskDay(identity), text);
        PW_KioskCheckInSystem.Waivers waivers = new PW_KioskCheckInSystem.Waivers(rows);
        List<PW_KioskSearchResultDto> results = new List<PW_KioskSearchResultDto>();
        for (PW_Assignment__c row : rows) {
            PW_KioskSearchResultDto result = new PW_KioskSearchResultDto();
            result.assignmentId = row.Id;
            result.displayName = displayName(row.PW_Contact__r?.FirstName, row.PW_Contact__r?.LastName);
            result.shiftName = row.PW_Shift__r.Name;
            result.startsAt = row.PW_Shift__r.PW_Start__c;
            result.status = row.PW_Status__c;
            result.waiverNeeded = !waivers.toSign(row.PW_Contact__c, row.PW_Shift__r.PW_Role__c).isEmpty();
            results.add(result);
        }
        return results;
    }

    /**
     * Checks someone on today's list in, and lists the waivers they must sign first.
     * @param identity a kiosk's identity
     * @param assignmentId the assignment
     * @return what the kiosk shows
     */
    public PW_KioskCheckInResultDto kioskCheckIn(PW_Identity identity, Id assignmentId) {
        PW_Assignment__c booking = bookingToday(kioskDay(identity), assignmentId);
        if (booking.PW_Status__c == CONFIRMED) {
            booking.PW_Status__c = CHECKED_IN;
            booking.PW_Check_In_Time__c = Datetime.now();
            save(booking, CONFIRMED);
        }
        PW_KioskCheckInResultDto result = resultFor(booking);
        result.waiversToSign = new PW_KioskCheckInSystem.Waivers(new List<PW_Assignment__c>{ booking })
            .toSign(booking.PW_Contact__c, booking.PW_Shift__r.PW_Role__c);
        return result;
    }

    /**
     * Checks someone out; hours come from the check-in and check-out times. A kiosk never refuses a
     * check-out: hours past the daily limit are cut to what fits and left Pending (PW_HoursRules).
     * @param identity a kiosk's identity
     * @param assignmentId the assignment
     * @return what the kiosk shows, with the equipment they still have out
     */
    public PW_KioskCheckInResultDto kioskCheckOut(PW_Identity identity, Id assignmentId) {
        PW_Assignment__c booking = bookingToday(kioskDay(identity), assignmentId);
        if (booking.PW_Status__c != CHECKED_IN || booking.PW_Check_In_Time__c == null) {
            throw new PW_Exception('Not checked in').withLabelKey(LABEL_NOT_CHECKED_IN);
        }
        Datetime now = Datetime.now();
        booking.PW_Status__c = COMPLETED;
        booking.PW_Check_Out_Time__c = now;
        PW_HoursRules.aroundBookings(new List<PW_Assignment__c>{ booking }, AccessLevel.SYSTEM_MODE)
            .recordCheckOut(
                booking,
                PW_HoursRules.hoursBetween(booking.PW_Check_In_Time__c, now),
                PW_HoursRules.hoursStatus(booking.PW_Shift__r.PW_Role__r?.PW_Program__r?.PW_Hours_Approval_Mode__c)
            );
        save(booking, CHECKED_IN);
        PW_KioskCheckInResultDto result = resultFor(booking);
        for (PW_Equipment_Loan__c loan : PW_KioskCheckInSystem.loansOut(booking.PW_Contact__c)) {
            result.equipmentDue.add(loan.PW_Equipment__r.Name);
        }
        return result;
    }

    /**
     * Registers a walk-up for a shift today at this kiosk's place, when the kiosk has the Walk-Ins
     * mode, and checks them in. A kiosk always saves a new Contact: matching an existing person by
     * email at a public tablet would let anyone act as them. Staff merge duplicates later.
     * @param identity a kiosk's identity
     * @param request the walk-up's answers
     * @return what the kiosk shows, with the waivers they sign next
     */
    public PW_KioskCheckInResultDto kioskWalkIn(PW_Identity identity, PW_WalkInRequestDto request) {
        DESK.validate(request);
        PW_KioskCheckInSystem.KioskDay day = kioskDay(identity);
        day.requireMode(MODE_WALK_INS);
        PW_RateLimiter.check('kiosk-walkin:device:' + day.deviceId, WALK_INS_PER_HOUR, HOUR_SECONDS);
        PW_Shift__c shift = PW_KioskCheckInSystem.shift(request.shiftId);
        if (shift == null) {
            throw new PW_Exception('Not a shift').withLabelKey(LABEL_NOT_HERE);
        }
        if (!day.holds(shift)) {
            throw new PW_Exception('The shift is not today at this kiosk').withLabelKey(LABEL_NOT_HERE);
        }
        Contact person = DESK.newPerson(request);
        PW_KioskCheckInSystem.insertAll(new List<SObject>{ person });
        PW_Assignment__c booking = new PW_Assignment__c(
            PW_Shift__c = shift.Id,
            PW_Contact__c = person.Id,
            PW_Status__c = CHECKED_IN,
            PW_Source__c = 'Kiosk',
            PW_Check_In_Time__c = Datetime.now()
        );
        PW_KioskCheckInSystem.insertAll(new List<SObject>{ booking });
        PW_KioskCheckInResultDto result = new PW_KioskCheckInResultDto();
        result.assignmentId = booking.Id;
        result.status = CHECKED_IN;
        result.displayName = displayName(person.FirstName, person.LastName);
        result.equipmentDue = new List<String>();
        result.waiversToSign = new PW_KioskCheckInSystem.Waivers(shift.PW_Role__c).toSign(person.Id, shift.PW_Role__c);
        return result;
    }

    /**
     * Scans an event ticket at a kiosk in Tickets mode, for the kiosk's own event. Admitting marks
     * the Registration Attended and stamps each Attendee's check-in time, as the staff scan does.
     * @param identity a kiosk's identity
     * @param ticketCode the code inside the QR image, at most 64 characters
     * @return what the scanner shows
     */
    public PW_ScanResultDto kioskScanTicket(PW_Identity identity, String ticketCode) {
        String code = ticketCode?.trim().toUpperCase();
        if (String.isBlank(code) || code.length() > MAX_CODE) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A scan needs a code of 1 to 64 characters');
        }
        PW_KioskCheckInSystem.KioskDay day = kioskDay(identity);
        day.requireMode(MODE_TICKETS);
        PW_Registration__c registration = PW_KioskCheckInSystem.registrationByCode(code);
        String outcome = DESK.outcomeOf(registration, day.eventId);
        PW_ScanResultDto result = new PW_ScanResultDto();
        result.outcome = outcome;
        result.messageKey = SCAN_LABELS.get(outcome);
        if (outcome == 'NotFound' || outcome == 'WrongEvent') {
            return result;
        }
        if (outcome == 'Admitted') {
            DESK.admit(registration);
        }
        result.registrationId = registration.Id;
        result.partyName = displayName(
            registration.PW_Registrant__r?.FirstName,
            registration.PW_Registrant__r?.LastName
        );
        result.partySize = registration.PW_Party_Size__c?.intValue();
        return result;
    }

    /**
     * Hands out or takes back equipment kept at this kiosk's location, for someone on today's list.
     * @param identity a kiosk's identity
     * @param request the assignment, up to 20 items, and CheckOut or Return
     * @return one entry per item, with who has it now
     */
    public List<PW_EquipmentViewDto> kioskEquipment(PW_Identity identity, PW_EquipmentRequestDto request) {
        Lending lending = new Lending(request);
        PW_KioskCheckInSystem.KioskDay day = kioskDay(identity);
        PW_Assignment__c booking = bookingToday(day, request.assignmentId);
        lending.load(day.locationId);
        lending.apply(booking);
        return lending.views();
    }

    private static PW_KioskCheckInSystem.KioskDay kioskDay(PW_Identity identity) {
        PW_Kiosk_Device__c device = PW_KioskCheckInSystem.activeDevice(identity.kioskDeviceId);
        if (device == null) {
            throw PW_Exception.notAuthorized('The kiosk is gone or turned off');
        }
        return new PW_KioskCheckInSystem.KioskDay(device);
    }

    // A real assignment that is not on today's list here answers Not Here; anything else, Not Authorized.
    private static PW_Assignment__c bookingToday(PW_KioskCheckInSystem.KioskDay day, Id assignmentId) {
        PW_Assignment__c booking = assignmentId?.getSObjectType() == PW_Assignment__c.SObjectType
            ? PW_KioskCheckInSystem.assignmentForUpdate(assignmentId)
            : null;
        if (booking == null) {
            throw new PW_Exception('Not an assignment').withLabelKey(LABEL_NOT_HERE);
        }
        if (!day.holds(booking.PW_Shift__r) || !PW_KioskCheckInSystem.ON_LIST.contains(booking.PW_Status__c)) {
            throw new PW_Exception('Not on today\'s list at this kiosk').withLabelKey(LABEL_NOT_HERE);
        }
        return booking;
    }

    private static void save(PW_Assignment__c booking, String before) {
        PW_KioskCheckInSystem.updateAll(
            new List<SObject>{
                new PW_Assignment__c(
                    Id = booking.Id,
                    PW_Status__c = booking.PW_Status__c,
                    PW_Check_In_Time__c = booking.PW_Check_In_Time__c,
                    PW_Check_Out_Time__c = booking.PW_Check_Out_Time__c,
                    PW_Hours__c = booking.PW_Hours__c,
                    PW_Hours_Status__c = booking.PW_Hours_Status__c
                )
            }
        );
        EventBus.publish(
            new PW_Assignment_Changed__e(
                PW_Record_Id__c = booking.Id,
                PW_Shift_Id__c = booking.PW_Shift__c,
                PW_Contact_Id__c = booking.PW_Contact__c,
                PW_Change_Type__c = booking.PW_Status__c,
                PW_Old_Status__c = before,
                PW_New_Status__c = booking.PW_Status__c
            )
        );
    }

    private static PW_KioskCheckInResultDto resultFor(PW_Assignment__c booking) {
        PW_KioskCheckInResultDto result = new PW_KioskCheckInResultDto();
        result.assignmentId = booking.Id;
        result.status = booking.PW_Status__c;
        result.displayName = displayName(booking.PW_Contact__r?.FirstName, booking.PW_Contact__r?.LastName);
        result.waiversToSign = new List<PW_WaiverToSignDto>();
        result.equipmentDue = new List<String>();
        return result;
    }

    /**
     * A first name and last initial, the most a kiosk shows of anyone.
     * @param first the first name
     * @param last the last name
     * @return for example "Ava R."
     */
    @TestVisible
    private static String displayName(String first, String last) {
        String initial = String.isBlank(last) ? '' : ' ' + last.trim().left(1) + '.';
        return ((first ?? '').trim() + initial).trim();
    }

    /**
     * One equipment request: the items, checked against the kiosk's location, and the loans it
     * opens or closes.
     */
    private class Lending {
        final PW_EquipmentRequestDto request;
        final Set<Id> itemIds = new Set<Id>();
        Map<Id, PW_Equipment__c> items;
        final Map<Id, List<PW_Equipment_Loan__c>> outByItem = new Map<Id, List<PW_Equipment_Loan__c>>();
        final Map<Id, String> heldBy = new Map<Id, String>();

        /**
         * Checks the request's shape.
         * @param request the request
         */
        Lending(PW_EquipmentRequestDto request) {
            this.request = request;
            List<Id> asked = request?.equipmentIds ?? new List<Id>();
            itemIds.addAll(asked);
            itemIds.remove(null);
            Boolean shaped = request?.assignmentId != null && ACTIONS.contains(request.action);
            Boolean sized = !asked.isEmpty() && asked.size() <= MAX_ITEMS && itemIds.size() == asked.size();
            if (!shaped || !sized || !allEquipment()) {
                throw PW_Exception.validation(
                    PW_Exception.LABEL_VALIDATION,
                    'Equipment needs an assignment, 1 to 20 items, and an action'
                );
            }
        }

        private Boolean allEquipment() {
            for (Id itemId : itemIds) {
                if (itemId.getSObjectType() != PW_Equipment__c.SObjectType) {
                    return false;
                }
            }
            return true;
        }

        /**
         * Reads the items; every one must be kept at the kiosk's location.
         * @param locationId the kiosk's location
         */
        void load(Id locationId) {
            items = PW_KioskCheckInSystem.equipmentWithLoans(itemIds);
            for (Id itemId : itemIds) {
                PW_Equipment__c item = items.get(itemId);
                if (item == null || locationId == null || item.PW_Location__c != locationId) {
                    throw new PW_Exception('The item is not kept at this kiosk').withLabelKey(LABEL_NOT_HERE);
                }
                outByItem.put(itemId, new List<PW_Equipment_Loan__c>(item.PW_Loans__r));
                heldBy.put(itemId, latestHolder(item.PW_Loans__r));
            }
        }

        /**
         * Opens a loan per item for the person, or closes the loans they have out.
         * @param booking the person's assignment today
         */
        void apply(PW_Assignment__c booking) {
            if (request.action == CHECK_OUT) {
                PW_KioskCheckInSystem.insertAll(lendAll(booking));
                return;
            }
            List<SObject> changes = new List<SObject>();
            Datetime now = Datetime.now();
            for (Id itemId : itemIds) {
                List<PW_Equipment_Loan__c> out = outByItem.get(itemId);
                changes.addAll(returned(out, booking.PW_Contact__c, now));
                heldBy.put(itemId, latestHolder(out));
            }
            if (!changes.isEmpty()) {
                PW_KioskCheckInSystem.updateAll(changes);
            }
        }

        private List<SObject> lendAll(PW_Assignment__c booking) {
            List<SObject> loans = new List<SObject>();
            Datetime now = Datetime.now();
            String borrower = displayName(booking.PW_Contact__r?.FirstName, booking.PW_Contact__r?.LastName);
            for (Id itemId : itemIds) {
                if (free(itemId) <= 0) {
                    throw new PW_Exception('That item is already checked out').withLabelKey(LABEL_EQUIPMENT_OUT);
                }
                PW_Equipment_Loan__c loan = new PW_Equipment_Loan__c(
                    PW_Equipment__c = itemId,
                    PW_Contact__c = booking.PW_Contact__c,
                    PW_Booking__c = booking.Id,
                    PW_Lent_At__c = now,
                    PW_Quantity__c = 1,
                    PW_Status__c = 'Out'
                );
                loans.add(loan);
                outByItem.get(itemId).add(loan);
                heldBy.put(itemId, borrower);
            }
            return loans;
        }

        private List<SObject> returned(List<PW_Equipment_Loan__c> out, Id contactId, Datetime now) {
            List<SObject> changes = new List<SObject>();
            for (Integer index = out.size() - 1; index >= 0; index--) {
                if (out[index].PW_Contact__c == contactId) {
                    changes.add(
                        new PW_Equipment_Loan__c(Id = out[index].Id, PW_Returned_At__c = now, PW_Status__c = 'Returned')
                    );
                    out.remove(index);
                }
            }
            return changes;
        }

        // The loans come newest first.
        private String latestHolder(List<PW_Equipment_Loan__c> out) {
            return out.isEmpty() ? null : displayName(out[0].PW_Contact__r?.FirstName, out[0].PW_Contact__r?.LastName);
        }

        private Decimal free(Id itemId) {
            Decimal taken = 0;
            for (PW_Equipment_Loan__c loan : outByItem.get(itemId)) {
                taken += loan.PW_Quantity__c ?? 1;
            }
            return (items.get(itemId).PW_Quantity__c ?? 1) - taken;
        }

        /**
         * One view per item, after the change.
         * @return the views
         */
        List<PW_EquipmentViewDto> views() {
            List<PW_EquipmentViewDto> result = new List<PW_EquipmentViewDto>();
            for (Id itemId : itemIds) {
                PW_EquipmentViewDto view = new PW_EquipmentViewDto();
                view.equipmentId = itemId;
                view.name = items.get(itemId).Name;
                view.available = free(itemId) > 0;
                view.heldByName = heldBy.get(itemId);
                result.add(view);
            }
            return result;
        }
    }
}
