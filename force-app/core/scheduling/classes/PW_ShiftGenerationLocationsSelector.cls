/**
 * Reads the locations staff pick from (listLocations). Every query runs in user mode.
 */
public inherited sharing class PW_ShiftGenerationLocationsSelector {
    // The row budget of listLocations.
    private static final Integer MAX_ROWS = 2000;

    /**
     * Locations, active ones first and then by name.
     * @param chapterId only this chapter's locations, or null for every chapter's
     * @return the locations, with their name and whether they are active
     */
    public List<PW_Location__c> selectForPicking(Id chapterId) {
        if (chapterId == null) {
            return [
                SELECT Id, Name, PW_Active__c
                FROM PW_Location__c
                WITH USER_MODE
                ORDER BY PW_Active__c DESC, Name, Id
                LIMIT :MAX_ROWS
            ];
        }
        return [
            SELECT Id, Name, PW_Active__c
            FROM PW_Location__c
            WHERE PW_Chapter__c = :chapterId
            WITH USER_MODE
            ORDER BY PW_Active__c DESC, Name, Id
            LIMIT :MAX_ROWS
        ];
    }
}
