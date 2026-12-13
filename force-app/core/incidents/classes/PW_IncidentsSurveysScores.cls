/**
 * Works out satisfaction per program or per lead (INC-002): the number of answers and the average
 * rating of each group, and its newest comments. A group with fewer answers than Small Group Size
 * in Portwood Settings is suppressed: no average and no comments, so no one can be picked out.
 */
public inherited sharing class PW_IncidentsSurveysScores {
    /** Group by program. */
    public static final String BY_PROGRAM = 'Program';
    /** Group by the lead of the shift. */
    public static final String BY_LEAD = 'Lead';
    private static final Integer MAX_COMMENTS = 50;
    private static final Integer DEFAULT_SMALL_GROUP = 10;

    @TestVisible
    private static PW_Settings__mdt settings = PW_Settings__mdt.getInstance('Default');

    /**
     * The satisfaction rows for a checked query, sorted by group name.
     * @param query the grouping and the programs to count (none means all)
     * @param fromTime the earliest Submitted On
     * @param toTime the moment after the latest Submitted On
     * @return one row per program or lead
     */
    public static List<PW_SatisfactionRowDto> rows(PW_SatisfactionQueryDto query, Datetime fromTime, Datetime toTime) {
        Boolean byLead = query.groupBy == BY_LEAD;
        Set<Id> wanted = new Set<Id>(query.programIds ?? new List<Id>());
        Map<Id, Tally> tallies = new Map<Id, Tally>();
        Set<Id> programIds = new Set<Id>();
        for (AggregateResult total : PW_IncidentsSurveysSelector.totals(fromTime, toTime)) {
            Id programId = (Id) total.get('programId');
            Id key = (Id) total.get(byLead ? 'leadId' : 'programId');
            if (key != null && (wanted.isEmpty() || wanted.contains(programId))) {
                programIds.add(programId);
                Tally tally = tallies.get(key) ?? new Tally((String) total.get(byLead ? 'leadName' : 'programName'));
                tally.add((Integer) total.get('responses'), (Decimal) total.get('ratingTotal'));
                tallies.put(key, tally);
            }
        }
        if (!programIds.isEmpty()) {
            addComments(tallies, byLead, PW_IncidentsSurveysSelector.answers(programIds, fromTime, toTime));
        }
        List<Tally> sorted = tallies.values();
        sorted.sort();
        List<PW_SatisfactionRowDto> rows = new List<PW_SatisfactionRowDto>();
        for (Tally tally : sorted) {
            rows.add(tally.toRow());
        }
        return rows;
    }

    private static void addComments(Map<Id, Tally> tallies, Boolean byLead, List<PW_Survey_Response__c> answers) {
        for (PW_Survey_Response__c answer : answers) {
            Tally tally = tallies.get(byLead ? answer.PW_Lead_Contact__c : answer.PW_Program__c);
            if (tally != null && String.isNotBlank(answer.PW_Comments__c) && tally.comments.size() < MAX_COMMENTS) {
                tally.comments.add(comment(answer));
            }
        }
    }

    private static PW_SurveyCommentDto comment(PW_Survey_Response__c answer) {
        Datetime served = answer.PW_Booking__r?.PW_Shift__r?.PW_Start__c ?? answer.PW_Event__r?.PW_Start__c ??
            answer.PW_Submitted_On__c;
        PW_SurveyCommentDto dto = new PW_SurveyCommentDto();
        dto.comment = answer.PW_Comments__c;
        dto.rating = answer.PW_Rating__c?.intValue();
        dto.servedOn = served?.date();
        dto.volunteerName = answer.PW_Anonymous__c ? null : answer.PW_Contact__r?.Name;
        return dto;
    }

    private static Integer smallGroupSize() {
        return (settings?.PW_Small_Group_Threshold__c ?? DEFAULT_SMALL_GROUP).intValue();
    }

    /** One program's or lead's answers so far. */
    private class Tally implements Comparable {
        final String name;
        Integer responses = 0;
        Decimal ratingTotal = 0;
        final List<PW_SurveyCommentDto> comments = new List<PW_SurveyCommentDto>();

        Tally(String name) {
            this.name = name;
        }

        void add(Integer count, Decimal total) {
            responses += count;
            ratingTotal += total ?? 0;
        }

        /**
         * Sorts by group name.
         * @param other another tally
         * @return negative, zero, or positive, as this name sorts before, with, or after the other
         */
        public Integer compareTo(Object other) {
            return (name ?? '').compareTo(((Tally) other).name ?? '');
        }

        PW_SatisfactionRowDto toRow() {
            PW_SatisfactionRowDto row = new PW_SatisfactionRowDto();
            row.groupName = name;
            row.responses = responses;
            row.suppressed = responses < smallGroupSize();
            row.averageRating = row.suppressed ? null : (ratingTotal / responses).setScale(1, RoundingMode.HALF_UP);
            row.comments = row.suppressed ? new List<PW_SurveyCommentDto>() : comments;
            return row;
        }
    }
}
