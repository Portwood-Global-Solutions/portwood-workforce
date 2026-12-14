// Team days for staff: Groups.listTeamDayRequests and Groups.convertTeamDay, in user mode.
@IsTest(testFor='ApexClass:PW_GroupsTeamDaysService, ApexClass:PW_GroupsTeamDaysViews')
private class PW_GroupsTeamDaysStaffTest {
    private static final String VALIDATION = PW_Exception.LABEL_VALIDATION;
    private static final String NOT_AUTHORIZED = PW_Exception.LABEL_NOT_AUTHORIZED;
    private static final String NOT_FOUND = PW_GroupsTeamDaysService.LABEL_NOT_FOUND;
    private static final String ENDS_BEFORE_START = PW_GroupsTeamDaysService.LABEL_ENDS_BEFORE_START;
    private static final Integer MANY = 200;

    private static final PW_GroupsTeamDaysService SERVICE = new PW_GroupsTeamDaysService();

    /**
     * Stands in for ShiftGeneration.createShift and records each shift it was asked to make.
     */
    private class RecordingCalendar implements PW_IShiftGenerationCalendarService {
        final List<PW_ShiftDraftDto> drafts = new List<PW_ShiftDraftDto>();
        final PW_IShiftGenerationCalendarService unused = new PW_ShiftGenerationCalendarServiceStub();

        /**
         * Records the shift.
         * @param draft the shift
         * @return an empty view
         */
        public PW_ShiftViewDto createShift(PW_ShiftDraftDto draft) {
            drafts.add(draft);
            return new PW_ShiftViewDto();
        }

        /**
         * Not used here.
         * @param query ignored
         * @return the stub's answer
         */
        public List<PW_ShiftViewDto> listCalendar(PW_CalendarQueryDto query) {
            return unused.listCalendar(query);
        }

        /**
         * Not used here.
         * @param change ignored
         * @return the stub's answer
         */
        public List<PW_ShiftViewDto> updateShifts(PW_ShiftChangeDto change) {
            return unused.updateShifts(change);
        }

        /**
         * Not used here.
         * @param request ignored
         * @return the stub's answer
         */
        public List<PW_ShiftViewDto> copyShifts(PW_CopyShiftsRequestDto request) {
            return unused.copyShifts(request);
        }

        /**
         * Not used here.
         * @param request ignored
         * @return the stub's answer
         */
        public PW_CancelOutcomeDto cancelShifts(PW_CancelShiftsRequestDto request) {
            return unused.cancelShifts(request);
        }

        /**
         * Not used here.
         * @param request ignored
         * @return the stub's answer
         */
        public PW_CancelOutcomeDto cancelLocationDay(PW_CancelDayRequestDto request) {
            return unused.cancelLocationDay(request);
        }
    }

