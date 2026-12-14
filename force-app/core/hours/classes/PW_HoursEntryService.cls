/**
 * The Entry part of the Hours service (score/contracts/hours.yaml): staff log hours, a signed-in
 * person submits and reviews their own hours, totals for people, and the rollup of hours to each
 * Contact. Staff operations run in user mode through PW_HoursEntrySelector. Portal operations take
 * the identity PW_IdentityResolver resolved, refuse one without the self scope, and read and write
 * only that person's records through PW_HoursEntrySystem.
 */
public with sharing class PW_HoursEntryService implements PW_IHoursEntryService {
    private final PW_HoursEntrySelector selector = new PW_HoursEntrySelector();
    private final PW_HoursEntrySystem data = new PW_HoursEntrySystem();

    /**
     * Staff log the same hours for one or more people. The hours are saved Approved and the
     * people's totals are brought up to date.
     * @param request the people and the hours
     * @return one line per Time Entry saved
     */
    public List<PW_TimeEntryViewDto> logHours(PW_LogHoursRequestDto request) {
        return new PW_HoursEntryStaff().log(request);
    }

    /**
     * The signed-in person submits hours not tied to a shift.
     * @param identity the signed-in person
     * @param entry the hours
     * @return the line saved
     */
    public PW_TimeEntryViewDto submitTimeEntry(PW_Identity identity, PW_TimeEntryInputDto entry) {
        return new PW_HoursEntryPortal().submit(identity, entry);
    }

    /**
     * The signed-in person's hours lines in a date range, newest first.
     * @param identity the signed-in person
     * @param range the days
     * @return shift hours and Time Entries with their approval status
     */
    public List<PW_TimeEntryViewDto> listMyHours(PW_Identity identity, PW_DateRangeDto range) {
        return new PW_HoursEntryPortal().myLines(identity, range);
    }

    /**
     * The signed-in person's totals and the value of their time.
     * @param identity the signed-in person
     * @return the totals
     */
    public PW_HoursTotalsDto getMyHoursTotals(PW_Identity identity) {
        return new PW_HoursEntryPortal().myTotals(identity);
    }

    /**
     * Totals for people, in the order asked. A person the user cannot see is left out. The range
     * totals (A26) are not built yet (HRS-014): with or without a range, the range fields stay
     * blank, as the contract answers without one (PLT-017).
     * @param contactIds the people, 200 at most
     * @param range optional; not used until HRS-014
     * @return the totals
     */
    public List<PW_HoursTotalsDto> getHoursTotals(List<Id> contactIds, PW_DateRangeDto range) {
        List<PW_HoursTotalsDto> result = new List<PW_HoursTotalsDto>();
        if (contactIds == null || contactIds.isEmpty()) {
            return result;
        }
        Map<Id, Contact> people = selector.selectTotals(PW_HoursEntryLines.typedIds(contactIds, Contact.SObjectType));
        for (Id contactId : contactIds) {
            if (people.containsKey(contactId)) {
                result.add(PW_HoursEntryTotals.toTotals(people.get(contactId)));
            }
        }
        return result;
    }

    /**
     * Rolls approved hours from Assignments and Time Entries up to each person, and counts their
     * finished and missed shifts.
     * @param contactIds the people, 200 at most
     * @return how many people were updated
     */
    public Integer recalculateTotals(List<Id> contactIds) {
        if (contactIds == null || contactIds.isEmpty()) {
            return 0;
        }
        Set<Id> ids = PW_HoursEntryLines.typedIds(contactIds, Contact.SObjectType);
        PW_HoursEntryTotals totals = new PW_HoursEntryTotals(ids);
        totals.addShifts(data.servedShifts(ids));
        totals.addEntries(data.approvedEntryTotals(ids));
        List<Contact> changed = totals.changedFrom(data.totals(ids));
        return changed.isEmpty() ? 0 : data.saveTotals(changed);
    }

    /**
     * Stand-in until its card builds it (PLT-017): the hours rule in one place, A27 (HRS-014).
     * @param query what to add up
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public PW_HoursSumDto sumHours(PW_HoursSumQueryDto query) {
        throw PW_ContractSupport.notImplemented('Hours.sumHours');
    }
}
