/**
 * The TeamDays part of the Groups service: companies ask for a team day on the public form, staff
 * see the requests with the closed dates inside their dates, turn one into an event with a reserved
 * block of spots, and run the partner report of hours and matching amounts by company.
 *
 * - requestTeamDay is public: `PW_GroupsTeamDaysForm` checks every input and counts the rate limits
 *   per email and per internet address, and the request is saved through `PW_GroupsTeamDaysSystem`.
 *   Every accepted request gets the same answer, so the form never shows whether an email is known.
 * - The staff operations run in user mode through `PW_GroupsTeamDaysSelector` and user-mode saves.
 * - Shift hours count from the Assignment (decision D4); hours off a shift count from Time Entries.
 *   Only Approved hours count (`PW_GroupsTeamDaysReport`).
 */
public with sharing class PW_GroupsTeamDaysService implements PW_IGroupsTeamDaysService {
    /** Label key the public form shows when a request is accepted. */
    public static final String RECEIVED_KEY = 'myGroup.teamDay.received';
    /** Label key for a record that is gone or that the user cannot see. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** Label key for a shift that ends before it starts. */
    public static final String LABEL_ENDS_BEFORE_START = 'PW_Error_Shf_Ends_Before_Start';

    private static final List<String> STATUSES = new List<String>{
        'New',
        'In Review',
        'Scheduled',
        'Declined',
        'Completed'
    };
    private static final Set<String> OPEN_STATUSES = new Set<String>{ 'New', 'In Review' };
    private static final String SCHEDULED = 'Scheduled';
    private static final String COMPANY_TEAM = 'Company Team';
    private static final String INVITE_ONLY = 'Invite Only';
    private static final String VOLUNTEER_EVENT = 'Volunteer';
    private static final Integer MAX_STATUSES = 200;
    private static final Integer MAX_NAME = 80;

    private final PW_GroupsTeamDaysSelector selector = new PW_GroupsTeamDaysSelector();

    /**
     * Saves a team day request from the public form and emails the requester and the Help Email.
     * @param request the form
     * @return accepted, with the same message for every caller
     * @throws PW_Exception PW_Error_Validation for a bad form, PW_Error_Rate_Limited past a limit
     */
    public PW_SubmitResultDto requestTeamDay(PW_TeamDayRequestInputDto request) {
        String email = PW_GroupsTeamDaysForm.check(request);
        PW_GroupsTeamDaysForm.count(email);
        PW_Team_Day_Request__c saved = PW_GroupsTeamDaysSystem.saveRequest(
            new PW_Team_Day_Request__c(
                PW_Company_Name__c = request.companyName.trim(),
                PW_Requester_Name__c = request.contactName.trim(),
                PW_Requester_Email__c = email,
                PW_Contact__c = PW_GroupsTeamDaysSystem.onlyContactWithEmail(email),
                PW_Headcount__c = request.headcount,
                PW_Earliest_Date__c = request.earliestDate,
                PW_Latest_Date__c = request.latestDate,
                PW_Interests__c = String.isBlank(request.interests) ? null : request.interests.trim(),
                PW_Status__c = STATUSES[0]
            )
        );
        PW_MessagingServices.sends().sendTemplated(PW_GroupsTeamDaysForm.emails(saved));
        PW_SubmitResultDto result = new PW_SubmitResultDto();
        result.accepted = true;
        result.messageKey = RECEIVED_KEY;
        return result;
    }

    /**
     * Lists team day requests for staff, each with the closed dates inside its dates.
     * @param askedFor the statuses to list; empty lists every status
     * @return the requests, soonest first
     * @throws PW_Exception PW_Error_Not_Authorized without access to team day requests,
     *   PW_Error_Validation for an unknown status or more than 200
     */
    public List<PW_TeamDayViewDto> listTeamDayRequests(List<String> askedFor) {
        requireAccess(Schema.SObjectType.PW_Team_Day_Request__c.isAccessible());
        Set<String> wanted = new Set<String>();
        if (askedFor != null) {
            require(askedFor.size() <= MAX_STATUSES, 'At most 200 statuses');
            wanted.addAll(askedFor);
            require(new Set<String>(STATUSES).containsAll(wanted), 'Unknown team day status');
        }
        if (wanted.isEmpty()) {
            wanted.addAll(STATUSES);
        }
        return new PW_GroupsTeamDaysViews(selector).of(selector.requestsWithStatuses(wanted));
    }

    /**
     * Turns a team day request into an event with reserved spots, a Company Team group for the
     * company's Account, and one shift made through ShiftGeneration.createShift.
     * @param request what staff chose
     * @return the request, now Scheduled, with its event
     * @throws PW_Exception PW_Error_Not_Authorized, PW_Error_Not_Found, PW_Error_Validation,
     *   PW_Error_Shf_Ends_Before_Start
     */
    public PW_TeamDayViewDto convertTeamDay(PW_ConvertTeamDayDto request) {
        requireAccess(
            Schema.SObjectType.PW_Team_Day_Request__c.isUpdateable() && Schema.SObjectType.PW_Event__c.isCreateable()
        );
        checkConversion(request);
        PW_Team_Day_Request__c teamDay = selector.requestById(request.requestId);
        if (teamDay == null) {
            throw new PW_Exception('Team day request not found').withLabelKey(LABEL_NOT_FOUND);
        }
        require(
            OPEN_STATUSES.contains(teamDay.PW_Status__c) && teamDay.PW_Event__c == null,
            'The request is already answered'
        );
        require(selector.roleInProgram(request.roleId, request.programId) != null, 'The role is not in the program');

        Account company = companyFor(teamDay);
        PW_Event__c event = new PW_Event__c(
            Name = request.eventName.trim(),
            PW_Program__c = request.programId,
            PW_Event_Type__c = VOLUNTEER_EVENT,
            PW_Start__c = request.startsAt,
            PW_End__c = request.endsAt,
            PW_Location__c = request.locationId,
            PW_Capacity__c = request.reservedSpots,
            PW_Reserved_Spots__c = request.reservedSpots,
            PW_Visibility__c = INVITE_ONLY,
            PW_Show_On_Portal__c = false,
            PW_Team_Day_Request__c = teamDay.Id
        );
        Database.insert(event, AccessLevel.USER_MODE);
        keepCompanyTeam(company, teamDay);
        PW_ShiftGenerationServices.calendar().createShift(shiftFor(request, event.Id));

        teamDay.PW_Status__c = SCHEDULED;
        teamDay.PW_Event__c = event.Id;
        teamDay.PW_Account__c = company.Id;
        teamDay.PW_Program__c = request.programId;
        Database.update(teamDay, AccessLevel.USER_MODE);
        return new PW_GroupsTeamDaysViews(selector).of(new List<PW_Team_Day_Request__c>{ teamDay })[0];
    }

    /**
     * Hours by corporate partner and the matching amount each owes, from one day to another.
     * @param range the first and last day
     * @return one row per company with approved hours, by company name
     * @throws PW_Exception PW_Error_Not_Authorized without access to hours, PW_Error_Validation for
     *   a missing day or a range that ends before it starts
     */
    public List<PW_PartnerReportRowDto> getPartnerReport(PW_DateRangeDto range) {
        requireAccess(Schema.SObjectType.PW_Time_Entry__c.isAccessible());
        require(range != null && range.startDate != null && range.endDate != null, 'Pick both days');
        require(range.endDate >= range.startDate, 'The range ends before it starts');
        PW_GroupsTeamDaysReport report = new PW_GroupsTeamDaysReport()
            .add(selector.timeEntryHours(range.startDate, range.endDate))
            .add(selector.assignmentHours(startOf(range.startDate), startOf(range.endDate.addDays(1))));
        return report.rows(selector.partners(report.companyIds()));
    }

    // Checks what staff chose before anything is read or saved.
    private static void checkConversion(PW_ConvertTeamDayDto request) {
        require(request != null && request.requestId != null, 'Missing request');
        require(PW_GroupsTeamDaysForm.isText(request.eventName, MAX_NAME), 'Event name');
        require(request.programId != null && request.roleId != null, 'Program and role');
        require(request.startsAt != null && request.endsAt != null, 'Start and end');
        require(PW_GroupsTeamDaysForm.isCount(request.reservedSpots), 'Reserved spots');
        if (request.endsAt <= request.startsAt) {
            throw PW_Exception.validation(LABEL_ENDS_BEFORE_START, 'The event ends before it starts');
        }
    }

    // The company's Account, marked as a corporate partner; made when there is none yet.
    private Account companyFor(PW_Team_Day_Request__c teamDay) {
        Account company = null;
        for (Account candidate : selector.companyAccounts(teamDay.PW_Account__c, teamDay.PW_Company_Name__c)) {
            if (company == null || candidate.Id == teamDay.PW_Account__c) {
                company = candidate;
            }
        }
        if (company == null) {
            company = new Account(Name = teamDay.PW_Company_Name__c, PW_Is_Corporate_Partner__c = true);
            Database.insert(company, AccessLevel.USER_MODE);
        } else if (company.PW_Is_Corporate_Partner__c != true) {
            company.PW_Is_Corporate_Partner__c = true;
            Database.update(company, AccessLevel.USER_MODE);
        }
        return company;
    }

    // Makes the Company Team group for the company's Account, unless it already has one.
    private void keepCompanyTeam(Account company, PW_Team_Day_Request__c teamDay) {
        if (selector.companyTeam(company.Id) != null) {
            return;
        }
        Database.insert(
            new PW_Volunteer_Group__c(
                Name = company.Name.left(MAX_NAME),
                PW_Group_Type__c = COMPANY_TEAM,
                PW_Account__c = company.Id,
                PW_Planned_Size__c = teamDay.PW_Headcount__c
            ),
            AccessLevel.USER_MODE
        );
    }

    private static PW_ShiftDraftDto shiftFor(PW_ConvertTeamDayDto request, Id eventId) {
        PW_ShiftDraftDto draft = new PW_ShiftDraftDto();
        draft.roleId = request.roleId;
        draft.eventId = eventId;
        draft.startsAt = request.startsAt;
        draft.endsAt = request.endsAt;
        draft.capacity = request.reservedSpots;
        draft.locationId = request.locationId;
        draft.visibility = INVITE_ONLY;
        return draft;
    }

    private static Datetime startOf(Date day) {
        return Datetime.newInstance(day, Time.newInstance(0, 0, 0, 0));
    }

    // Throws PW_Error_Validation unless a check passed; the detail is for the log only.
    private static void require(Boolean valid, String detail) {
        if (!valid) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
        }
    }

    private static void requireAccess(Boolean allowed) {
        if (!allowed) {
            throw PW_Exception.notAuthorized('No access to team days');
        }
    }
}
