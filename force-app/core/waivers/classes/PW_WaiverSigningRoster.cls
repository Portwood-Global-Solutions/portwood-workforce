/**
 * The staff roster of Waiver.listWaiverRoster: Confirmed bookings, the waivers their roles need, and
 * who signed. Reads through PW_WaiverSigningSelector in user mode.
 */
public inherited sharing class PW_WaiverSigningRoster {
    private static final Integer MAX_ROSTER_DAYS = 92;
    private static final Integer MAX_ROSTER_ROWS = 2000;
    private static final Datetime FAR_FUTURE = Datetime.newInstanceGmt(4000, 1, 1);

    private final PW_WaiverSigningSelector selector;
    private final PW_WaiverRosterQueryDto asked;

    /**
     * Builds the roster for a query.
     * @param selector the staff queries
     * @param asked the waiver, shift, range, and Not signed filter
     */
    public PW_WaiverSigningRoster(PW_WaiverSigningSelector selector, PW_WaiverRosterQueryDto asked) {
        this.selector = selector;
        this.asked = asked;
    }

    /**
     * One row per person and waiver, by next shift, then name.
     * @return the rows, at most 2000
     */
    public List<PW_WaiverRosterRowDto> rows() {
        checkRange(asked.range);
        Boolean readable =
            Schema.SObjectType.PW_Waiver_Acceptance__c.isAccessible() &&
            Schema.SObjectType.PW_Assignment__c.isAccessible();
        if (!readable) {
            return new List<PW_WaiverRosterRowDto>();
        }
        String onlySeries = seriesAsked();
        PW_WaiverSigningNeeds needs = new PW_WaiverSigningNeeds(bookings());
        Set<String> series = needs.addRequirements(selector.selectWaiverRequirements(needs.roleIds()), onlySeries);
        if (series.isEmpty()) {
            return new List<PW_WaiverRosterRowDto>();
        }
        needs.addTemplates(selector.selectActiveTemplates(series));
        needs.addSignatures(selector.selectSignaturesInSeries(needs.contactIds(), series));
        return sorted(needs.each(), asked.notSignedOnly == true);
    }

    private String seriesAsked() {
        if (asked.templateId == null) {
            return null;
        }
        PW_Waiver_Template__c template = selector.selectTemplate(asked.templateId);
        refuseIf(template == null, notFound());
        return template.PW_Series__c;
    }

    private List<PW_Assignment__c> bookings() {
        Boolean ranged = asked.range != null;
        Datetime fromTime = ranged ? startOf(asked.range.startDate) : PW_WaiverSigningViews.startOfToday(null);
        Datetime toTime = ranged ? startOf(asked.range.endDate.addDays(1)) : FAR_FUTURE;
        if (asked.shiftId == null) {
            return selector.selectBookingsBetween(fromTime, toTime);
        }
        refuseIf(selector.selectShift(asked.shiftId) == null, notFound());
        List<PW_Assignment__c> inWindow = new List<PW_Assignment__c>();
        for (PW_Assignment__c booking : selector.selectBookingsOnShift(asked.shiftId)) {
            Datetime start = booking.PW_Shift__r?.PW_Start__c;
            if (!ranged || (start >= fromTime && start < toTime)) {
                inWindow.add(booking);
            }
        }
        return inWindow;
    }

    private List<PW_WaiverRosterRowDto> sorted(List<PW_WaiverSigningNeeds.Need> needs, Boolean notSignedOnly) {
        List<RosterRow> rows = new List<RosterRow>();
        for (PW_WaiverSigningNeeds.Need need : needs) {
            if (!notSignedOnly || !need.isSigned()) {
                rows.add(new RosterRow(need));
            }
        }
        rows.sort();
        List<PW_WaiverRosterRowDto> answer = new List<PW_WaiverRosterRowDto>();
        for (Integer index = 0; index < Math.min(rows.size(), MAX_ROSTER_ROWS); index++) {
            answer.add(rows[index].dto);
        }
        return answer;
    }

    private static void checkRange(PW_DateRangeDto range) {
        Boolean bad =
            range != null &&
            (range.startDate == null ||
            range.endDate == null ||
            range.endDate < range.startDate ||
            range.startDate.daysBetween(range.endDate) + 1 > MAX_ROSTER_DAYS);
        refuseIf(bad, invalid());
    }

    private static Datetime startOf(Date day) {
        return Datetime.newInstance(day, Time.newInstance(0, 0, 0, 0));
    }

    private static PW_Exception invalid() {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The input failed a check');
    }

    private static PW_Exception notFound() {
        return PW_Exception.validation(PW_WaiverSigningSystem.LABEL_NOT_FOUND, 'Not in the caller\'s scope');
    }

    private static void refuseIf(Boolean refused, PW_Exception refusal) {
        if (refused) {
            throw refusal;
        }
    }

    /** A roster row, sorted by next shift, then name, then waiver. */
    private inherited sharing class RosterRow implements Comparable {
        final PW_WaiverRosterRowDto dto = new PW_WaiverRosterRowDto();

        RosterRow(PW_WaiverSigningNeeds.Need need) {
            dto.contactId = need.person.Id;
            dto.contactName = need.person.LastName;
            dto.templateId = need.template.Id;
            dto.templateName = need.template.Name;
            dto.signed = need.isSigned();
            dto.status = need.signature == null ? null : PW_WaiverSigningViews.statusOf(need.signature);
            dto.expiresOn = need.signature?.PW_Expires_On__c;
            dto.expiresSoon = need.signature != null && PW_WaiverSigningViews.expiresSoon(need.signature);
            dto.nextShiftStart = need.nextStart;
        }

        /**
         * Orders rows by next shift, then person, then waiver.
         * @param other another row
         * @return negative, zero, or positive
         */
        public Integer compareTo(Object other) {
            PW_WaiverRosterRowDto that = ((RosterRow) other).dto;
            Long mine = dto.nextShiftStart?.getTime() ?? 0;
            Long theirs = that.nextShiftStart?.getTime() ?? 0;
            if (mine != theirs) {
                return mine < theirs ? -1 : 1;
            }
            String myKey = (dto.contactName ?? '') + '|' + dto.templateName;
            return myKey.compareTo((that.contactName ?? '') + '|' + that.templateName);
        }
    }
}
