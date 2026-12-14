/**
 * Turns Time Entries and shift hours into hours lines, and sorts them newest first.
 */
public with sharing class PW_HoursEntryViews {
    /**
     * Turns a Time Entry into a line.
     * @param row the Time Entry
     * @param contactName the person's name
     * @param programName the program's name
     * @return the line
     */
    public static PW_TimeEntryViewDto entryView(PW_Time_Entry__c row, String contactName, String programName) {
        PW_TimeEntryViewDto view = new PW_TimeEntryViewDto();
        view.recordId = row.Id;
        view.source = 'TimeEntry';
        view.contactId = row.PW_Contact__c;
        view.contactName = contactName;
        view.workDate = row.PW_Date__c;
        view.hours = row.PW_Hours__c;
        view.description = row.PW_Description__c;
        view.programName = programName;
        view.status = row.PW_Status__c;
        return view;
    }

    /**
     * Turns shift hours into a line.
     * @param shift the Assignment with its shift
     * @return the line
     */
    public static PW_TimeEntryViewDto shiftView(PW_Assignment__c shift) {
        PW_TimeEntryViewDto view = new PW_TimeEntryViewDto();
        view.recordId = shift.Id;
        view.source = 'Shift';
        view.contactId = shift.PW_Contact__c;
        view.contactName = shift.PW_Contact__r?.Name;
        view.workDate = shift.PW_Shift__r?.PW_Start__c?.date();
        view.hours = shift.PW_Hours__c;
        view.description = shift.PW_Shift__r?.PW_Role__r?.Name;
        view.programName = shift.PW_Shift__r?.PW_Role__r?.PW_Program__r?.Name;
        view.status = shift.PW_Hours_Status__c ?? 'Pending';
        return view;
    }

    /**
     * Sorts hours lines newest first.
     */
    public class NewestFirst implements System.Comparator<PW_TimeEntryViewDto> {
        /**
         * Compares two lines by day, newest first.
         * @param left one line
         * @param right the other line
         * @return a negative number when left is newer
         */
        public Integer compare(PW_TimeEntryViewDto left, PW_TimeEntryViewDto right) {
            return left.workDate.daysBetween(right.workDate);
        }
    }
}
