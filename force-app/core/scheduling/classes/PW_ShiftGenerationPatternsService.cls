/**
 * The Patterns part of the ShiftGeneration service (score/contracts/shift-generation.yaml): the New
 * shift schedule wizard previews the shifts a repeating schedule would make, with closed dates and
 * picked dates skipped, and publishes it as a Shift Pattern with its shifts for the weeks ahead.
 * Shifts start at the schedule's local time in the time zone of the pattern's location, else the
 * role's location, else the running user's. Runs in user mode.
 *
 * Rules are RRULE-style: FREQ=WEEKLY or FREQ=DAILY, with optional BYDAY (SU, MO, TU, WE, TH, FR,
 * SA) and INTERVAL (1 to 52). A weekly rule with no BYDAY repeats on the start date's weekday.
 * Shifts are made from the later of the start date and today, through Weeks Ahead weeks past the
 * later of today and the day before the start date, and never past the end date.
 */
public with sharing class PW_ShiftGenerationPatternsService implements PW_IShiftGenerationPatternsService {
    /** Label key for a repeat rule that cannot be read. */
    public static final String LABEL_BAD_RULE = 'PW_Error_Shf_Bad_Rule';
    /** Label key for a schedule that makes more shifts than the limit. */
    public static final String LABEL_TOO_MANY_SHIFTS = 'PW_Error_Shf_Too_Many_Shifts';

    private static final String SETTINGS_RECORD = 'Default';
    private static final Integer DEFAULT_SHIFT_LIMIT = 500;
    private static final String SHIFT_OPEN = 'Open';
    private static final String DEFAULT_VISIBILITY = 'Same as Role';
    private static final Integer NAME_MAX = 80;

    private final PW_ShiftGenerationPatternsSelector selector = new PW_ShiftGenerationPatternsSelector();

    /**
     * Shows the shifts a schedule would make, and the ones it would skip, without saving anything.
     * @param draft the wizard's answers
     * @return one preview per shift date, in date order
     */
    public List<PW_ShiftPreviewDto> previewPattern(PW_ShiftPatternDraftDto draft) {
        requireAccess(PW_Role__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible());
        Plan plan = planFor(draft, null);
        List<PW_ShiftPreviewDto> previews = new List<PW_ShiftPreviewDto>();
        for (Occurrence occurrence : plan.occurrences) {
            previews.add(occurrence.toPreview(plan.capacity));
        }
        return previews;
    }

    /**
     * Saves a schedule as a Shift Pattern and makes its shifts for the weeks ahead. With a patternId
     * it changes that pattern and makes shifts after the ones it already made.
     * @param draft the wizard's answers
     * @return what generating did
     */
    public PW_GenerationResultDto publishPattern(PW_ShiftPatternDraftDto draft) {
        Schema.DescribeSObjectResult patterns = PW_Shift_Pattern__c.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        );
        requireAccess(patterns.isCreateable() && patterns.isUpdateable());
        new DraftCheck().check(draft);
        PW_Shift_Pattern__c existing = draft.patternId == null ? null : findPattern(draft);
        Plan plan = planFor(draft, existing?.PW_Generated_Through__c);
        PW_Shift_Pattern__c pattern = plan.toPattern(draft);
        // No savepoint: it would count as a fourth DML statement against the budget of 3. A new
        // pattern whose shifts the database refuses is removed instead, so a retry makes no copy.
        try {
            Database.upsert(pattern, PW_Shift_Pattern__c.Id, true, AccessLevel.USER_MODE);
            List<PW_Shift__c> shifts = plan.toShifts(pattern.Id);
            Database.insert(shifts, AccessLevel.USER_MODE);
            // Shifts Made Through is read-only for users, so the system job records it.
            PW_ShiftGenerationJob.markGenerated(new Map<Id, Date>{ pattern.Id => plan.madeThrough() });
            return plan.result(pattern.Id, shifts);
        } catch (DmlException error) {
            if (draft.patternId == null && pattern.Id != null) {
                Database.delete(new List<Id>{ pattern.Id }, false, AccessLevel.USER_MODE);
            }
            throw invalid(error.getMessage());
        }
    }

    /**
     * Not built yet: the nightly run that extends each active pattern.
     * @param patternIds the patterns
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public List<PW_GenerationResultDto> generateShifts(List<Id> patternIds) {
        throw PW_ContractSupport.notImplemented('ShiftGeneration.generateShifts');
    }

    private Plan planFor(PW_ShiftPatternDraftDto draft, Date madeThrough) {
        new DraftCheck().check(draft);
        PW_Role__c role = selector.selectRole(draft.roleId);
        require(role != null, 'The role is missing or hidden');
        Plan plan = new Plan(draft, role, zoneFor(draft.locationId, role));
        plan.window(madeThrough);
        requireEvent(draft.eventId);
        plan.skip(
            selector.selectClosedDates(
                plan.fromDate,
                plan.throughDate,
                new Set<Id>{ draft.locationId ?? role.PW_Location__c, role.PW_Program__c }
            )
        );
        plan.build(shiftLimit());
        return plan;
    }

    private PW_Shift_Pattern__c findPattern(PW_ShiftPatternDraftDto draft) {
        List<PW_Shift_Pattern__c> found = selector.selectPatterns(new Set<Id>{ draft.patternId });
        require(!found.isEmpty() && found[0].PW_Role__c == draft.roleId, 'The pattern is missing or for another role');
        return found[0];
    }

    private TimeZone zoneFor(Id locationId, PW_Role__c role) {
        String zone = role.PW_Location__r?.PW_Time_Zone__c;
        if (locationId != null) {
            PW_Location__c location = selector.selectLocation(locationId);
            require(location != null, 'The location is missing or hidden');
            zone = location.PW_Time_Zone__c;
        }
        return String.isBlank(zone) ? UserInfo.getTimeZone() : TimeZone.getTimeZone(zone);
    }

    private void requireEvent(Id eventId) {
        if (eventId != null) {
            require(
                selector.selectEventIds(new Set<Id>{ eventId }).contains(eventId),
                'The event is missing or hidden'
            );
        }
    }

    private static Integer shiftLimit() {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        return (settings?.PW_Shift_Limit__c ?? DEFAULT_SHIFT_LIMIT).intValue();
    }

    private static void requireAccess(Boolean allowed) {
        if (!allowed) {
            throw PW_Exception.notAuthorized('No access to shift patterns');
        }
    }

    private static void require(Boolean ok, String detail) {
        if (!ok) {
            throw invalid(detail);
        }
    }

    private static PW_Exception invalid(String detail) {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
    }

    /**
     * One shift date the schedule makes or skips.
     */
    private class Occurrence {
        private final Date day;
        private final Datetime startsAt;
        private final Datetime endsAt;
        private Boolean skipped = false;
        private String skipReason;

        Occurrence(Date day, Datetime startsAt, Integer minutes) {
            this.day = day;
            this.startsAt = startsAt;
            this.endsAt = startsAt.addMinutes(minutes);
        }

        // Marks the date skipped; a date the coordinator picked has no reason.
        Occurrence skippedFor(Map<Date, String> skips) {
            skipped = skips.containsKey(day);
            skipReason = skips.get(day);
            return this;
        }

        PW_ShiftPreviewDto toPreview(Integer capacity) {
            PW_ShiftPreviewDto preview = new PW_ShiftPreviewDto();
            preview.startsAt = startsAt;
            preview.endsAt = endsAt;
            preview.capacity = capacity;
            preview.skipped = skipped;
            preview.skipReason = skipReason;
            return preview;
        }
    }

    /**
     * The shifts one schedule makes in its window, with the dates it skips.
     */
    private class Plan {
        private final PW_ShiftPatternDraftDto draft;
        private final Rule rule;
        private final PW_Role__c role;
        private final TimeZone zone;
        private final Time startTime;
        private final Integer capacity;
        private final Map<Date, String> skips = new Map<Date, String>();
        private Date fromDate;
        private Date throughDate;
        private final List<Occurrence> occurrences = new List<Occurrence>();

        Plan(PW_ShiftPatternDraftDto draft, PW_Role__c role, TimeZone zone) {
            this.draft = draft;
            this.rule = new Rule(draft.rule, draft.startsOn);
            this.role = role;
            this.zone = zone;
            List<String> parts = draft.startTime.split(':');
            this.startTime = Time.newInstance(Integer.valueOf(parts[0]), Integer.valueOf(parts[1]), 0, 0);
            this.capacity = draft.capacity;
            for (Date day : draft.skipDates) {
                skips.put(day, null);
            }
        }

        void window(Date madeThrough) {
            Date today = Date.valueOf(Datetime.now().format('yyyy-MM-dd', zone.getID()));
            fromDate = latest(new List<Date>{ draft.startsOn, today, madeThrough?.addDays(1) ?? today });
            Date horizon = latest(new List<Date>{ today, draft.startsOn.addDays(-1) }).addDays(7 * draft.weeksAhead);
            throughDate = earliest(new List<Date>{ draft.endsOn ?? horizon, horizon });
        }

        void skip(List<PW_Closed_Date__c> closedDates) {
            for (PW_Closed_Date__c closed : closedDates) {
                skips.put(closed.PW_Date__c, String.isBlank(closed.PW_Reason__c) ? closed.Name : closed.PW_Reason__c);
            }
        }

        void build(Integer shiftLimit) {
            Datetime now = Datetime.now();
            for (Date day = fromDate; day <= throughDate; day = day.addDays(1)) {
                if (rule.matches(day, draft.startsOn) && instant(day) > now) {
                    occurrences.add(new Occurrence(day, instant(day), draft.durationMinutes).skippedFor(skips));
                }
            }
            Integer made = toShifts(null).size();
            if (made > shiftLimit) {
                throw PW_Exception.validation(LABEL_TOO_MANY_SHIFTS, 'The schedule makes ' + made + ' shifts');
            }
        }

        // The instant a shift starts: the start time on that day in the schedule's time zone.
        private Datetime instant(Date day) {
            Datetime asGmt = Datetime.newInstanceGmt(day, startTime);
            Datetime guess = asGmt.addSeconds(-zone.getOffset(asGmt) / 1000);
            return asGmt.addSeconds(-zone.getOffset(guess) / 1000);
        }

        PW_Shift_Pattern__c toPattern(PW_ShiftPatternDraftDto answers) {
            PW_Shift_Pattern__c pattern = new PW_Shift_Pattern__c(
                Id = answers.patternId,
                Name = (role.Name + ' ' + answers.startTime).left(NAME_MAX),
                PW_Recurrence_Rule__c = answers.rule.trim(),
                PW_Start_Time__c = startTime,
                PW_Duration_Minutes__c = answers.durationMinutes,
                PW_Capacity__c = answers.capacity,
                PW_Starts_On__c = answers.startsOn,
                PW_Ends_On__c = answers.endsOn,
                PW_Generate_Weeks_Ahead__c = answers.weeksAhead,
                PW_Skip_Dates__c = skipText(answers.skipDates),
                PW_Location__c = answers.locationId,
                PW_Event__c = answers.eventId,
                PW_Visibility__c = visibility(),
                PW_Active__c = true
            );
            if (answers.patternId == null) {
                pattern.PW_Role__c = role.Id;
            }
            return pattern;
        }

        List<PW_Shift__c> toShifts(Id patternId) {
            List<PW_Shift__c> shifts = new List<PW_Shift__c>();
            for (Occurrence occurrence : occurrences) {
                if (!occurrence.skipped) {
                    shifts.add(
                        new PW_Shift__c(
                            Name = (role.Name +
                                ' ' +
                                String.valueOf(occurrence.day) +
                                ' ' +
                                draft.startTime)
                                .left(NAME_MAX),
                            PW_Role__c = role.Id,
                            PW_Shift_Pattern__c = patternId,
                            PW_Event__c = draft.eventId,
                            PW_Start__c = occurrence.startsAt,
                            PW_End__c = occurrence.endsAt,
                            PW_Capacity__c = capacity,
                            PW_Status__c = SHIFT_OPEN,
                            PW_Location__c = draft.locationId ?? role.PW_Location__c,
                            PW_Visibility__c = visibility()
                        )
                    );
                }
            }
            return shifts;
        }

        PW_GenerationResultDto result(Id patternId, List<PW_Shift__c> shifts) {
            PW_GenerationResultDto result = new PW_GenerationResultDto();
            result.patternId = patternId;
            result.created = shifts.size();
            result.skipped = occurrences.size() - shifts.size();
            result.firstShiftId = shifts.isEmpty() ? null : shifts[0].Id;
            return result;
        }

        // The last date the schedule has made (or skipped) a shift for, else the end of its window.
        Date madeThrough() {
            return occurrences.isEmpty()
                ? latest(new List<Date>{ throughDate, fromDate.addDays(-1) })
                : occurrences[occurrences.size() - 1].day;
        }

        private String visibility() {
            return String.isBlank(draft.visibility) ? DEFAULT_VISIBILITY : draft.visibility;
        }

        private String skipText(List<Date> days) {
            List<String> text = new List<String>();
            for (Date day : days) {
                text.add(String.valueOf(day));
            }
            return String.join(text, ',');
        }

        private Date latest(List<Date> days) {
            days.sort();
            return days[days.size() - 1];
        }

        private Date earliest(List<Date> days) {
            days.sort();
            return days[0];
        }
    }

    /**
     * A repeat rule read from its RRULE-style text.
     */
    private class Rule {
        private final List<String> dayCodes = new List<String>{ 'SU', 'MO', 'TU', 'WE', 'TH', 'FR', 'SA' };
        private final Set<String> keys = new Set<String>{ 'FREQ', 'BYDAY', 'INTERVAL' };
        private final Date sunday = Date.newInstance(1900, 1, 7);
        private final Map<String, String> parts = new Map<String, String>();
        private final Set<Integer> days = new Set<Integer>();
        private final Boolean daily;
        private final Integer interval;

        Rule(String text, Date startsOn) {
            for (String part : text.toUpperCase().deleteWhitespace().split(';')) {
                List<String> pair = part.split('=');
                check(pair.size() == 2 && keys.contains(pair[0]) && parts.put(pair[0], pair[1]) == null);
            }
            String frequency = parts.get('FREQ');
            check(frequency == 'DAILY' || frequency == 'WEEKLY');
            daily = frequency == 'DAILY';
            String every = parts.get('INTERVAL') ?? '1';
            check(every.isNumeric() && every.length() <= 2 && Integer.valueOf(every) >= 1);
            interval = Integer.valueOf(every);
            readDays(parts.get('BYDAY'), startsOn);
        }

        private void readDays(String byDay, Date startsOn) {
            if (byDay == null) {
                days.addAll(daily ? new List<Integer>{ 0, 1, 2, 3, 4, 5, 6 } : new List<Integer>{ weekday(startsOn) });
                return;
            }
            for (String code : byDay.split(',')) {
                check(dayCodes.contains(code));
                days.add(dayCodes.indexOf(code));
            }
        }

        Boolean matches(Date day, Date startsOn) {
            Integer step = daily
                ? startsOn.daysBetween(day)
                : startsOn.addDays(-weekday(startsOn)).daysBetween(day.addDays(-weekday(day))) / 7;
            return days.contains(weekday(day)) && Math.mod(step, interval) == 0;
        }

        private Integer weekday(Date day) {
            return Math.mod(sunday.daysBetween(day), 7);
        }

        private void check(Boolean ok) {
            if (!ok) {
                throw PW_Exception.validation(LABEL_BAD_RULE, 'The repeat rule cannot be read');
            }
        }
    }

    /**
     * The checks a schedule's answers pass before anything is read or saved. Every failure is
     * PW_Error_Validation.
     */
    private class DraftCheck {
        private final Pattern timeFormat = Pattern.compile('([01][0-9]|2[0-3]):[0-5][0-9]');
        private final Set<String> visibilities = new Set<String>{
            'Same as Role',
            'Public',
            'Volunteers Only',
            'Invite Only'
        };

        void check(PW_ShiftPatternDraftDto draft) {
            require(draft != null, 'No answers');
            require(draft.roleId != null, 'The role is required');
            require(isType(draft.roleId, PW_Role__c.SObjectType), 'The role Id is not valid');
            require(inRange(draft.rule?.trim()?.length(), 1, 255), 'The repeat rule is required');
            require(timeFormat.matcher(draft.startTime ?? '').matches(), 'Start time is HH:mm');
            require(inRange(draft.durationMinutes, 1, 1440), 'Length is 1 to 1440 minutes');
            require(inRange(draft.capacity, 1, 99999), 'People needed is 1 to 99999');
            require(inRange(draft.weeksAhead, 1, 999), 'Weeks ahead is 1 to 999');
            require(draft.startsOn != null, 'The start date is required');
            require((draft.endsOn ?? draft.startsOn) >= draft.startsOn, 'The end date is before the start date');
            require(String.isBlank(draft.visibility) || visibilities.contains(draft.visibility), 'Visibility');
            require(isType(draft.locationId, PW_Location__c.SObjectType), 'The location Id is not valid');
            require(isType(draft.eventId, PW_Event__c.SObjectType), 'The event Id is not valid');
            require(isType(draft.patternId, PW_Shift_Pattern__c.SObjectType), 'The pattern Id is not valid');
            draft.skipDates = draft.skipDates ?? new List<Date>();
            require(!draft.skipDates.contains(null), 'A skipped date is blank');
        }

        private Boolean inRange(Integer value, Integer low, Integer high) {
            return value != null && value >= low && value <= high;
        }

        private Boolean isType(Id recordId, Schema.SObjectType expected) {
            return recordId == null || recordId.getSobjectType() == expected;
        }
    }
}
