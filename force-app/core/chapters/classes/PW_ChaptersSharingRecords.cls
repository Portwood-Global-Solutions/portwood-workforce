/**
 * The table of chapter-shared objects (A23): one row per object, naming its share object, the path from
 * a record to its chapter, and the lookups whose change moves it to another chapter. shareChapterRecords,
 * PW_SharingTriggerSupport, and the nightly PW_ChapterSharingJob all read this table, so sharing another
 * object (CHP-011, CHP-012) only adds a row. A row with no path is always shared with PW_All_Staff.
 * Volunteer Contacts are not in the table; PW_ChaptersSharingPeople shares them (A15).
 */
public inherited sharing class PW_ChaptersSharingRecords {
    private static final List<String> OWN = new List<String>{ 'PW_Chapter__c' };
    private static final List<String> PERSON = new List<String>{ 'PW_Contact__r.PW_Chapter__c' };

    /** Every chapter-shared object, in the order the nightly job walks them. */
    public static final List<Row> ROWS = new List<Row>{
        new Row(PW_Program__c.SObjectType, PW_Program__Share.SObjectType, OWN),
        new Row(PW_Time_Entry__c.SObjectType, PW_Time_Entry__Share.SObjectType, OWN),
        new Row(PW_Application__c.SObjectType, PW_Application__Share.SObjectType, OWN),
        new Row(PW_Placement__c.SObjectType, PW_Placement__Share.SObjectType, OWN),
        new Row(PW_Team_Day_Request__c.SObjectType, PW_Team_Day_Request__Share.SObjectType, OWN),
        new Row(PW_Volunteer_Screening__c.SObjectType, PW_Volunteer_Screening__Share.SObjectType, PERSON),
        new Row(PW_Reference__c.SObjectType, PW_Reference__Share.SObjectType, PERSON),
        new Row(PW_Qualification__c.SObjectType, PW_Qualification__Share.SObjectType, PERSON),
        new Row(PW_Course_Enrollment__c.SObjectType, PW_Course_Enrollment__Share.SObjectType, PERSON),
        new Row(PW_Background_Check__c.SObjectType, PW_Background_Check__Share.SObjectType, PERSON),
        new Row(PW_Expense_Claim__c.SObjectType, PW_Expense_Claim__Share.SObjectType, PERSON),
        new Row(
            PW_Screening_Plan__c.SObjectType,
            PW_Screening_Plan__Share.SObjectType,
            new List<String>{ 'PW_Program__r.PW_Chapter__c', 'PW_Role__r.PW_Program__r.PW_Chapter__c' }
        ),
        new Row(PW_Course__c.SObjectType, PW_Course__Share.SObjectType, new List<String>())
    };

    private static Map<Schema.SObjectType, Row> byType;

    /**
     * One chapter-shared object.
     */
    public class Row {
        /** The shared object. */
        public final Schema.SObjectType recordType;
        /** Its share object. */
        public final Schema.SObjectType shareType;
        /**
         * Field paths to its chapter, tried in order: the first whose first lookup is filled decides,
         * so a Screening Plan with a Program never falls back to its Role. Empty: always all staff.
         */
        public final List<String> paths;
        /** The record's own fields whose change moves it to another chapter. */
        public final Set<String> watched = new Set<String>();

        /**
         * Makes a row.
         * @param recordType the shared object
         * @param shareType its share object
         * @param paths field paths to its chapter
         */
        public Row(Schema.SObjectType recordType, Schema.SObjectType shareType, List<String> paths) {
            this.recordType = recordType;
            this.shareType = shareType;
            this.paths = paths;
            for (String path : paths) {
                watched.add(path.substringBefore('.').replace('__r', '__c'));
            }
        }

        /**
         * The fields a query reads to find the chapter.
         * @return Id, the watched lookups, and each path
         */
        public Set<String> fields() {
            Set<String> fields = new Set<String>{ 'Id' };
            fields.addAll(watched);
            fields.addAll(paths);
            return fields;
        }

        /**
         * The LastModifiedDate of the record and of every record on its paths, so the nightly job also
         * reads a record whose Person, Program, or chapter changed.
         * @return LastModifiedDate field paths
         */
        public Set<String> changeDates() {
            Set<String> dates = new Set<String>{ 'LastModifiedDate' };
            for (String path : paths) {
                String prefix = '';
                for (String step : path.split('\\.')) {
                    prefix += step.replace('__c', '__r') + '.';
                    dates.add(prefix + 'LastModifiedDate');
                }
            }
            return dates;
        }

        /**
         * The chapter of a record read with fields().
         * @param record the record
         * @return its chapter Id, or null when it has none
         */
        public Id chapterOf(SObject record) {
            for (String path : paths) {
                List<String> steps = path.split('\\.');
                SObject current = record;
                for (Integer index = 0; index < steps.size() - 1 && current != null; index++) {
                    current = current.getSObject(steps[index]);
                }
                if (current != null || record.get(steps[0].replace('__r', '__c')) != null) {
                    return current == null ? null : (Id) current.get(steps[steps.size() - 1]);
                }
            }
            return null;
        }
    }

    /**
     * The row of an object.
     * @param recordType the object
     * @return its row, or null when it is not chapter-shared
     */
    public static Row rowOf(Schema.SObjectType recordType) {
        if (byType == null) {
            byType = new Map<Schema.SObjectType, Row>();
            for (Row row : ROWS) {
                byType.put(row.recordType, row);
            }
        }
        return byType.get(recordType);
    }
}
