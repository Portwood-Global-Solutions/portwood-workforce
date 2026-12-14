/**
 * Tests for offline check-out hours (KSK-008): a replayed check-out sets Hours and Hours Status as an
 * online one does (PW_HoursRules), and one past the daily limit is never refused: it keeps the hours
 * that fit and is left Pending for a coordinator, while the other rows apply as usual.
 */
@IsTest(testFor='ApexClass:PW_KioskOfflineService, ApexClass:PW_KioskOfflineSystem')
private class PW_KioskOfflineHoursTest {
    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    // Today, noon in Chicago, 4 hours long, at a new place, in a program that approves hours itself.
    private static PW_Shift__c shiftToday(Id leadId) {
        PW_Location__c north = PW_TestDataFactoryPrograms.location()
            .put('PW_Time_Zone__c', 'America/Chicago')
            .insertOne();
        PW_Program__c program = PW_TestDataFactoryPrograms.program()
            .put('PW_Hours_Approval_Mode__c', 'Automatic')
            .insertOne();
        Datetime noon = PW_KioskOfflineService.dayOf('America/Chicago', Datetime.now())[0].addHours(12);
        return PW_TestDataFactoryScheduling.shift()
            .withRole(PW_TestDataFactoryPrograms.role().withProgram(program.Id).insertOne().Id)
            .put('PW_Location__c', north.Id)
            .put('PW_Lead_Contact__c', leadId)
            .put('PW_Start__c', noon)
            .put('PW_End__c', noon.addHours(4))
            .insertOne();
    }

    // A booking checked in at the start of the shift; hoursLogged already on the person's day.
    private static PW_Assignment__c checkedIn(PW_Shift__c shift, Decimal hoursLogged) {
        Contact person = PW_TestDataFactory.contact().put('LastName', 'Ruiz').insertOne();
        if (hoursLogged > 0) {
            PW_TestDataFactoryScheduling.timeEntry()
                .withContact(person.Id)
                .withDate(shift.PW_Start__c.date())
                .withHours(hoursLogged)
                .withStatus('Approved')
                .insertOne();
        }
        return PW_TestDataFactoryScheduling.assignment()
            .withShift(shift.Id)
            .withContact(person.Id)
            .withStatus('Checked In')
            .put('PW_Check_In_Time__c', shift.PW_Start__c)
            .insertOne();
    }

    private static PW_OfflineRosterActionDto checkOutAt(Id assignmentId, Datetime at, String ref) {
        PW_OfflineRosterActionDto action = new PW_OfflineRosterActionDto();
        action.assignmentId = assignmentId;
        action.action = 'CheckOut';
        action.clientRef = ref;
        action.at = at;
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
    static void anOfflineCheckOutSetsHoursAndHoursStatusLikeAnOnlineOne() {
        System.runAs(admin()) {
            PW_Shift__c shift = shiftToday(null);
            PW_Assignment__c ava = checkedIn(shift, 0);
            PW_Kiosk_Device__c device = PW_TestDataFactoryOperations.kioskDevice()
                .put('PW_Location__c', shift.PW_Location__c)
                .put('PW_Active__c', true)
                .insertOne();

            List<PW_RosterActionResultDto> results = PW_KioskServices.offline()
                .syncOfflineActions(
                    PW_Identity.forKiosk(device.Id, null),
                    new List<PW_OfflineRosterActionDto>{ checkOutAt(ava.Id, shift.PW_Start__c.addMinutes(150), 'k1') }
                );

            Assert.isNull(results[0].errorKey, 'Applied');
            Assert.areEqual(2.5, results[0].hours, 'Two and a half hours from the times');
            Assert.areEqual('Approved', saved(ava.Id).PW_Hours_Status__c, 'The program approves hours itself');
        }
    }

    @IsTest
    static void anOfflineCheckOutPastTheDailyLimitKeepsWhatFitsAndTheOtherRowsApply() {
        System.runAs(admin()) {
            Contact leo = PW_TestDataFactory.contact().put('LastName', 'Lead').insertOne();
            PW_Shift__c shift = shiftToday(leo.Id);
            PW_Assignment__c ava = checkedIn(shift, PW_HoursRules.dailyLimit() - 1);
            PW_Assignment__c ben = checkedIn(shift, 0);
            Datetime fourHoursIn = shift.PW_Start__c.addHours(4);

            List<PW_RosterActionResultDto> results = PW_KioskServices.offline()
                .syncOfflineActions(
                    new PW_Identity(leo.Id, PW_Identity.MODE_LEAD, null),
                    new List<PW_OfflineRosterActionDto>{
                        checkOutAt(ava.Id, fourHoursIn, 'l1'),
                        checkOutAt(ben.Id, fourHoursIn, 'l2')
                    }
                );

            Assert.isNull(results[0].errorKey, 'An offline check-out is never refused');
            PW_Assignment__c avaAfter = saved(ava.Id);
            Assert.areEqual('Completed', avaAfter.PW_Status__c, 'Ava is checked out');
            Assert.areEqual(1, avaAfter.PW_Hours__c, 'Only the hour left in her day');
            Assert.areEqual('Pending', avaAfter.PW_Hours_Status__c, 'Cut hours wait for a coordinator');
            PW_Assignment__c benAfter = saved(ben.Id);
            Assert.areEqual(4, benAfter.PW_Hours__c, 'Ben keeps his four hours');
            Assert.areEqual('Approved', benAfter.PW_Hours_Status__c, 'Hours that fit are approved as the program says');
        }
    }

    @IsTest
    static void replay200OfflineCheckOutsInOneCall() {
        System.runAs(admin()) {
            Contact leo = PW_TestDataFactory.contact().put('LastName', 'Lead').insertOne();
            PW_Shift__c shift = shiftToday(leo.Id);
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Contact each : PW_TestDataFactory.createContacts(200)) {
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => shift.Id,
                        PW_Assignment__c.PW_Contact__c => each.Id,
                        PW_Assignment__c.PW_Status__c => 'Checked In',
                        PW_Assignment__c.PW_Check_In_Time__c => shift.PW_Start__c
                    }
                );
            }
            List<PW_OfflineRosterActionDto> actions = new List<PW_OfflineRosterActionDto>();
            for (PW_Assignment__c booking : PW_TestDataFactoryScheduling.assignment().insertRows(rows)) {
                actions.add(checkOutAt(booking.Id, shift.PW_Start__c.addHours(3), 'o' + actions.size()));
            }

            Test.startTest();
            PW_KioskServices.offline()
                .syncOfflineActions(new PW_Identity(leo.Id, PW_Identity.MODE_LEAD, null), actions);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.isTrue(queries <= 4, 'At most 4 queries, used ' + queries);
            Assert.isTrue(statements <= 2, 'At most 2 DML statements, used ' + statements);
            Assert.isTrue(cpu <= 3000, 'At most 3000 ms of CPU, used ' + cpu);
            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM PW_Assignment__c
                    WHERE PW_Shift__c = :shift.Id AND PW_Hours__c = 3
                    WITH SYSTEM_MODE
                ],
                'All 200 have three hours'
            );
        }
    }
}
