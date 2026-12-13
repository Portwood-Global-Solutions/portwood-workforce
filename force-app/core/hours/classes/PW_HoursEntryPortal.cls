/**
 * The portal operations of the Entry part of the Hours service. Each takes the identity
 * PW_IdentityResolver resolved, refuses one without the self scope, and reads and writes only that
 * person's records through PW_HoursEntrySystem; a placement Id from the client is checked against
 * that person.
 */
public with sharing class PW_HoursEntryPortal {
    private static final String LABEL_VALIDATION = 'PW_Error_Validation';
    private static final String APPROVED = 'Approved';
    private static final String PENDING = 'Pending';
    private static final String AUTOMATIC = 'Automatic';
    private static final String ORG_DEFAULT = 'Org Default';

    private final PW_HoursEntrySystem data = new PW_HoursEntrySystem();

    /**
     * The signed-in person submits hours not tied to a shift. They wait for approval unless the
     * program, or the org when the program says Org Default, approves hours automatically.
     * @param identity the signed-in person
     * @param entry the hours
     * @return the line saved
     */
    public PW_TimeEntryViewDto submit(PW_Identity identity, PW_TimeEntryInputDto entry) {
        Id contactId = signedIn(identity);
        PW_HoursEntryLines.checkEntry(entry);
        PW_Time_Entry__c row = new PW_Time_Entry__c(
            PW_Contact__c = contactId,
            PW_Date__c = entry.entryDate,
            PW_Hours__c = entry.hours,
            PW_Description__c = entry.description.trim(),
            PW_Is_Remote__c = true,
            PW_Status__c = PENDING
        );
        PW_Program__c program = programFor(row, entry, contactId);
        Contact person = data.withHoursNear(contactId, entry.entryDate);
        if (person == null) {
            throw PW_Exception.notAuthorized('The signed-in person was not found');
        }
        PW_HoursEntryLines.checkDailyLimit(new List<PW_Time_Entry__c>{ row }, new List<Contact>{ person });
        if (modeOf(program) == AUTOMATIC) {
            row.PW_Status__c = APPROVED;
            row.PW_Approved_On__c = Datetime.now();
        }
        data.insertEntry(row);
        return PW_HoursEntryViews.entryView(row, person.Name, program?.Name);
    }

    /**
     * The signed-in person's hours lines in a date range, newest first.
     * @param identity the signed-in person
     * @param range the days
     * @return shift hours and Time Entries with their approval status
     */
    public List<PW_TimeEntryViewDto> myLines(PW_Identity identity, PW_DateRangeDto range) {
        Id contactId = signedIn(identity);
        require(
            range?.startDate != null && range.endDate != null && range.startDate <= range.endDate,
            LABEL_VALIDATION
        );
        List<PW_TimeEntryViewDto> lines = new List<PW_TimeEntryViewDto>();
        for (PW_Assignment__c shift : data.myShiftHours(contactId, range)) {
            lines.add(PW_HoursEntryViews.shiftView(shift));
        }
        for (PW_Time_Entry__c row : data.myTimeEntries(contactId, range)) {
            lines.add(PW_HoursEntryViews.entryView(row, row.PW_Contact__r?.Name, row.PW_Program__r?.Name));
        }
        lines.sort(new PW_HoursEntryViews.NewestFirst());
        return lines;
    }

    /**
     * The signed-in person's totals and the value of their time.
     * @param identity the signed-in person
     * @return the totals
     */
    public PW_HoursTotalsDto myTotals(PW_Identity identity) {
        Id contactId = signedIn(identity);
        Contact person = data.totals(new Set<Id>{ contactId }).get(contactId);
        if (person == null) {
            throw PW_Exception.notAuthorized('The signed-in person was not found');
        }
        return PW_HoursEntryTotals.toTotals(person);
    }

    private PW_Program__c programFor(PW_Time_Entry__c row, PW_TimeEntryInputDto entry, Id contactId) {
        if (entry.placementId != null) {
            PW_Placement__c placement = data.placement(entry.placementId);
            if (placement?.PW_Contact__c != contactId) {
                throw PW_Exception.notAuthorized('The placement is not the signed-in person\'s');
            }
            row.PW_Placement__c = placement.Id;
            PW_Program__c program = placement.PW_Role__r?.PW_Program__r;
            row.PW_Program__c = program?.Id;
            row.PW_Chapter__c = placement.PW_Chapter__c ?? program?.PW_Chapter__c;
            return program;
        }
        if (entry.programId == null) {
            return null;
        }
        PW_Program__c program = data.program(entry.programId);
        require(program != null, LABEL_VALIDATION);
        row.PW_Program__c = program.Id;
        row.PW_Chapter__c = program.PW_Chapter__c;
        return program;
    }

    private static String modeOf(PW_Program__c program) {
        String mode = program?.PW_Hours_Approval_Mode__c;
        return String.isBlank(mode) || mode == ORG_DEFAULT ? PW_HoursEntryTotals.approvalMode() : mode;
    }

    private static Id signedIn(PW_Identity identity) {
        if (identity?.contactId == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('A signed-in person with the self scope is needed');
        }
        return identity.contactId;
    }

    private static void require(Boolean condition, String labelKey) {
        if (condition != true) {
            throw PW_Exception.validation(labelKey, 'The request is not valid');
        }
    }
}
