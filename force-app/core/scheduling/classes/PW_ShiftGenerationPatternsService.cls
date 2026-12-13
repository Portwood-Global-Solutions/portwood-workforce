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
 * A drop-in schedule (openEnded, A23) is saved as Open-Ended with People Needed 0, and every
 * shift it makes copies both.
 *
 * Nightly, generateShifts extends each active pattern from the day after its Shifts Made Through
 * date, up to the shift limit per pattern and the rows left in the transaction. A pattern it cannot
 * read is logged and left for a person to fix; the others still run.
 */
public with sharing class PW_ShiftGenerationPatternsService implements PW_IShiftGenerationPatternsService {
    /** Label key for a repeat rule that cannot be read. */
    public static final String LABEL_BAD_RULE = 'PW_Error_Shf_Bad_Rule';
    /** Label key for a schedule that makes more shifts than the limit. */
    public static final String LABEL_TOO_MANY_SHIFTS = 'PW_Error_Shf_Too_Many_Shifts';

    /** Label key for a call with more patterns than one call takes. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    /** The most patterns one generateShifts call takes. */
    public static final Integer MAX_PATTERNS = 200;

    private static final String SOURCE = 'PW_ShiftGenerationPatternsService.generateShifts';
    private static final String SETTINGS_RECORD = 'Default';
    private static final Pattern ISO_DATE = Pattern.compile('[0-9]{4}-[0-9]{2}-[0-9]{2}');
    private static final Integer DEFAULT_SHIFT_LIMIT = 500;
    private static final String SHIFT_OPEN = 'Open';
    private static final String DEFAULT_VISIBILITY = 'Same as Role';
    private static final Integer NAME_MAX = 80;
    // 1 when a schedule counts people, 0 for a drop-in (Open-Ended) one, keyed by openEnded (blank
    // means not a drop-in): the fewest People Needed, and what People Needed is multiplied by.
    private static final Map<Boolean, Integer> COUNTS_PEOPLE = new Map<Boolean, Integer>{
        true => 0,
        false => 1,
        null => 1
    };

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
     * Extends each active pattern so it has shifts the set number of weeks ahead. Called nightly by
     * PW_ShiftGenerationJob with 50 patterns at a time.
     * @param patternIds the patterns, at most 200
     * @return what generating did, one result per active pattern
     */
    public List<PW_GenerationResultDto> generateShifts(List<Id> patternIds) {
        requireAccess(PW_Shift__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isCreateable());
        List<Id> given = patternIds ?? new List<Id>();
        if (given.size() > MAX_PATTERNS) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'At most ' + MAX_PATTERNS + ' patterns at a time');
        }
        List<Plan> plans = new Nightly(selector).plans(new Set<Id>(given));
        // Keep a row for each pattern update, so the shifts never pass the transaction's row limit.
        Integer room = Limits.getLimitDmlRows() - Limits.getDmlRows() - plans.size();
        List<PW_Shift__c> shifts = new List<PW_Shift__c>();
        Map<Id, Date> madeThrough = new Map<Id, Date>();
        for (Plan plan : plans) {
            plan.build(Math.min(shiftLimit(), room - shifts.size()));
            plan.shifts = plan.toShifts(plan.draft.patternId);
            shifts.addAll(plan.shifts);
            madeThrough.put(plan.draft.patternId, plan.madeThrough());
        }
        Database.insert(shifts, AccessLevel.USER_MODE);
        PW_ShiftGenerationJob.markGenerated(madeThrough);
        List<PW_GenerationResultDto> results = new List<PW_GenerationResultDto>();
        for (Plan plan : plans) {
            results.add(plan.result(plan.draft.patternId, plan.shifts));
        }
        return results;
    }

    private static TimeZone zone(String name) {
        return String.isBlank(name) ? UserInfo.getTimeZone() : TimeZone.getTimeZone(name);
    }

    private Plan planFor(PW_ShiftPatternDraftDto draft, Date madeThrough) {
        new DraftCheck().check(draft);
        PW_Role__c role = selector.selectRole(draft.roleId);
        require(role != null, 'The role is missing or hidden');
        Plan plan = new Plan(draft, role, zoneFor(draft.locationId, role));
        plan.window(madeThrough);
        requireEvent(draft.eventId);
        plan.skip(selector.selectClosedDates(plan.fromDate, plan.throughDate, plan.scopeIds()));
        Integer shiftLimit = shiftLimit();
        plan.build(shiftLimit + 1);
        if (plan.made > shiftLimit) {
            throw PW_Exception.validation(
                LABEL_TOO_MANY_SHIFTS,
                'The schedule makes more than ' + shiftLimit + ' shifts'
            );
        }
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
        return zone(zone);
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
     * Plans the nightly run: reads the active patterns and the closed dates that apply to them.
     */
    private class Nightly {
        private final PW_ShiftGenerationPatternsSelector selector;

        Nightly(PW_ShiftGenerationPatternsSelector selector) {
            this.selector = selector;
        }

        List<Plan> plans(Set<Id> ids) {
            List<Plan> plans = new List<Plan>();
            Set<Id> scopeIds = new Set<Id>();
            List<Date> range = new List<Date>{ Date.today().addDays(-1) };
            for (PW_Shift_Pattern__c pattern : selector.selectActivePatterns(ids)) {
                try {
                    Plan plan = new Plan(new DraftCheck().check(draftOf(pattern)), roleOf(pattern), zoneOf(pattern));
                    plan.window(pattern.PW_Generated_Through__c);
                    plans.add(plan);
                    scopeIds.addAll(plan.scopeIds());
                    range.add(plan.throughDate);
                } catch (Exception error) {
                    PW_ErrorLog.log(SOURCE, error, pattern.Id);
                }
            }
            range.sort();
            List<PW_Closed_Date__c> closedDates = plans.isEmpty()
                ? new List<PW_Closed_Date__c>()
                : selector.selectClosedDates(range[0], range[range.size() - 1], scopeIds);
            for (Plan plan : plans) {
                plan.skip(closedDates);
            }
            return plans;
        }

        // The schedule a saved pattern holds, in the wizard's terms, so it is checked the same way.
        private PW_ShiftPatternDraftDto draftOf(PW_Shift_Pattern__c pattern) {
            PW_ShiftPatternDraftDto draft = new PW_ShiftPatternDraftDto();
            draft.patternId = pattern.Id;
            draft.roleId = pattern.PW_Role__c;
            draft.rule = pattern.PW_Recurrence_Rule__c;
            draft.startTime = String.valueOf(pattern.PW_Start_Time__c).left(5);
            draft.durationMinutes = pattern.PW_Duration_Minutes__c?.intValue();
            draft.capacity = pattern.PW_Capacity__c?.intValue();
            draft.openEnded = pattern.PW_Open_Ended__c;
            draft.startsOn = pattern.PW_Starts_On__c;
            draft.endsOn = pattern.PW_Ends_On__c;
            draft.weeksAhead = pattern.PW_Generate_Weeks_Ahead__c?.intValue();
            draft.locationId = pattern.PW_Location__c;
            draft.eventId = pattern.PW_Event__c;
            draft.visibility = pattern.PW_Visibility__c;
            draft.skipDates = new List<Date>();
            Matcher day = ISO_DATE.matcher(pattern.PW_Skip_Dates__c ?? '');
            while (day.find()) {
                draft.skipDates.add(Date.valueOf(day.group()));
            }
            return draft;
        }

        private PW_Role__c roleOf(PW_Shift_Pattern__c pattern) {
            return new PW_Role__c(
                Id = pattern.PW_Role__c,
                Name = pattern.PW_Role__r.Name,
                PW_Program__c = pattern.PW_Role__r.PW_Program__c,
                PW_Location__c = pattern.PW_Role__r.PW_Location__c
            );
        }

        private TimeZone zoneOf(PW_Shift_Pattern__c pattern) {
            return zone(pattern.PW_Location__r?.PW_Time_Zone__c ?? pattern.PW_Role__r.PW_Location__r?.PW_Time_Zone__c);
        }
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
        private Integer makes = 1;

        Occurrence(Date day, Datetime startsAt, Integer minutes) {
            this.day = day;
            this.startsAt = startsAt;
            this.endsAt = startsAt.addMinutes(minutes);
        }

        // Marks the date skipped; a date the coordinator picked has no reason.
        Occurrence skippedFor(Map<Date, String> skips) {
            skipped = skips.containsKey(day);
            skipReason = skips.get(day);
            makes = skipped ? 0 : 1;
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
        private List<PW_Shift__c> shifts;
        private Integer made = 0;
        private final List<Occurrence> occurrences = new List<Occurrence>();

        Plan(PW_ShiftPatternDraftDto draft, PW_Role__c role, TimeZone zone) {
            this.draft = draft;
            this.rule = new Rule(draft.rule, draft.startsOn);
            this.role = role;
            this.zone = zone;
            List<String> parts = draft.startTime.split(':');
            this.startTime = Time.newInstance(Integer.valueOf(parts[0]), Integer.valueOf(parts[1]), 0, 0);
            this.capacity = draft.capacity * COUNTS_PEOPLE.get(draft.openEnded);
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

        // The location the shifts are at and the program they belong to.
        Set<Id> scopeIds() {
            return new Set<Id>{ draft.locationId ?? role.PW_Location__c, role.PW_Program__c };
        }

        // Skips the closed dates that close everything, the shifts' location, or their program.
        void skip(List<PW_Closed_Date__c> closedDates) {
            Set<Id> scope = scopeIds();
            scope.add(null);
            for (PW_Closed_Date__c closed : closedDates) {
                if (scope.contains(closed.PW_Location__c) && scope.contains(closed.PW_Program__c)) {
                    skips.put(closed.PW_Date__c, closed.PW_Reason__c ?? closed.Name);
                }
            }
        }

        // Makes the window's shifts in date order, stopping once it has made cap of them.
        void build(Integer cap) {
            Datetime now = Datetime.now();
            for (Date day = fromDate; day <= throughDate && made < cap; day = day.addDays(1)) {
                if (rule.matches(day, draft.startsOn) && instant(day) > now) {
                    Occurrence occurrence = new Occurrence(day, instant(day), draft.durationMinutes).skippedFor(skips);
                    occurrences.add(occurrence);
                    made += occurrence.makes;
                }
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
                PW_Capacity__c = capacity,
                PW_Open_Ended__c = answers.openEnded == true,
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

        // The last shift date made or skipped, so the next run starts the day after.
        Date madeThrough() {
            return occurrences.isEmpty() ? fromDate.addDays(-1) : occurrences[occurrences.size() - 1].day;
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
                            PW_Open_Ended__c = draft.openEnded == true,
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
     * A repeat rule read from its RRULE-style text. Its parts are sorted, so they may come in any
     * order, then matched against one shape: BYDAY, FREQ, INTERVAL.
     */
    private class Rule {
        private final List<String> dayCodes = new List<String>{ 'SU', 'MO', 'TU', 'WE', 'TH', 'FR', 'SA' };
        private final Pattern shape = Pattern.compile(
            '(?:BYDAY=((?:SU|MO|TU|WE|TH|FR|SA)(?:,(?:SU|MO|TU|WE|TH|FR|SA))*);)?' +
            'FREQ=(DAILY|WEEKLY)(?:;INTERVAL=([1-9]|[1-4][0-9]|5[0-2]))?'
        );
        private final Date sunday = Date.newInstance(1900, 1, 7);
        private final Set<Integer> days = new Set<Integer>();
        private final Boolean daily;
        private final Integer interval;

        Rule(String text, Date startsOn) {
            List<String> parts = text.toUpperCase().deleteWhitespace().split(';');
            parts.sort();
            Matcher found = shape.matcher(String.join(parts, ';'));
            if (!found.matches()) {
                throw PW_Exception.validation(LABEL_BAD_RULE, 'The repeat rule cannot be read');
            }
            daily = found.group(2) == 'DAILY';
            interval = Integer.valueOf(found.group(3) ?? '1');
            String byDay = found.group(1) ?? (daily ? String.join(dayCodes, ',') : dayCodes[weekday(startsOn)]);
            for (String code : byDay.split(',')) {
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
    }

    /**
     * The checks a schedule's answers pass before anything is read or saved. Every failure is
     * PW_Error_Validation.
     */
    private class DraftCheck {
        private final Pattern timeFormat = Pattern.compile('([01][0-9]|2[0-3]):[0-5][0-9]');
        private final Set<String> visibilities = new Set<String>{
            null,
            '',
            'Same as Role',
            'Public',
            'Volunteers Only',
            'Invite Only'
        };

        PW_ShiftPatternDraftDto check(PW_ShiftPatternDraftDto draft) {
            require(draft != null, 'No answers');
            require(draft.roleId != null, 'The role is required');
            require(isType(draft.roleId, PW_Role__c.SObjectType), 'The role Id is not valid');
            require(inRange(draft.rule?.trim()?.length(), 1, 255), 'The repeat rule is required');
            require(timeFormat.matcher(draft.startTime ?? '').matches(), 'Start time is HH:mm');
            require(inRange(draft.durationMinutes, 1, 1440), 'Length is 1 to 1440 minutes');
            require(
                inRange(draft.capacity, COUNTS_PEOPLE.get(draft.openEnded), 99999),
                'People needed is 1 to 99999, or 0 for a drop-in schedule'
            );
            require(inRange(draft.weeksAhead, 1, 999), 'Weeks ahead is 1 to 999');
            require(draft.startsOn != null, 'The start date is required');
            require((draft.endsOn ?? draft.startsOn) >= draft.startsOn, 'The end date is before the start date');
            require(visibilities.contains(draft.visibility), 'Visibility');
            require(isType(draft.locationId, PW_Location__c.SObjectType), 'The location Id is not valid');
            require(isType(draft.eventId, PW_Event__c.SObjectType), 'The event Id is not valid');
            require(isType(draft.patternId, PW_Shift_Pattern__c.SObjectType), 'The pattern Id is not valid');
            draft.skipDates = draft.skipDates ?? new List<Date>();
            require(!draft.skipDates.contains(null), 'A skipped date is blank');
            return draft;
        }

        private Boolean inRange(Integer value, Integer low, Integer high) {
            return value != null && value >= low && value <= high;
        }

        private Boolean isType(Id recordId, Schema.SObjectType expected) {
            return recordId == null || recordId.getSobjectType() == expected;
        }
    }
}
