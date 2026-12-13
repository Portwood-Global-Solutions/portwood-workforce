/**
 * Turns bookings into roster or schedule lines. First-timers are people with no finished shift.
 */
public inherited sharing class PW_AssignmentViews {
    /**
     * Builds the lines.
     * @param rows bookings read with their shift, role, place, and person
     * @return the lines
     */
    public static List<PW_AssignmentViewDto> of(List<PW_Assignment__c> rows) {
        List<PW_AssignmentViewDto> lines = new List<PW_AssignmentViewDto>();
        for (PW_Assignment__c row : rows) {
            lines.add(line(row));
        }
        return lines;
    }

    private static PW_AssignmentViewDto line(PW_Assignment__c row) {
        PW_AssignmentViewDto line = new PW_AssignmentViewDto();
        line.assignmentId = row.Id;
        line.shiftId = row.PW_Shift__c;
        line.shiftName = row.PW_Shift__r.Name;
        line.roleName = row.PW_Shift__r.PW_Role__r?.Name;
        line.contactId = row.PW_Contact__c;
        line.contactName = row.PW_Contact__c == null ? row.PW_Held_For_Name__c : row.PW_Contact__r.Name;
        line.workerType = row.PW_Worker_Type__c;
        line.status = row.PW_Status__c;
        line.startsAt = row.PW_Shift__r.PW_Start__c;
        line.endsAt = row.PW_Shift__r.PW_End__c;
        line.locationName = new Place(row.PW_Shift__r).name;
        line.hours = row.PW_Hours__c;
        line.checkedInAt = row.PW_Check_In_Time__c;
        line.checkedOutAt = row.PW_Check_Out_Time__c;
        line.firstShift = row.PW_First_Shift__c || isNew(row);
        return line;
    }

    private static Boolean isNew(PW_Assignment__c row) {
        if (row.PW_Contact__c == null) {
            return false;
        }
        Decimal done = row.PW_Contact__r.PW_Shifts_Completed__c;
        return done == null || done == 0;
    }

    /**
     * Where a shift happens: its own place, else its role's place.
     */
    public inherited sharing class Place {
        public final String name;
        public final String timeZone;

        /**
         * Reads a shift's place.
         * @param shift a shift read with its place and its role's place
         */
        public Place(PW_Shift__c shift) {
            PW_Location__c used = shift.PW_Location__r;
            if (used == null) {
                used = shift.PW_Role__r?.PW_Location__r;
            }
            name = used?.Name;
            timeZone = used?.PW_Time_Zone__c;
        }
    }
}
