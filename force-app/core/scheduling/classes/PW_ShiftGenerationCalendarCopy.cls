/**
 * Copies for the Calendar part of the ShiftGeneration service: the closed dates that apply to
 * shifts (org-wide, for the shift's location, or for its program), and the copies of a shift that
 * miss them.
 */
public with sharing class PW_ShiftGenerationCalendarCopy {
    private static final String STATUS_OPEN = 'Open';
    private final Set<String> keys = new Set<String>();

    /**
     * Indexes closed dates by day and by what they close.
     * @param closedDates the closed dates
     */
    public PW_ShiftGenerationCalendarCopy(List<PW_Closed_Date__c> closedDates) {
        for (PW_Closed_Date__c closed : closedDates) {
            keys.add(closed.PW_Date__c + '|' + closed.PW_Location__c + '|' + closed.PW_Program__c);
        }
    }

    /**
     * The copies of a shift that do not land on a closed date, each at the same local times.
     * @param source the shift
     * @param request the offset and the number of copies
     * @return the copies, not saved
     */
    public List<PW_Shift__c> copiesOf(PW_Shift__c source, PW_CopyShiftsRequestDto request) {
        List<PW_Shift__c> copies = new List<PW_Shift__c>();
        Id locationId = source.PW_Location__c ?? source.PW_Shift_Pattern__r?.PW_Location__c ??
            source.PW_Role__r?.PW_Location__c;
        Id programId = source.PW_Role__r.PW_Program__c;
        for (Integer copy = 1; copy <= request.copies; copy++) {
            Integer days = request.offsetDays * copy;
            Date day = source.PW_Start__c.date().addDays(days);
            Set<String> closers = new Set<String>{
                day + '|null|null',
                day +
                '|' +
                locationId +
                '|null',
                day +
                '|null|' +
                programId,
                day +
                '|' +
                locationId +
                '|' +
                programId
            };
            closers.retainAll(keys);
            if (closers.isEmpty()) {
                copies.add(
                    new PW_Shift__c(
                        PW_Role__c = source.PW_Role__c,
                        PW_Start__c = Datetime.newInstance(day, source.PW_Start__c.time()),
                        PW_End__c = Datetime.newInstance(
                            source.PW_End__c.date().addDays(days),
                            source.PW_End__c.time()
                        ),
                        PW_Capacity__c = source.PW_Capacity__c,
                        PW_Open_Ended__c = source.PW_Open_Ended__c,
                        PW_Location__c = source.PW_Location__c,
                        PW_Visibility__c = source.PW_Visibility__c,
                        PW_Notes__c = source.PW_Notes__c,
                        PW_Status__c = STATUS_OPEN
                    )
                );
            }
        }
        return copies;
    }
}
