/**
 * Every query the Openings part of the ShiftGeneration service runs: open shifts anyone may see on
 * the portal. A shift is open when its Status is Open, it has spots left (an Open-Ended drop-in
 * shift always does), it starts in the window, its role is Active and shown on the portal, its
 * program is Active and shown on the portal, and its visibility resolves to Public: Public on the
 * shift, or Same as Role with a Public role, or Same as Role with a Same as Program role in a Public
 * program.
 *
 * The query text lives here so the portal's system-mode read in PW_ShiftGenerationOpeningsSystem
 * runs exactly the same query. It reads only the fields OpenShiftView needs: never a Contact, an
 * Assignment, or a shift lead. Every value is a bind; the only text chosen at run time is which
 * fixed filters to add.
 */
public inherited sharing class PW_ShiftGenerationOpeningsSelector {
    /** The most open shifts one call returns. */
    public static final Integer MAX_ROWS = 200;

    private static final String SELECT_OPEN =
        'SELECT Id, PW_Start__c, PW_End__c, PW_Open_Spots__c, PW_Role__r.Name, ' +
        'PW_Role__r.PW_Program__r.Name, PW_Location__r.Name, PW_Role__r.PW_Location__r.Name, ' +
        'PW_Role__r.PW_Program__r.PW_Default_Location__r.Name, PW_Event__r.Name ' +
        'FROM PW_Shift__c ' +
        'WHERE PW_Status__c = :open AND (PW_Open_Spots__c > 0 OR PW_Open_Ended__c = TRUE) ' +
        'AND PW_Start__c >= :fromTime AND PW_Start__c < :toTime ' +
        'AND PW_Role__r.PW_Status__c = :active AND PW_Role__r.PW_Show_On_Portal__c = TRUE ' +
        'AND PW_Role__r.PW_Program__r.PW_Status__c = :active ' +
        'AND PW_Role__r.PW_Program__r.PW_Show_On_Portal__c = TRUE ' +
        'AND (PW_Visibility__c = :visible OR (PW_Visibility__c = :sameAsRole AND ' +
        '(PW_Role__r.PW_Visibility__c = :visible OR (PW_Role__r.PW_Visibility__c = :sameAsProgram ' +
        'AND PW_Role__r.PW_Program__r.PW_Visibility__c = :visible))))';
    private static final String BY_PROGRAM = ' AND PW_Role__r.PW_Program__c IN :programIds';
    private static final String BY_CHAPTER = ' AND PW_Role__r.PW_Program__r.PW_Chapter__c IN :chapterIds';
    private static final String SOONEST_FIRST = ' ORDER BY PW_Start__c ASC, Id ASC LIMIT :maxRows';

    /** Which open shifts to read: a start window, and the programs and chapters to keep. */
    public class Filter {
        /** The earliest start kept. */
        public Datetime fromTime;
        /** The start every kept shift is before. */
        public Datetime toTime;
        /** The programs to keep, or empty for every program. */
        public Set<Id> programIds = new Set<Id>();
        /** The chapters to keep, or empty for every chapter. */
        public Set<Id> chapterIds = new Set<Id>();
    }

    /**
     * The open-shift query, with the program and chapter filters only when the filter names some.
     * @param filter the window, programs, and chapters
     * @return the query text, every value a bind
     */
    public static String openShiftQuery(Filter filter) {
        return SELECT_OPEN +
            (filter.programIds.isEmpty() ? '' : BY_PROGRAM) +
            (filter.chapterIds.isEmpty() ? '' : BY_CHAPTER) +
            SOONEST_FIRST;
    }

    /**
     * Binds for the open-shift query.
     * @param filter the window, programs, and chapters
     * @return the binds
     */
    public static Map<String, Object> openShiftBinds(Filter filter) {
        return new Map<String, Object>{
            'open' => 'Open',
            'active' => 'Active',
            'visible' => 'Public',
            'sameAsRole' => 'Same as Role',
            'sameAsProgram' => 'Same as Program',
            'fromTime' => filter.fromTime,
            'toTime' => filter.toTime,
            'programIds' => filter.programIds,
            'chapterIds' => filter.chapterIds,
            'maxRows' => MAX_ROWS
        };
    }

    /**
     * Open shifts the running user can read, in user mode: object, field, and sharing access are
     * enforced. Staff screens use this; the portal goes through PW_ShiftGenerationOpeningsSystem.
     * @param filter the window, programs, and chapters
     * @return at most MAX_ROWS shifts, soonest first
     */
    public List<PW_Shift__c> selectOpen(Filter filter) {
        return (List<PW_Shift__c>) Database.queryWithBinds(
            openShiftQuery(filter),
            openShiftBinds(filter),
            AccessLevel.USER_MODE
        );
    }
}
