/**
 * Turns hours waiting for approval into lines for the Approve hours wizard, and flags the lines
 * that look wrong: shift hours more than a quarter hour longer than the shift, and any line past
 * the daily limit. A flag's reason is a label key the screen shows in plain words. Also reads who
 * approves hours from Portwood Settings.
 */
public with sharing class PW_HoursApprovalItems {
    /** The flag reason for shift hours longer than the shift. */
    public static final String FLAG_LONGER_THAN_SHIFT = 'PW_Hrs_Flag_Longer_Than_Shift';
    /** The flag reason for more hours than fit in one day. */
    public static final String FLAG_TOO_HIGH = 'PW_Error_Hrs_Hours_Too_High';

    private static final Decimal GRACE_HOURS = 0.25;
    private static final Decimal DEFAULT_DAILY_LIMIT = 12;
    private static final String SETTINGS_RECORD = 'Default';

    @TestVisible
    private static String orgModeOverride;

    /**
     * Turns shift hours into a line, with the shift's length as the expected hours.
     * @param shift the Assignment with its shift
     * @return the line
     */
    public static PW_HoursApprovalItemDto shiftItem(PW_Assignment__c shift) {
        PW_HoursApprovalItemDto item = new PW_HoursApprovalItemDto();
        item.recordId = shift.Id;
        item.source = 'Shift';
        item.contactId = shift.PW_Contact__c;
        item.contactName = shift.PW_Contact__r?.Name;
        item.shiftName = shift.PW_Shift__r?.Name;
        item.programId = shift.PW_Shift__r?.PW_Role__r?.PW_Program__c;
        item.programName = shift.PW_Shift__r?.PW_Role__r?.PW_Program__r?.Name;
        item.workDate = shift.PW_Shift__r?.PW_Start__c?.date();
        item.hours = shift.PW_Hours__c;
        item.expectedHours = lengthOf(shift.PW_Shift__r);
        flag(item);
        return item;
    }

    /**
     * Turns a Time Entry into a line. Time Entries have no expected hours.
     * @param entry the Time Entry
     * @return the line
     */
    public static PW_HoursApprovalItemDto entryItem(PW_Time_Entry__c entry) {
        PW_HoursApprovalItemDto item = new PW_HoursApprovalItemDto();
        item.recordId = entry.Id;
        item.source = 'TimeEntry';
        item.contactId = entry.PW_Contact__c;
        item.contactName = entry.PW_Contact__r?.Name;
        item.programId = entry.PW_Program__c;
        item.programName = entry.PW_Program__r?.Name;
        item.workDate = entry.PW_Date__c;
        item.hours = entry.PW_Hours__c;
        flag(item);
        return item;
    }

    /**
     * The most hours one person may have on one day, from Portwood Settings.
     * @return the daily limit
     */
    public static Decimal dailyLimit() {
        return settings()?.PW_Daily_Hours_Limit__c ?? DEFAULT_DAILY_LIMIT;
    }

    /**
     * Who approves a program's hours: the program's Who Approves Hours, or Portwood Settings when
     * the program says Org Default or there is no program.
     * @param program the program, or null
     * @return Automatic, Coordinator, or Shift Lead
     */
    public static String whoApproves(PW_Program__c program) {
        String mode = program?.PW_Hours_Approval_Mode__c;
        if (String.isNotBlank(mode) && mode != 'Org Default') {
            return mode;
        }
        return orgModeOverride ?? settings()?.PW_Hours_Approval_Mode__c ?? 'Coordinator';
    }

    /**
     * Keeps only the flagged lines.
     * @param items the lines
     * @return the flagged lines
     */
    public static List<PW_HoursApprovalItemDto> flaggedOf(List<PW_HoursApprovalItemDto> items) {
        List<PW_HoursApprovalItemDto> flagged = new List<PW_HoursApprovalItemDto>();
        for (PW_HoursApprovalItemDto item : items) {
            if (item.flagged) {
                flagged.add(item);
            }
        }
        return flagged;
    }

    private static void flag(PW_HoursApprovalItemDto item) {
        Decimal hours = item.hours ?? 0;
        if (hours > dailyLimit()) {
            item.flagReason = FLAG_TOO_HIGH;
        } else if (item.expectedHours != null && hours > item.expectedHours + GRACE_HOURS) {
            item.flagReason = FLAG_LONGER_THAN_SHIFT;
        }
        item.flagged = item.flagReason != null;
    }

    private static Decimal lengthOf(PW_Shift__c shift) {
        if (shift?.PW_Start__c == null || shift.PW_End__c == null) {
            return null;
        }
        Long minutes = (shift.PW_End__c.getTime() - shift.PW_Start__c.getTime()) / 60000;
        return (Decimal.valueOf(minutes) / 60).setScale(2, System.RoundingMode.HALF_UP);
    }

    private static PW_Settings__mdt settings() {
        return PW_Settings__mdt.getInstance(SETTINGS_RECORD);
    }
}
