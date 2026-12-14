/**
 * Tests for the daily limit on the Roster part of the Hours service (HRS-001, HRS-015): a check-out
 * or close-out past the limit is never refused; its hours are cut to what fits and left Pending.
 */
@IsTest(testFor='ApexClass:PW_HoursRosterRun, ApexClass:PW_HoursRosterCloseOut')
private class PW_HoursRosterDailyLimitTest {
    private static final String ZONE = 'America/Chicago';

    // A time today in the shift's time zone.
    private static Datetime localAt(Integer hour) {
        Date localDay = Date.valueOf(Datetime.now().format('yyyy-MM-dd', ZONE));
        Datetime asGmt = Datetime.newInstanceGmt(localDay, Time.newInstance(hour, 0, 0, 0));
        return asGmt.addSeconds(-TimeZone.getTimeZone(ZONE).getOffset(asGmt) / 1000);
    }

    // Run as the staff member: a shift today, 9:00 to 12:00, in a program that approves hours itself,
    // and a person with all but one hour of the day already logged.
    private static PW_Assignment__c bookedToday(User staff) {
        PW_Program__c program = PW_TestDataFactoryPrograms.program()
            .put('PW_Hours_Approval_Mode__c', 'Automatic')
            .put('OwnerId', staff.Id)
            .insertOne();
        PW_Location__c place = PW_TestDataFactoryPrograms.location().put('PW_Time_Zone__c', ZONE).insertOne();
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
            .withRole(PW_TestDataFactoryPrograms.role().withProgram(program.Id).insertOne().Id)
            .withStart(localAt(9))
            .withEnd(localAt(12))
            .put('PW_Location__c', place.Id)
            .insertOne();
        Contact ana = PW_TestDataFactory.contact().put('LastName', 'Ruiz').insertOne();
        PW_TestDataFactoryScheduling.timeEntry()
            .withContact(ana.Id)
            .withDate(shift.PW_Start__c.date())
            .withHours(PW_HoursRules.dailyLimit() - 1)
            .withStatus('Approved')
            .insertOne();
        return PW_TestDataFactoryScheduling.assignment()
            .withShift(shift.Id)
            .withContact(ana.Id)
            .withStatus('Confirmed')
            .insertOne();
    }

    private static PW_RosterActionDto tap(Id assignmentId, String kind, Integer hour) {
        PW_RosterActionDto action = new PW_RosterActionDto();
        action.assignmentId = assignmentId;
        action.action = kind;
        action.at = localAt(hour);
        return action;
    }

    private static PW_Assignment__c saved(Id assignmentId) {
        return [
            SELECT PW_Status__c, PW_Hours__c, PW_Hours_Status__c
            FROM PW_Assignment__c
            WHERE Id = :assignmentId
            WITH SYSTEM_MODE
        ];
    }

    @IsTest
    static void aCheckOutPastTheLimitKeepsWhatFitsForACoordinatorToReview() {
        User staff = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        PW_Assignment__c booking;

        System.runAs(staff) {
            booking = bookedToday(staff);
            List<PW_RosterActionResultDto> results = PW_HoursServices.roster()
                .applyRosterActions(
                    new List<PW_RosterActionDto>{ tap(booking.Id, 'CheckIn', 9), tap(booking.Id, 'CheckOut', 12) }
                );
            Assert.isNull(results[1].errorKey, 'The check-out is not refused');
        }

        PW_Assignment__c after = saved(booking.Id);
        Assert.areEqual('Completed', after.PW_Status__c, 'Checked out');
        Assert.areEqual(1, after.PW_Hours__c, 'Only the hour left in the day');
        Assert.areEqual('Pending', after.PW_Hours_Status__c, 'Cut hours wait for a coordinator');
    }

    @IsTest
    static void anUndoneCheckOutFreesItsHoursInTheSameCall() {
        User staff = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        PW_Assignment__c booking;

        System.runAs(staff) {
            booking = bookedToday(staff);
            PW_HoursServices.roster()
                .applyRosterActions(
                    new List<PW_RosterActionDto>{
                        tap(booking.Id, 'CheckIn', 9),
                        tap(booking.Id, 'CheckOut', 12),
                        tap(booking.Id, 'Undo', 12),
                        tap(booking.Id, 'CheckOut', 10)
                    }
                );
        }

        PW_Assignment__c after = saved(booking.Id);
        Assert.areEqual(1, after.PW_Hours__c, 'The hour fits once the first check-out is undone');
        Assert.areEqual('Approved', after.PW_Hours_Status__c, 'Hours that fit are approved as the program says');
    }

    @IsTest
    static void aCloseOutPastTheLimitKeepsWhatFitsForACoordinatorToReview() {
        User staff = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        PW_Assignment__c booking;
        PW_CloseOutRequestDto request = new PW_CloseOutRequestDto();

        System.runAs(staff) {
            booking = bookedToday(staff);
            request.shiftId = booking.PW_Shift__c;
            request.attendedAssignmentIds = new List<Id>{ booking.Id };
            PW_HoursServices.roster().closeOutShift(request);
        }

        PW_Assignment__c after = saved(booking.Id);
        Assert.areEqual(1, after.PW_Hours__c, 'Three hours on the shift, one left in the day');
        Assert.areEqual('Pending', after.PW_Hours_Status__c, 'Cut hours wait for a coordinator');
    }
}
