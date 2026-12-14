/**
 * One Hours.selfCheckIn call (HRS-001): the signed-in person scans the shift's QR code and checks
 * themselves in on their own booking, today, inside the location's geofence when one is set. Tries
 * are counted per person and per network (Check-Ins Per Hour, default 10) before the code is
 * looked at, so guessing codes is slow. Built by `PW_HoursRosterSystem`, which has already
 * required the self scope; it reads with that class's system-mode selector and only ever touches
 * the person's own booking.
 */
public inherited sharing class PW_HoursSelfCheckIn {
    private static final String LABEL_BAD_CODE = 'PW_Error_Hrs_Bad_Code';
    private static final String LABEL_TOO_FAR = 'PW_Error_Hrs_Too_Far';
    private static final String LABEL_ALREADY_IN = 'PW_Error_Hrs_Already_Checked_In';
    private static final Integer CODE_MAX = 16;
    private static final Integer DEFAULT_PER_HOUR = 10;
    private static final Integer HOUR_SECONDS = 3600;
    private static final Decimal MAX_LATITUDE = 90;
    private static final Decimal MAX_LONGITUDE = 180;
    private static final Integer METERS_PER_KM = 1000;
    private static final Set<String> BOOKED = new Set<String>{ 'Requested', 'Confirmed' };
    private static final Set<String> ALREADY_IN = new Set<String>{
        PW_HoursRosterRules.STATUS_CHECKED_IN,
        PW_HoursRosterRules.STATUS_COMPLETED
    };

    private final PW_HoursRosterSelector selector;
    private final Id contactId;

    /**
     * Builds the check-in for one person.
     * @param selector the system-mode selector of `PW_HoursRosterSystem`
     * @param contactId the resolved person
     */
    public PW_HoursSelfCheckIn(PW_HoursRosterSelector selector, Id contactId) {
        this.selector = selector;
        this.contactId = contactId;
    }

    /**
     * Checks the person in.
     * @param request the scanned code and where they are
     * @return their booking after the check-in
     */
    public PW_RosterActionResultDto checkIn(PW_SelfCheckInRequestDto request) {
        String code = checkRequest(request);
        countTry();
        PW_Shift__c shift = selector.selectShiftByCode(code);
        if (shift == null) {
            throw PW_Exception.validation(LABEL_BAD_CODE, 'No shift has that code');
        }
        if (PW_HoursRosterRules.daysFromToday(shift) != 0) {
            throw PW_Exception.validation(PW_HoursRosterRules.LABEL_NOT_TODAY, 'Check in on the day');
        }
        requireNearby(shift.PW_Location__r, request);
        Id bookingId = ownBooking(shift.Id);
        PW_HoursRosterRun run = new PW_HoursRosterRun(selector.selectForRoster(new Set<Id>{ bookingId }))
            .inMode(AccessLevel.SYSTEM_MODE);
        PW_RosterActionDto tap = new PW_RosterActionDto();
        tap.assignmentId = bookingId;
        tap.action = 'CheckIn';
        tap.at = Datetime.now();
        List<PW_RosterActionResultDto> results = new List<PW_RosterActionResultDto>{ run.apply(tap) };
        run.save(results);
        return results[0];
    }

    private static String checkRequest(PW_SelfCheckInRequestDto request) {
        String code = request?.shiftCode?.trim();
        if (String.isBlank(code) || code.length() > CODE_MAX) {
            throw PW_HoursRosterRules.invalid('A check-in code is needed');
        }
        checkPlace(request.latitude, request.longitude);
        return code;
    }

    private static void checkPlace(Decimal latitude, Decimal longitude) {
        if ((latitude == null) != (longitude == null)) {
            throw PW_HoursRosterRules.invalid('A latitude needs a longitude');
        }
        if (latitude != null && (latitude.abs() > MAX_LATITUDE || longitude.abs() > MAX_LONGITUDE)) {
            throw PW_HoursRosterRules.invalid('The location is out of range');
        }
    }

    private void countTry() {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance('Default');
        Decimal perHour = settings?.PW_Check_Ins_Per_Hour__c;
        Integer max = perHour == null || perHour < 1 ? DEFAULT_PER_HOUR : perHour.intValue();
        Map<String, Boolean> allowed = PW_RateLimiter.tryAcquire(
            new List<String>{ 'checkin:contact:' + contactId, 'checkin:ip:' + PW_SourceNetwork.subject(null) },
            max,
            HOUR_SECONDS
        );
        if (allowed.values().contains(false)) {
            throw PW_Exception.rateLimited('Too many check-in tries');
        }
    }

    private static void requireNearby(PW_Location__c place, PW_SelfCheckInRequestDto request) {
        Decimal meters = place?.PW_Geofence_Meters__c;
        Decimal placeLatitude = place?.PW_Geolocation__Latitude__s;
        if (meters == null || placeLatitude == null) {
            return;
        }
        Boolean far =
            request.latitude == null ||
            Location.getDistance(
                Location.newInstance(request.latitude, request.longitude),
                Location.newInstance(placeLatitude, place.PW_Geolocation__Longitude__s),
                'km'
            ) * METERS_PER_KM > meters;
        if (far) {
            throw new PW_Exception('Outside the geofence').withLabelKey(LABEL_TOO_FAR);
        }
    }

    private Id ownBooking(Id shiftId) {
        for (PW_Assignment__c booking : selector.selectOnShiftFor(shiftId, contactId)) {
            if (ALREADY_IN.contains(booking.PW_Status__c)) {
                throw new PW_Exception('Already checked in').withLabelKey(LABEL_ALREADY_IN);
            }
            if (BOOKED.contains(booking.PW_Status__c)) {
                return booking.Id;
            }
        }
        throw PW_Exception.validation(LABEL_BAD_CODE, 'No booking on this shift');
    }
}
