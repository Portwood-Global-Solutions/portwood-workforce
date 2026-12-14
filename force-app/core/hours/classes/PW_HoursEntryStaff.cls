/**
 * Staff log hours for one or more people, in user mode through PW_HoursEntrySelector. The hours are
 * saved Approved by the staff member, and the people's totals are brought up to date.
 */
public with sharing class PW_HoursEntryStaff {
    private static final String LABEL_VALIDATION = 'PW_Error_Validation';
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final Integer MAX_PEOPLE = 200;

    private final PW_HoursEntrySelector selector = new PW_HoursEntrySelector();

    /**
     * Staff log the same hours for one or more people.
     * @param request the people and the hours
     * @return one line per Time Entry saved
     */
    public List<PW_TimeEntryViewDto> log(PW_LogHoursRequestDto request) {
        require(
            request != null && request.contactIds?.isEmpty() == false && request.entries?.isEmpty() == false,
            LABEL_VALIDATION
        );
        if (request.contactIds.size() * request.entries.size() > MAX_PEOPLE) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'More than 200 Time Entries');
        }
        Set<Id> contactIds = PW_HoursEntryLines.typedIds(request.contactIds, Contact.SObjectType);
        try {
            return logChecked(contactIds, request.entries);
        } catch (QueryException error) {
            throw PW_Exception.notAuthorized(error.getMessage());
        }
    }

    private List<PW_TimeEntryViewDto> logChecked(Set<Id> contactIds, List<PW_TimeEntryInputDto> inputs) {
        Set<Id> programIds = new Set<Id>();
        Set<Id> placementIds = new Set<Id>();
        Date firstDay = Date.today();
        for (PW_TimeEntryInputDto entry : inputs) {
            PW_HoursEntryLines.checkEntry(entry);
            programIds.add(entry.programId);
            placementIds.add(entry.placementId);
            firstDay = entry.entryDate < firstDay ? entry.entryDate : firstDay;
        }
        programIds.remove(null);
        placementIds.remove(null);
        PW_HoursEntryLines lines = new PW_HoursEntryLines(
            programIds.isEmpty() ? new Map<Id, PW_Program__c>() : selector.selectPrograms(programIds),
            placementIds.isEmpty() ? new Map<Id, PW_Placement__c>() : selector.selectPlacements(placementIds)
        );
        List<Contact> people = selector.selectWithHoursNear(contactIds, firstDay, Date.today());
        require(people.size() == contactIds.size(), LABEL_VALIDATION);
        List<PW_Time_Entry__c> rows = lines.staffEntries(people, inputs);
        PW_HoursEntryLines.checkDailyLimit(rows, people);
        insertAll(rows);
        PW_HoursServices.entry().recalculateTotals(new List<Id>(contactIds));
        List<PW_TimeEntryViewDto> views = new List<PW_TimeEntryViewDto>();
        for (PW_Time_Entry__c row : rows) {
            views.add(
                PW_HoursEntryViews.entryView(row, lines.nameOf(row.PW_Contact__c), lines.nameOf(row.PW_Program__c))
            );
        }
        return views;
    }

    private static void require(Boolean condition, String labelKey) {
        if (condition != true) {
            throw PW_Exception.validation(labelKey, 'The request is not valid');
        }
    }

    private static void insertAll(List<PW_Time_Entry__c> rows) {
        try {
            Database.insert(rows, true, AccessLevel.USER_MODE);
        } catch (DmlException error) {
            throw PW_Exception.validation(LABEL_VALIDATION, error.getMessage());
        } catch (SecurityException error) {
            throw PW_Exception.notAuthorized(error.getMessage());
        }
    }
}
