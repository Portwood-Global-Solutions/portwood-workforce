/**
 * Every query the Surveys part runs as the caller (INC-002), with bind variables and WITH
 * USER_MODE, so sharing and field access decide which survey answers count.
 */
public inherited sharing class PW_IncidentsSurveysSelector {
    /** The most answers read when picking each group's newest comments. */
    public static final Integer MAX_ANSWERS = 2000;

    /**
     * The count and rating total of the answers submitted in a window, per program and lead.
     * @param fromTime the earliest Submitted On
     * @param toTime the moment after the latest Submitted On
     * @return one row per program and lead: programId, programName, leadId, leadName, responses,
     *     ratingTotal
     */
    public static List<AggregateResult> totals(Datetime fromTime, Datetime toTime) {
        return [
            SELECT
                PW_Program__c programId,
                PW_Program__r.Name programName,
                PW_Lead_Contact__c leadId,
                PW_Lead_Contact__r.Name leadName,
                COUNT(Id) responses,
                SUM(PW_Rating__c) ratingTotal
            FROM PW_Survey_Response__c
            WHERE PW_Submitted_On__c >= :fromTime AND PW_Submitted_On__c < :toTime AND PW_Program__c != NULL
            WITH USER_MODE
            GROUP BY PW_Program__c, PW_Program__r.Name, PW_Lead_Contact__c, PW_Lead_Contact__r.Name
            LIMIT 2000
        ];
    }

    /**
     * The newest answers submitted in a window for some programs, for their comments.
     * @param programIds the programs whose answers count
     * @param fromTime the earliest Submitted On
     * @param toTime the moment after the latest Submitted On
     * @return the answers, newest first, at most MAX_ANSWERS
     */
    public static List<PW_Survey_Response__c> answers(Set<Id> programIds, Datetime fromTime, Datetime toTime) {
        return [
            SELECT
                PW_Program__c,
                PW_Lead_Contact__c,
                PW_Comments__c,
                PW_Rating__c,
                PW_Anonymous__c,
                PW_Submitted_On__c,
                PW_Contact__r.Name,
                PW_Booking__r.PW_Shift__r.PW_Start__c,
                PW_Event__r.PW_Start__c
            FROM PW_Survey_Response__c
            WHERE PW_Program__c IN :programIds AND PW_Submitted_On__c >= :fromTime AND PW_Submitted_On__c < :toTime
            WITH USER_MODE
            ORDER BY PW_Submitted_On__c DESC
            LIMIT :MAX_ANSWERS
        ];
    }
}