    private static RecordingCalendar recordShifts() {
        RecordingCalendar calendar = new RecordingCalendar();
        PW_ServiceRegistry.setOverride('PW_ShiftGenerationCalendarService', calendar);
        return calendar;
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_Team_Day_Request__c teamDay(String company, String status) {
        return PW_TestDataFactoryPartners.teamDayRequest()
            .put('PW_Company_Name__c', company)
            .put('PW_Status__c', status)
            .put('PW_Earliest_Date__c', Date.today().addDays(20))
            .put('PW_Latest_Date__c', Date.today().addDays(27))
            .put('PW_Headcount__c', 12)
            .insertOne();
    }

    private static PW_Role__c roleInNewProgram(String programName) {
        PW_Program__c program = PW_TestDataFactoryPrograms.program().put('Name', programName).insertOne();
        return PW_TestDataFactoryPrograms.role().withProgram(program.Id).insertOne();
    }

    private static PW_ConvertTeamDayDto conversion(Id requestId, PW_Role__c role) {
        PW_ConvertTeamDayDto request = new PW_ConvertTeamDayDto();
        request.requestId = requestId;
        request.eventName = 'Acme Team Day';
        request.programId = role.PW_Program__c;
        request.roleId = role.Id;
        request.startsAt = Datetime.newInstance(Date.today().addDays(30), Time.newInstance(9, 0, 0, 0));
        request.endsAt = request.startsAt.addHours(3);
        request.reservedSpots = 12;
        return request;
    }

    // The label key a conversion is refused with, or null when it goes through.
    private static String refusalOf(PW_ConvertTeamDayDto request) {
        try {
            SERVICE.convertTeamDay(request);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    // The label key a list is refused with, or null when it answers.
    private static String refusalOf(List<String> statuses) {
        try {
            SERVICE.listTeamDayRequests(statuses);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static Integer eventCount() {
        return [SELECT COUNT() FROM PW_Event__c LIMIT 1000];
    }

    @IsTest
    static void staffSeeRequestsWithTheStatusesTheyPickAndTheClosedDays() {
        List<PW_TeamDayViewDto> views;
        System.runAs(coordinator()) {
            PW_Role__c otherRole = roleInNewProgram('Youth Mentoring');
            teamDay('Acme Logistics', 'New');
            teamDay('Harbor Credit Union', 'Scheduled');
            teamDay('Lincoln Bank', 'Declined');
            Date inside = Date.today().addDays(22);
            PW_TestDataFactoryPrograms.closedDate()
                .put('PW_Date__c', inside)
                .put('PW_Reason__c', 'Inventory Day')
                .insertOne();
            PW_TestDataFactoryPrograms.closedDate().put('PW_Date__c', Date.today().addDays(40)).insertOne();
            PW_TestDataFactoryPrograms.closedDate()
                .put('PW_Date__c', inside.addDays(1))
                .put('PW_Program__c', otherRole.PW_Program__c)
                .insertOne();
            views = SERVICE.listTeamDayRequests(new List<String>{ 'New', 'Scheduled' });
        }
        Assert.areEqual(2, views.size(), 'Only New and Scheduled requests are listed');
        Map<String, PW_TeamDayViewDto> byCompany = new Map<String, PW_TeamDayViewDto>();
        for (PW_TeamDayViewDto view : views) {
            byCompany.put(view.companyName, view);
        }
        Assert.areEqual('New', byCompany.get('Acme Logistics').status, 'Acme is New');
        Assert.areEqual('Scheduled', byCompany.get('Harbor Credit Union').status, 'Harbor is Scheduled');
        Assert.isFalse(byCompany.containsKey('Lincoln Bank'), 'Declined requests are not listed');
        PW_TeamDayViewDto acme = byCompany.get('Acme Logistics');
        Assert.areEqual(12, acme.headcount, 'headcount');
        Assert.areEqual(Date.today().addDays(20), acme.earliestDate, 'earliestDate');
        Assert.areEqual(Date.today().addDays(27), acme.latestDate, 'latestDate');
        Assert.areEqual(1, acme.closedDays.size(), 'Only the all-locations closed date inside the dates is flagged');
        Assert.areEqual(Date.today().addDays(22), acme.closedDays[0].closedOn, 'closedOn');
        Assert.areEqual('Inventory Day', acme.closedDays[0].reason, 'reason');
    }

    @IsTest
    static void noStatusesListsEveryRequestAndAnUnknownStatusIsRefused() {
        List<String> tooMany = new List<String>();
        for (Integer i = 0; i <= MANY; i++) {
            tooMany.add('New');
        }
        System.runAs(coordinator()) {
            teamDay('Acme Logistics', 'New');
            teamDay('Lincoln Bank', 'Declined');
            Assert.areEqual(2, SERVICE.listTeamDayRequests(new List<String>()).size(), 'Empty lists every status');
            Assert.areEqual(2, SERVICE.listTeamDayRequests(null).size(), 'Null lists every status');
            Assert.areEqual(VALIDATION, refusalOf(new List<String>{ 'Lost' }), 'An unknown status is refused');
            Assert.areEqual(VALIDATION, refusalOf(tooMany), 'More than 200 statuses are refused');
        }
    }

    @IsTest
    static void twoHundredRequestsComeBackInOneCallWithinBudget() {
        List<PW_TeamDayViewDto> views;
        Integer queries;
        Integer saves;
        Integer cpu;
        System.runAs(coordinator()) {
            PW_TestDataFactoryPartners.teamDayRequest()
                .put('PW_Earliest_Date__c', Date.today().addDays(10))
                .put('PW_Latest_Date__c', Date.today().addDays(20))
                .insertMany(MANY);
            PW_TestDataFactoryPrograms.closedDate().put('PW_Date__c', Date.today().addDays(15)).insertOne();
            Test.startTest();
            Integer started = Limits.getCpuTime();
            views = SERVICE.listTeamDayRequests(new List<String>{ 'New' });
            cpu = Limits.getCpuTime() - started;
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(MANY, views.size(), 'All 200 requests are listed');
        Assert.areEqual(1, views[MANY - 1].closedDays.size(), 'Each request carries its closed day');
        Assert.isTrue(queries <= 2, 'listTeamDayRequests should stay within 2 SOQL queries, used ' + queries);
        Assert.areEqual(0, saves, 'listTeamDayRequests saves nothing');
        Assert.isTrue(cpu <= 500, 'listTeamDayRequests should stay within 500 ms CPU, used ' + cpu);
    }

    @IsTest
    static void aUserWithNoPortwoodAccessSeesAndChangesNothing() {
        PW_Team_Day_Request__c acme = teamDay('Acme Logistics', 'New');
        PW_DateRangeDto range = new PW_DateRangeDto();
        range.startDate = Date.today();
        range.endDate = Date.today();
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        String reportRefusal;
        System.runAs(nobody) {
            Assert.areEqual(NOT_AUTHORIZED, refusalOf(new List<String>{ 'New' }), 'Listing is refused');
            Assert.areEqual(NOT_AUTHORIZED, refusalOf(new PW_ConvertTeamDayDto()), 'Converting is refused');
            try {
                SERVICE.getPartnerReport(range);
            } catch (PW_Exception error) {
                reportRefusal = error.getLabelKey();
            }
        }
        Assert.areEqual(NOT_AUTHORIZED, reportRefusal, 'The partner report is refused');
        Assert.areEqual(
            'New',
            [SELECT PW_Status__c FROM PW_Team_Day_Request__c WHERE Id = :acme.Id].PW_Status__c,
            'The request is unchanged'
        );
    }

    @IsTest
    static void aRequestBecomesAnEventWithReservedSpotsAGroupAndAShift() {
        RecordingCalendar calendar = recordShifts();
        PW_TeamDayViewDto view;
        PW_ConvertTeamDayDto request;
        Integer queries;
        Integer saves;
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleInNewProgram('Food Bank');
            request = conversion(teamDay('Acme Logistics', 'New').Id, sorter);
            Test.startTest();
            view = SERVICE.convertTeamDay(request);
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.isTrue(queries <= 8, 'convertTeamDay should stay within 8 SOQL queries, used ' + queries);
        Assert.isTrue(saves <= 6, 'convertTeamDay should stay within 6 DML statements, used ' + saves);

        PW_Event__c event = [
            SELECT Name, PW_Program__c, PW_Start__c, PW_End__c, PW_Reserved_Spots__c, PW_Team_Day_Request__c
            FROM PW_Event__c
            LIMIT 1
        ];
        Assert.areEqual('Acme Team Day', event.Name, 'Event name');
        Assert.areEqual(request.programId, event.PW_Program__c, 'Event program');
        Assert.areEqual(request.startsAt, event.PW_Start__c, 'Event start');
        Assert.areEqual(request.endsAt, event.PW_End__c, 'Event end');
        Assert.areEqual(12, event.PW_Reserved_Spots__c, 'Reserved Spots');
        Assert.areEqual(request.requestId, event.PW_Team_Day_Request__c, 'The event points at the request');

        PW_Team_Day_Request__c saved = [
            SELECT
                PW_Status__c,
                PW_Event__c,
                PW_Account__c,
                PW_Account__r.Name,
                PW_Account__r.PW_Is_Corporate_Partner__c
            FROM PW_Team_Day_Request__c
            WHERE Id = :request.requestId
        ];
        Assert.areEqual('Scheduled', saved.PW_Status__c, 'The request is Scheduled');
        Assert.areEqual(event.Id, saved.PW_Event__c, 'The request points at the event');
        Assert.areEqual('Acme Logistics', saved.PW_Account__r.Name, 'The request gets the company Account');
        Assert.isTrue(saved.PW_Account__r.PW_Is_Corporate_Partner__c, 'The company is a corporate partner');

        PW_Volunteer_Group__c team = [
            SELECT Name, PW_Group_Type__c
            FROM PW_Volunteer_Group__c
            WHERE PW_Account__c = :saved.PW_Account__c
        ];
        Assert.areEqual('Acme Logistics', team.Name, 'The group is named for the company');
        Assert.areEqual('Company Team', team.PW_Group_Type__c, 'Group Type');

        Assert.areEqual(1, calendar.drafts.size(), 'One shift is made through ShiftGeneration.createShift');
        Assert.areEqual(12, calendar.drafts[0].capacity, 'People Needed is the reserved spots');
        Assert.areEqual(event.Id, calendar.drafts[0].eventId, 'The shift belongs to the event');
        Assert.areEqual(request.roleId, calendar.drafts[0].roleId, 'The shift is for the role');

        Assert.areEqual('Scheduled', view.status, 'The answer is Scheduled');
        Assert.areEqual(event.Id, view.eventId, 'The answer carries the event');
    }

    @IsTest
    static void anExistingCompanyAndItsTeamAreReused() {
        recordShifts();
        Account acme;
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleInNewProgram('Food Bank');
            acme = PW_TestDataFactory.account().put('Name', 'Acme Logistics').insertOne();
            PW_TestDataFactoryPeople.volunteerGroup()
                .put('Name', 'Acme Volunteers')
                .put('PW_Group_Type__c', 'Company Team')
                .put('PW_Account__c', acme.Id)
                .insertOne();
            SERVICE.convertTeamDay(conversion(teamDay('Acme Logistics', 'In Review').Id, sorter));
        }
        Assert.isTrue(
            [SELECT PW_Is_Corporate_Partner__c FROM Account WHERE Id = :acme.Id].PW_Is_Corporate_Partner__c,
            'The existing Account becomes a corporate partner'
        );
        Assert.areEqual(1, [SELECT COUNT() FROM Account WHERE Name = 'Acme Logistics'], 'No second Account is made');
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Volunteer_Group__c WHERE PW_Account__c = :acme.Id],
            'The Company Team is reused'
        );
    }

    @IsTest
    static void aRemovedRequestIsNotFound() {
        RecordingCalendar calendar = recordShifts();
        String refusal;
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleInNewProgram('Food Bank');
            PW_Team_Day_Request__c gone = teamDay('Acme Logistics', 'New');
            Database.delete(gone, AccessLevel.USER_MODE);
            refusal = refusalOf(conversion(gone.Id, sorter));
        }
        Assert.areEqual(NOT_FOUND, refusal, 'A removed request is PW_Error_Not_Found');
        Assert.areEqual(0, eventCount(), 'No Event is made');
        Assert.isTrue(calendar.drafts.isEmpty(), 'No shift is made');
    }

    @IsTest
    static void anEventThatEndsBeforeItStartsIsRefused() {
        recordShifts();
        String refusal;
        PW_Team_Day_Request__c acme;
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleInNewProgram('Food Bank');
            acme = teamDay('Acme Logistics', 'New');
            PW_ConvertTeamDayDto request = conversion(acme.Id, sorter);
            request.endsAt = request.startsAt.addHours(-3);
            refusal = refusalOf(request);
        }
        Assert.areEqual(ENDS_BEFORE_START, refusal, 'An event that ends before it starts is refused');
        Assert.areEqual(
            'New',
            [SELECT PW_Status__c FROM PW_Team_Day_Request__c WHERE Id = :acme.Id].PW_Status__c,
            'The request is still New'
        );
        Assert.areEqual(0, eventCount(), 'No Event is made');
    }

    @IsTest
    static void aRoleFromAnotherProgramOrAnAnsweredRequestIsRefused() {
        RecordingCalendar calendar = recordShifts();
        System.runAs(coordinator()) {
            PW_Role__c sorter = roleInNewProgram('Food Bank');
            PW_Role__c tutor = roleInNewProgram('Youth Mentoring');
            Id acmeId = teamDay('Acme Logistics', 'New').Id;
            PW_ConvertTeamDayDto wrongRole = conversion(acmeId, sorter);
            wrongRole.roleId = tutor.Id;
            PW_ConvertTeamDayDto declined = conversion(teamDay('Lincoln Bank', 'Declined').Id, sorter);
            PW_ConvertTeamDayDto noSpots = conversion(acmeId, sorter);
            noSpots.reservedSpots = 0;
            PW_ConvertTeamDayDto noName = conversion(acmeId, sorter);
            noName.eventName = '';
            Assert.areEqual(VALIDATION, refusalOf(wrongRole), 'A role from another program is refused');
            Assert.areEqual(VALIDATION, refusalOf(declined), 'A declined request is refused');
            Assert.areEqual(VALIDATION, refusalOf(noSpots), 'Zero reserved spots are refused');
            Assert.areEqual(VALIDATION, refusalOf(noName), 'A blank event name is refused');
            Assert.areEqual(VALIDATION, refusalOf((PW_ConvertTeamDayDto) null), 'No request is refused');
        }
        Assert.areEqual(0, eventCount(), 'No Event is made');
        Assert.isTrue(calendar.drafts.isEmpty(), 'No shift is made');
    }
}
