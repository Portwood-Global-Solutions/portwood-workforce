/**
 * Every query the staff side of the Screening References part makes, in user mode with bind
 * variables, so a caller sees only the people and screening steps it may read.
 */
public inherited sharing class PW_ScreeningReferencesSelector {
    /** The step type whose progress a reference counts toward. */
    public static final String REFERENCE_STEP = 'Reference';
    /** Statuses of a screening step that is still waiting on someone. */
    public static final List<String> OPEN_STATUSES = new List<String>{ 'Not Started', 'In Progress' };
    private static final Integer MAX_PEOPLE = 200;

    /**
     * The people asked about, each with their newest open Reference step, if any.
     * @param contactIds the people
     * @return the people the caller can read, by Id; each carries at most one
     *     `PW_Screening_Progress__r` row
     */
    public Map<Id, Contact> peopleWithReferenceSteps(Set<Id> contactIds) {
        return new Map<Id, Contact>(
            [
                SELECT
                    Id,
                    Name,
                    (
                        SELECT Id
                        FROM PW_Screening_Progress__r
                        WHERE PW_Screening_Step__r.PW_Step_Type__c = :REFERENCE_STEP AND PW_Status__c IN :OPEN_STATUSES
                        ORDER BY CreatedDate DESC, Id DESC
                        LIMIT 1
                    )
                FROM Contact
                WHERE Id IN :contactIds
                WITH USER_MODE
                LIMIT :MAX_PEOPLE
            ]
        );
    }
}
