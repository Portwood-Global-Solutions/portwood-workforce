/**
 * Builds the Time Entries staff log: one per person and entry, saved Approved by the staff member,
 * with the program and chapter taken from the entry's program or placement.
 */
public with sharing class PW_HoursEntryLines {
    private final Map<Id, PW_Program__c> programs;
    private final Map<Id, PW_Placement__c> placements;
    private final Map<Id, String> names = new Map<Id, String>();

    /**
     * Keeps the programs and placements the entries name.
     * @param programs the programs, by Id
     * @param placements the placements, by Id
     */
    public PW_HoursEntryLines(Map<Id, PW_Program__c> programs, Map<Id, PW_Placement__c> placements) {
        this.programs = programs;
        this.placements = placements;
        for (PW_Program__c program : programs.values()) {
            names.put(program.Id, program.Name);
        }
        for (PW_Placement__c placement : placements.values()) {
            PW_Program__c program = placement.PW_Role__r?.PW_Program__r;
            if (program?.Id != null) {
                names.put(program.Id, program.Name);
            }
        }
    }

    /**
     * Builds one Time Entry per person and entry.
     * @param people the people, already read
     * @param inputs the entries, already checked
     * @return the Time Entries to save
     */
    public List<PW_Time_Entry__c> staffEntries(List<Contact> people, List<PW_TimeEntryInputDto> inputs) {
        List<PW_Time_Entry__c> rows = new List<PW_Time_Entry__c>();
        for (Contact person : people) {
            names.put(person.Id, person.Name);
            for (PW_TimeEntryInputDto input : inputs) {
                rows.add(entryFor(person.Id, input));
            }
        }
        return rows;
    }

    /**
     * The name of a person or program met while building.
     * @param recordId the person or program
     * @return the name, or null
     */
    public String nameOf(Id recordId) {
        return recordId == null ? null : names.get(recordId);
    }

    private PW_Time_Entry__c entryFor(Id contactId, PW_TimeEntryInputDto input) {
        PW_Time_Entry__c row = new PW_Time_Entry__c(
            PW_Contact__c = contactId,
            PW_Date__c = input.entryDate,
            PW_Hours__c = input.hours,
            PW_Description__c = input.description.trim(),
            PW_Status__c = 'Approved',
            PW_Approved_By__c = UserInfo.getUserId(),
            PW_Approved_On__c = Datetime.now()
        );
        if (input.placementId != null) {
            PW_Placement__c placement = placements.get(input.placementId);
            if (placement?.PW_Contact__c != contactId) {
                throw PW_Exception.validation('PW_Error_Validation', 'The placement is not this person\'s');
            }
            row.PW_Placement__c = placement.Id;
            row.PW_Program__c = input.programId ?? placement.PW_Role__r?.PW_Program__c;
            row.PW_Chapter__c = placement.PW_Chapter__c ?? placement.PW_Role__r?.PW_Program__r?.PW_Chapter__c;
            return row;
        }
        if (input.programId != null) {
            PW_Program__c program = programs.get(input.programId);
            if (program == null) {
                throw PW_Exception.validation('PW_Error_Validation', 'The program was not found');
            }
            row.PW_Program__c = program.Id;
            row.PW_Chapter__c = program.PW_Chapter__c;
        }
        return row;
    }

    /**
     * Checks one entry: a day not in the future, some hours but no more than fit in a day, a
     * description, and Ids of the right kind.
     * @param entry the entry
     */
    public static void checkEntry(PW_TimeEntryInputDto entry) {
        require(entry != null && entry.entryDate != null && entry.entryDate <= Date.today(), 'PW_Error_Validation');
        require(entry.hours != null && entry.hours > 0, 'PW_Error_Validation');
        require(
            String.isNotBlank(entry.description) && entry.description.trim().length() <= 1000,
            'PW_Error_Validation'
        );
        require(
            entry.programId == null || entry.programId.getSObjectType() == PW_Program__c.SObjectType,
            'PW_Error_Validation'
        );
        require(
            entry.placementId == null || entry.placementId.getSObjectType() == PW_Placement__c.SObjectType,
            'PW_Error_Validation'
        );
        if (entry.hours > PW_HoursEntryTotals.dailyLimit()) {
            throw PW_Exception.validation('PW_Error_Hrs_Hours_Too_High', 'More hours than fit in one day');
        }
    }

    /**
     * Refuses hours that would put a person past the daily limit on a day.
     * @param rows the new Time Entries
     * @param people the people with their hours near those days
     */
    public static void checkDailyLimit(List<PW_Time_Entry__c> rows, List<Contact> people) {
        Map<String, Decimal> byDay = new Map<String, Decimal>();
        for (Contact person : people) {
            for (PW_Time_Entry__c existing : person.PW_Time_Entries__r) {
                addTo(byDay, person.Id + '|' + existing.PW_Date__c, existing.PW_Hours__c);
            }
            for (PW_Assignment__c shift : person.PW_Assignments__r) {
                addTo(byDay, person.Id + '|' + shift.PW_Shift__r.PW_Start__c.date(), shift.PW_Hours__c);
            }
        }
        Decimal dailyLimit = PW_HoursEntryTotals.dailyLimit();
        for (PW_Time_Entry__c row : rows) {
            if (addTo(byDay, row.PW_Contact__c + '|' + row.PW_Date__c, row.PW_Hours__c) > dailyLimit) {
                throw PW_Exception.validation('PW_Error_Hrs_Hours_Too_High', 'More hours than fit in one day');
            }
        }
    }

    private static Decimal addTo(Map<String, Decimal> byDay, String key, Decimal hours) {
        Decimal total = (byDay.get(key) ?? 0) + (hours ?? 0);
        byDay.put(key, total);
        return total;
    }

    /**
     * Refuses a request when a condition does not hold.
     * @param condition what must be true
     * @param labelKey the error label
     */
    private static void require(Boolean condition, String labelKey) {
        if (condition != true) {
            throw PW_Exception.validation(labelKey, 'The request is not valid');
        }
    }

    /**
     * Checks a list of Ids: 200 at most, each of the expected kind.
     * @param ids the Ids
     * @param expected the kind of record
     * @return the Ids as a set
     */
    public static Set<Id> typedIds(List<Id> ids, SObjectType expected) {
        if (ids.size() > 200) {
            throw PW_Exception.validation('PW_Error_Too_Many', 'More than 200 people');
        }
        Set<Id> result = new Set<Id>();
        for (Id value : ids) {
            require(value != null && value.getSObjectType() == expected, 'PW_Error_Validation');
            result.add(value);
        }
        return result;
    }
}
