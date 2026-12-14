/**
 * Tests for PW_HoursRules. Without sharing, like the PW_*System classes that pass SYSTEM_MODE: the
 * rules class has inherited sharing, so system mode reads every record only for such a caller.
 */
@IsTest(testFor='ApexClass:PW_HoursRules')
private without sharing class PW_HoursRulesTest {
    private static final Date SERVED_ON = Date.today().addDays(-2);

    @IsTest
    static void automaticApprovesHoursAndEveryOtherModeLeavesThemPending() {
        System.runAs(staff()) {
            String orgMode = PW_Settings__mdt.getInstance('Default')?.PW_Hours_Approval_Mode__c;
            String orgStatus = orgMode == 'Automatic' ? 'Approved' : 'Pending';

            Assert.areEqual('Approved', PW_HoursRules.hoursStatus('Automatic'), 'Automatic approves hours');
            Assert.areEqual('Pending', PW_HoursRules.hoursStatus('Coordinator'), 'Coordinator leaves them pending');
            Assert.areEqual('Pending', PW_HoursRules.hoursStatus('Shift Lead'), 'Shift Lead leaves them pending');
            Assert.areEqual(orgStatus, PW_HoursRules.hoursStatus('Org Default'), 'Org Default follows the setting');
            Assert.areEqual(orgStatus, PW_HoursRules.hoursStatus(null), 'No program follows the setting');
        }
    }

    @IsTest
    static void theDailyLimitComesFromTheSettingOrIsTwelve() {
        System.runAs(staff()) {
            Decimal setting = PW_Settings__mdt.getInstance('Default')?.PW_Daily_Hours_Limit__c;

            Assert.areEqual(setting ?? 12, PW_HoursRules.dailyLimit(), 'The setting, or 12 when it is blank');
        }
    }

    @IsTest
    static void aDayCountsTimeEntriesAndShiftHoursThatAreNotRejected() {
        Contact ana = PW_TestDataFactory.contact().put('LastName', 'Ruiz').insertOne();
        entry(ana.Id, 2, 'Approved');
        entry(ana.Id, 1.5, 'Pending');
        entry(ana.Id, 4, 'Rejected');
        PW_TestDataFactoryScheduling.timeEntry()
            .withContact(ana.Id)
            .withDate(SERVED_ON.addDays(-1))
            .withHours(3)
            .insertOne();
        shiftHours(ana.Id, 3, 'Approved');
        shiftHours(ana.Id, 5, 'Rejected');

        User coordinator = staff();
        PW_HoursRules.HoursByDay byDay;
        Integer queries;
        System.runAs(coordinator) {
            Test.startTest();
            byDay = PW_HoursRules.hoursByPersonDay(new Set<Id>{ ana.Id }, servedOn(), AccessLevel.SYSTEM_MODE);
            queries = Limits.getQueries();
            Test.stopTest();
        }

        Decimal room = PW_HoursRules.dailyLimit() - 6.5;
        Assert.areEqual(1, queries, 'One query, whatever the number of people');
        Assert.areEqual(room, byDay.hoursThatFit(ana.Id, SERVED_ON, 99), '6.5 hours are taken');
        Assert.isTrue(byDay.fitsInDay(ana.Id, SERVED_ON, room), 'What is left fits');
        Assert.isFalse(byDay.fitsInDay(ana.Id, SERVED_ON, room + 0.25), 'A quarter hour more does not');
    }

    @IsTest
    static void hoursPastTheLimitAreCutToWhatFitsAndNeverBelowZero() {
        System.runAs(staff()) {
            Id ana = PW_TestDataFactory.contact().put('LastName', 'Ruiz').insertOne().Id;
            Decimal dailyLimit = PW_HoursRules.dailyLimit();
            PW_HoursRules.HoursByDay byDay = PW_HoursRules.hoursByPersonDay(new List<Contact>());

            byDay.add(ana, SERVED_ON, dailyLimit - 1);
            Decimal cut = byDay.hoursThatFit(ana, SERVED_ON, 3);
            byDay.add(ana, SERVED_ON, 2);
            Decimal none = byDay.hoursThatFit(ana, SERVED_ON, 3);
            byDay.add(ana, SERVED_ON, -2);

            Assert.areEqual(1, cut, 'One hour is left in the day');
            Assert.areEqual(0, none, 'A day past the limit has no room, not less than none');
            Assert.areEqual(1, byDay.hoursThatFit(ana, SERVED_ON, 3), 'Hours taken back free the room');
            Assert.areEqual(3, byDay.hoursThatFit(ana, SERVED_ON.addDays(1), 3), 'Another day is empty');
            Assert.isTrue(byDay.fitsInDay(ana, SERVED_ON, null), 'No hours always fit');
        }
    }

    @IsTest
    static void userModeShowsSomeoneWithoutAccessNoOne() {
        Contact ana = PW_TestDataFactory.contact().put('LastName', 'Ruiz').insertOne();
        entry(ana.Id, 2, 'Approved');
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Boolean refused = false;
        List<Contact> found;

        System.runAs(outsider) {
            try {
                PW_HoursRules.withHoursNear(new Set<Id>{ ana.Id }, servedOn(), AccessLevel.USER_MODE);
            } catch (QueryException error) {
                refused = true;
            }
            found = PW_HoursRules.withHoursNear(new Set<Id>{ ana.Id }, servedOn(), AccessLevel.SYSTEM_MODE);
        }

        Assert.isTrue(refused, 'In user mode someone without Contact access reads nothing');
        Assert.areEqual(1, found.size(), 'A caller that checked who may act reads in system mode');
        Assert.areEqual(1, found[0].PW_Time_Entries__r.size(), 'With the day\'s Time Entry');
    }

    @IsTest
    static void aCheckOutPastTheLimitIsCutAndLeftForACoordinator() {
        Contact ana = PW_TestDataFactory.contact().put('LastName', 'Ruiz').insertOne();
        Decimal dailyLimit = PW_HoursRules.dailyLimit();
        entry(ana.Id, dailyLimit - 2, 'Approved');
        shiftHours(ana.Id, 3, 'Pending');
        PW_Assignment__c booking = [
            SELECT Id, PW_Contact__c, PW_Hours__c, PW_Hours_Status__c, PW_Shift__r.PW_Start__c
            FROM PW_Assignment__c
            WHERE PW_Contact__c = :ana.Id
            WITH SYSTEM_MODE
        ];
        User coordinator = staff();

        System.runAs(coordinator) {
            PW_HoursRules.HoursByDay byDay = PW_HoursRules.aroundBookings(
                new List<PW_Assignment__c>{ booking },
                AccessLevel.SYSTEM_MODE
            );
            byDay.recordCheckOut(booking, 5, 'Approved');
            Assert.areEqual(
                2,
                booking.PW_Hours__c,
                'Only the 2 hours left in the day; its own 3 are not counted twice'
            );
            Assert.areEqual('Pending', booking.PW_Hours_Status__c, 'Cut hours wait for a coordinator');

            byDay.takeBack(booking);
            byDay.recordCheckOut(booking, 1.5, 'Approved');
            Assert.areEqual(1.5, booking.PW_Hours__c, 'An undone check-out frees its hours');
            Assert.areEqual('Approved', booking.PW_Hours_Status__c, 'Hours that fit keep their status');
        }
    }

    @IsTest
    static void bookingsWithNoPersonReadNothingAndHoursAreNeverBelowZero() {
        System.runAs(staff()) {
            Datetime noon = Datetime.newInstance(SERVED_ON, Time.newInstance(12, 0, 0, 0));
            PW_Assignment__c walkUp = new PW_Assignment__c(PW_Shift__r = new PW_Shift__c(PW_Start__c = noon));
            Integer before = Limits.getQueries();

            PW_HoursRules.HoursByDay byDay = PW_HoursRules.aroundBookings(
                new List<PW_Assignment__c>{ walkUp },
                AccessLevel.SYSTEM_MODE
            );

            Assert.areEqual(before, Limits.getQueries(), 'Nothing to read');
            Assert.areEqual(3, byDay.hoursThatFit(null, SERVED_ON, 3), 'An empty day');
            Assert.areEqual(1.5, PW_HoursRules.hoursBetween(noon, noon.addMinutes(90)), 'An hour and a half');
            Assert.areEqual(0, PW_HoursRules.hoursBetween(noon, noon.addMinutes(-5)), 'Never below 0');
        }
    }

    private static PW_DateRangeDto servedOn() {
        PW_DateRangeDto days = new PW_DateRangeDto();
        days.startDate = SERVED_ON;
        days.endDate = SERVED_ON;
        return days;
    }

    private static User staff() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static void entry(Id contactId, Decimal hours, String status) {
        PW_TestDataFactoryScheduling.timeEntry()
            .withContact(contactId)
            .withDate(SERVED_ON)
            .withHours(hours)
            .withStatus(status)
            .insertOne();
    }

    private static void shiftHours(Id contactId, Decimal hours, String status) {
        Datetime startsAt = Datetime.newInstance(SERVED_ON, Time.newInstance(12, 0, 0, 0));
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
            .put('PW_Start__c', startsAt)
            .put('PW_End__c', startsAt.addHours(6))
            .insertOne();
        PW_TestDataFactoryScheduling.assignment()
            .withShift(shift.Id)
            .put('PW_Contact__c', contactId)
            .withStatus('Completed')
            .put('PW_Hours__c', hours)
            .put('PW_Hours_Status__c', status)
            .insertOne();
    }
}
