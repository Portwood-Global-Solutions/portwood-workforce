/**
 * The Offline part of the Kiosk service: rosters a shift lead's device or a kiosk caches for the
 * day, and the replay of check-ins made without signal. Every caller is a portal session the
 * generated PW_GuestKioskResource has already resolved: a lead acts only on shifts they lead, and a
 * kiosk only on shifts today at its own place. Records are read and saved through
 * PW_KioskOfflineSystem; answers are allow-listed DTOs. A kiosk sees first names and last initials
 * and no emergency contacts. Reached through PW_KioskServices.offline().
 */
public with sharing class PW_KioskOfflineService implements PW_IKioskOfflineService {
    /** The most offline actions one sync takes. */
    public static final Integer MAX_ACTIONS = 200;

    private static final String NOT_YOUR_SHIFT = 'PW_Error_Hrs_Not_Your_Shift';
    private static final String NOT_HERE = 'PW_Error_Ksk_Not_Here';
    private static final Integer REFS_LIMIT = 255;
    // The contract's clientRef maxLength: a longer ref would not fit beside others in Offline
    // Actions Applied and would be dropped at once, so its replay would apply twice.
    private static final Integer CLIENT_REF_MAX = 64;
    private static final Set<String> ACTIONS = new Set<String>{ 'CheckIn', 'CheckOut', 'NoShow', 'Undo' };
    private static final Map<String, String> STATUS_AFTER = new Map<String, String>{
        'CheckIn' => 'Checked In',
        'CheckOut' => 'Completed',
        'NoShow' => 'No Show',
        'Undo' => 'Confirmed'
    };

    /**
     * Today's roster for a shift the signed-in lead leads, with emergency contacts.
     * @param identity a lead's identity
     * @param shiftId the shift
     * @return the roster to cache until the end of the shift's day
     */
    public PW_OfflineRosterDto getOfflineRoster(PW_Identity identity, Id shiftId) {
        Id lead = identity.contactId;
        PW_Shift__c shift = shiftId?.getSObjectType() == PW_Shift__c.SObjectType
            ? PW_KioskOfflineSystem.shiftWithRoster(shiftId)
            : null;
        if (shift == null) {
            throw new PW_Exception('Not a shift').withLabelKey(NOT_YOUR_SHIFT);
        }
        if (shift.PW_Lead_Contact__c != lead) {
            throw new PW_Exception('The lead does not lead this shift').withLabelKey(NOT_YOUR_SHIFT);
        }
        return roster(shift, true);
    }

    /**
     * Today's rosters at the kiosk's own place, without emergency contacts.
     * @param identity a kiosk's identity
     * @return one roster per shift that starts today at the kiosk's location or event
     */
    public List<PW_OfflineRosterDto> getKioskOfflineRoster(PW_Identity identity) {
        KioskDay day = kioskDay(identity);
        List<PW_OfflineRosterDto> rosters = new List<PW_OfflineRosterDto>();
        for (
            PW_Shift__c shift : PW_KioskOfflineSystem.shiftsWithRoster(
                PW_KioskOfflineSystem.shiftIdsAt(day.places, day.starts, day.ends)
            )
        ) {
            rosters.add(roster(shift, false));
        }
        return rosters;
    }

    /**
     * Replays offline check-ins once each, in the order they happened. An action on an assignment
     * the caller may not act on fails alone; an action whose clientRef was already applied is
     * skipped and reported as done.
     * @param identity a lead's or a kiosk's identity
     * @param actions the actions, at most 200
     * @return one result per action, in the order given
     */
    public List<PW_RosterActionResultDto> syncOfflineActions(
        PW_Identity identity,
        List<PW_OfflineRosterActionDto> actions
    ) {
        List<PW_OfflineRosterActionDto> given = actions ?? new List<PW_OfflineRosterActionDto>();
        if (given.size() > MAX_ACTIONS) {
            throw new PW_Exception('Too many offline actions').withLabelKey('PW_Error_Too_Many');
        }
        Replay replay = new Replay(identity.isKiosk() ? kioskDay(identity) : null, identity);
        replay.load(given);
        for (Integer index : inTimeOrder(given)) {
            replay.apply(index, given[index]);
        }
        PW_KioskOfflineSystem.save(replay.changed.values(), replay.events);
        return replay.results;
    }

    private static KioskDay kioskDay(PW_Identity identity) {
        PW_Kiosk_Device__c device = PW_KioskOfflineSystem.activeDevice(identity.kioskDeviceId);
        if (device == null) {
            throw PW_Exception.notAuthorized('The kiosk is gone or turned off');
        }
        return new KioskDay(device);
    }

    // Indexes of the actions, earliest first; actions with no time keep their place at the end.
    private static List<Integer> inTimeOrder(List<PW_OfflineRosterActionDto> actions) {
        Map<String, Integer> byKey = new Map<String, Integer>();
        for (Integer index = 0; index < actions.size(); index++) {
            Datetime at = actions[index]?.at;
            Long millis = at == null ? 0 : at.getTime();
            byKey.put(String.valueOf(millis).leftPad(16, '0') + String.valueOf(index).leftPad(4, '0'), index);
        }
        List<String> keys = new List<String>(byKey.keySet());
        keys.sort();
        List<Integer> order = new List<Integer>();
        for (String key : keys) {
            order.add(byKey.get(key));
        }
        return order;
    }

    private static PW_OfflineRosterDto roster(PW_Shift__c shift, Boolean forLead) {
        PW_OfflineRosterDto result = new PW_OfflineRosterDto();
        result.shiftId = shift.Id;
        result.shiftName = shift.Name;
        result.startsAt = shift.PW_Start__c;
        result.cachedAt = Datetime.now();
        result.expiresAt = dayOf(shift.PW_Location__r?.PW_Time_Zone__c, shift.PW_Start__c ?? Datetime.now())[1];
        result.people = new List<PW_AssignmentViewDto>();
        result.emergencyContacts = new List<PW_EmergencyContactDto>();
        for (PW_Assignment__c booking : shift.PW_Assignments__r) {
            result.people.add(person(shift, booking, forLead));
            if (forLead && String.isNotBlank(booking.PW_Contact__r?.PW_Emergency_Contact_Phone__c)) {
                result.emergencyContacts.add(emergencyContact(booking));
            }
        }
        return result;
    }

    private static PW_AssignmentViewDto person(PW_Shift__c shift, PW_Assignment__c booking, Boolean forLead) {
        PW_AssignmentViewDto view = new PW_AssignmentViewDto();
        view.assignmentId = booking.Id;
        view.shiftId = shift.Id;
        view.shiftName = shift.Name;
        view.startsAt = shift.PW_Start__c;
        view.status = booking.PW_Status__c;
        view.checkedInAt = booking.PW_Check_In_Time__c;
        view.checkedOutAt = booking.PW_Check_Out_Time__c;
        view.hours = booking.PW_Hours__c;
        String first = booking.PW_Contact__r?.FirstName ?? '';
        String last = booking.PW_Contact__r?.LastName ?? '';
        view.contactName = forLead ? (first + ' ' + last).trim() : (first + ' ' + last.left(1) + '.').trim();
        if (forLead) {
            view.contactId = booking.PW_Contact__c;
        }
        return view;
    }

    private static PW_EmergencyContactDto emergencyContact(PW_Assignment__c booking) {
        PW_EmergencyContactDto contact = new PW_EmergencyContactDto();
        contact.contactId = booking.PW_Contact__c;
        contact.name = booking.PW_Contact__r.PW_Emergency_Contact_Name__c;
        contact.phone = booking.PW_Contact__r.PW_Emergency_Contact_Phone__c;
        contact.relation = booking.PW_Contact__r.PW_Emergency_Contact_Relation__c;
        return contact;
    }

    private static PW_Assignment_Changed__e changeEvent(PW_Assignment__c booking, String before) {
        return new PW_Assignment_Changed__e(
            PW_Record_Id__c = booking.Id,
            PW_Shift_Id__c = booking.PW_Shift__c,
            PW_Contact_Id__c = booking.PW_Contact__c,
            PW_Change_Type__c = booking.PW_Status__c,
            PW_Old_Status__c = before,
            PW_New_Status__c = booking.PW_Status__c
        );
    }

    /**
     * The start and end of the day that holds a moment, in a time zone.
     * @param timeZoneId an IANA time zone, or null for the running user's
     * @param moment the moment
     * @return the day's start and the next day's start
     */
    @TestVisible
    private static List<Datetime> dayOf(String timeZoneId, Datetime moment) {
        TimeZone zone = String.isBlank(timeZoneId) ? UserInfo.getTimeZone() : TimeZone.getTimeZone(timeZoneId);
        Date localDay = moment.addSeconds(zone.getOffset(moment) / 1000).dateGmt();
        return new List<Datetime>{ midnight(zone, localDay), midnight(zone, localDay.addDays(1)) };
    }

    private static Datetime midnight(TimeZone zone, Date localDay) {
        Datetime asGmt = Datetime.newInstanceGmt(localDay, Time.newInstance(0, 0, 0, 0));
        return asGmt.addSeconds(-zone.getOffset(asGmt) / 1000);
    }

    /**
     * A kiosk's place and today, in its location's time zone.
     */
    private class KioskDay {
        final Set<Id> places = new Set<Id>();
        final Datetime starts;
        final Datetime ends;

        /**
         * Reads the kiosk's place and today.
         * @param device the kiosk
         */
        KioskDay(PW_Kiosk_Device__c device) {
            places.add(device.PW_Location__c);
            places.add(device.PW_Event__c);
            places.remove(null);
            List<Datetime> today = dayOf(device.PW_Location__r?.PW_Time_Zone__c, Datetime.now());
            starts = today[0];
            ends = today[1];
        }

        /**
         * Says whether a shift is today at the kiosk's place.
         * @param booking an assignment with its shift's place and start
         * @return true when the kiosk may act on it
         */
        Boolean holds(PW_Assignment__c booking) {
            Datetime start = booking.PW_Shift__r.PW_Start__c;
            Boolean placed =
                places.contains(booking.PW_Shift__r.PW_Location__c) || places.contains(booking.PW_Shift__r.PW_Event__c);
            return placed && start != null && start >= starts && start < ends;
        }
    }

    /**
     * One sync: the assignments it may change, what it changed, and one result per action.
     */
    private class Replay {
        final KioskDay kiosk;
        final Id lead;
        Map<Id, PW_Assignment__c> bookings = new Map<Id, PW_Assignment__c>();
        final Map<Id, PW_Assignment__c> changed = new Map<Id, PW_Assignment__c>();
        final List<PW_Assignment_Changed__e> events = new List<PW_Assignment_Changed__e>();
        final List<PW_RosterActionResultDto> results = new List<PW_RosterActionResultDto>();
        PW_HoursRules.HoursByDay hoursByDay;

        /**
         * Starts a sync for a kiosk or a lead.
         * @param kiosk the kiosk's place and day, or null for a lead
         * @param identity the caller
         */
        Replay(KioskDay kiosk, PW_Identity identity) {
            this.kiosk = kiosk;
            this.lead = kiosk == null ? identity.contactId : null;
        }

        /**
         * Reads the assignments the actions name and makes an empty result for each action.
         * @param actions the actions
         */
        void load(List<PW_OfflineRosterActionDto> actions) {
            Set<Id> ids = new Set<Id>();
            Boolean anyCheckOut = false;
            for (PW_OfflineRosterActionDto action : actions) {
                anyCheckOut = anyCheckOut || action?.action == 'CheckOut';
                PW_RosterActionResultDto result = new PW_RosterActionResultDto();
                result.assignmentId = action?.assignmentId;
                results.add(result);
                if (action?.assignmentId?.getSObjectType() == PW_Assignment__c.SObjectType) {
                    ids.add(action.assignmentId);
                }
            }
            bookings = ids.isEmpty() ? bookings : PW_KioskOfflineSystem.assignmentsForUpdate(ids);
            hoursByDay = PW_HoursRules.aroundBookings(
                anyCheckOut ? bookings.values() : new List<PW_Assignment__c>(),
                AccessLevel.SYSTEM_MODE
            );
        }

        /**
         * Applies one action, or records why it was refused.
         * @param index the action's place in the request
         * @param action the action
         */
        void apply(Integer index, PW_OfflineRosterActionDto action) {
            PW_RosterActionResultDto result = results[index];
            PW_Assignment__c booking = bookings.get(action?.assignmentId);
            result.errorKey = refusal(booking, action);
            if (result.errorKey != null) {
                return;
            }
            List<String> refs = String.isBlank(booking.PW_Offline_Refs__c)
                ? new List<String>()
                : booking.PW_Offline_Refs__c.split(',');
            if (!refs.contains(action.clientRef)) {
                String before = booking.PW_Status__c;
                applyAction(booking, action);
                refs.add(action.clientRef);
                booking.PW_Offline_Refs__c = keepLatest(refs);
                changed.put(booking.Id, booking);
                events.add(changeEvent(booking, before));
            }
            result.status = booking.PW_Status__c;
            result.checkedInAt = booking.PW_Check_In_Time__c;
            result.checkedOutAt = booking.PW_Check_Out_Time__c;
            result.hours = booking.PW_Hours__c;
        }

        // Check-in sets the check-in time; check-out sets the check-out time and the hours between,
        // cut to what fits in the person's day and then left Pending (PW_HoursRules); no-show and
        // undo clear both and give back the hours counted.
        private void applyAction(PW_Assignment__c booking, PW_OfflineRosterActionDto action) {
            booking.PW_Status__c = STATUS_AFTER.get(action.action);
            if (action.action == 'CheckIn') {
                booking.PW_Check_In_Time__c = action.at;
                return;
            }
            hoursByDay.takeBack(booking);
            booking.PW_Hours__c = null;
            if (action.action == 'CheckOut') {
                booking.PW_Check_Out_Time__c = action.at;
                checkOut(booking);
                return;
            }
            booking.PW_Check_In_Time__c = null;
            booking.PW_Check_Out_Time__c = null;
        }

        private void checkOut(PW_Assignment__c booking) {
            Datetime checkedIn = booking.PW_Check_In_Time__c;
            if (checkedIn == null || booking.PW_Check_Out_Time__c < checkedIn) {
                return;
            }
            hoursByDay.recordCheckOut(
                booking,
                PW_HoursRules.hoursBetween(checkedIn, booking.PW_Check_Out_Time__c),
                PW_HoursRules.hoursStatus(booking.PW_Shift__r.PW_Role__r?.PW_Program__r?.PW_Hours_Approval_Mode__c)
            );
        }

        private String refusal(PW_Assignment__c booking, PW_OfflineRosterActionDto action) {
            if (booking == null) {
                return kiosk == null ? NOT_YOUR_SHIFT : NOT_HERE;
            }
            if (kiosk != null && !kiosk.holds(booking)) {
                return NOT_HERE;
            }
            if (kiosk == null && booking.PW_Shift__r.PW_Lead_Contact__c != lead) {
                return NOT_YOUR_SHIFT;
            }
            Boolean valid =
                ACTIONS.contains(action.action) &&
                action.at != null &&
                String.isNotBlank(action.clientRef) &&
                action.clientRef.length() <= CLIENT_REF_MAX &&
                !action.clientRef.contains(',');
            return valid ? null : PW_Exception.LABEL_VALIDATION;
        }

        // Keeps the newest refs that fit in Offline Actions Applied.
        private String keepLatest(List<String> refs) {
            String joined = String.join(refs, ',');
            while (joined.length() > REFS_LIMIT) {
                joined = joined.substringAfter(',');
            }
            return joined;
        }
    }
}
