/**
 * Tests the staff operations of the Entry part of the Hours service against the HRS-002 scenarios
 * in score/acceptance/hrs.feature: log hours, totals for people, and the rollup. Every record comes
 * from PW_TestDataFactory.
 */
@IsTest(
    testFor='ApexClass:PW_HoursEntryService, ApexClass:PW_HoursEntryStaff, ApexClass:PW_HoursEntryLines, ApexClass:PW_HoursEntryTotals, ApexClass:PW_HoursEntryViews'
)
private class PW_HoursEntryServiceTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_IHoursEntryService service() {
        return PW_HoursServices.entry();
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactory.contact().put('FirstName', 'Test').put('LastName', lastName).insertOne();
    }

    private static PW_TimeEntryInputDto entryOf(Date day, Decimal hours, String description) {
        PW_TimeEntryInputDto entry = new PW_TimeEntryInputDto();
        entry.entryDate = day;
        entry.hours = hours;
        entry.description = description;
        return entry;
    }

    private static PW_LogHoursRequestDto requestFor(List<Id> contactIds, PW_TimeEntryInputDto entry) {
        PW_LogHoursRequestDto request = new PW_LogHoursRequestDto();
        request.contactIds = contactIds;
        request.entries = new List<PW_TimeEntryInputDto>{ entry };
        return request;
    }

    private static String refusalOf(PW_LogHoursRequestDto request) {
        try {
            service().logHours(request);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static Date yesterday() {
        return Date.today().addDays(-1);
    }

    private static PW_Shift__c pastShift(Date day) {
        return PW_TestDataFactoryScheduling.shift()
            .withCapacity(500)
            .withStart(Datetime.newInstance(day, Time.newInstance(9, 0, 0, 0)))
            .withEnd(Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0)))
            .insertOne();
    }

    private static Map<SObjectField, Object> served(Id shiftId, Id contactId, Decimal hours) {
        return new Map<SObjectField, Object>{
            PW_Assignment__c.PW_Shift__c => shiftId,
            PW_Assignment__c.PW_Contact__c => contactId,
            PW_Assignment__c.PW_Status__c => 'Completed',
            PW_Assignment__c.PW_Hours__c => hours,
            PW_Assignment__c.PW_Hours_Status__c => 'Approved'
        };
    }

    private static Map<SObjectField, Object> approvedEntry(Id contactId, Date day, Decimal hours) {
        return new Map<SObjectField, Object>{
            PW_Time_Entry__c.PW_Contact__c => contactId,
            PW_Time_Entry__c.PW_Date__c => day,
            PW_Time_Entry__c.PW_Hours__c => hours,
            PW_Time_Entry__c.PW_Status__c => 'Approved'
        };
    }

    @IsTest
    static void staffLogHoursForOnePerson() {
        User runner = coordinator();
        System.runAs(runner) {
            Contact ana = person('Ruiz');
            PW_TestDataFactoryScheduling.timeEntry()
                .insertRows(
                    new List<Map<SObjectField, Object>>{ approvedEntry(ana.Id, Date.today().addDays(-30), 10) }
                );
            PW_Program__c pantry = PW_TestDataFactoryPrograms.program()
                .put('Name', 'Food Pantry')
                .put('PW_Hours_Approval_Mode__c', 'Coordinator')
                .insertOne();
            PW_TimeEntryInputDto entry = entryOf(yesterday(), 2.5, 'Sorted donations at the back dock');
            entry.programId = pantry.Id;
            PW_IHoursEntryService hours = service();

            Test.startTest();
            List<PW_TimeEntryViewDto> lines = hours.logHours(requestFor(new List<Id>{ ana.Id }, entry));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            PW_Time_Entry__c saved = [
                SELECT
                    PW_Date__c,
                    PW_Hours__c,
                    PW_Program__c,
                    PW_Description__c,
                    PW_Status__c,
                    PW_Approved_By__c,
                    PW_Approved_On__c
                FROM PW_Time_Entry__c
                WHERE Id = :lines[0].recordId
                WITH USER_MODE
            ];
            Assert.areEqual(yesterday(), saved.PW_Date__c, 'Dated yesterday');
            Assert.areEqual(2.5, saved.PW_Hours__c, '2.50 hours');
            Assert.areEqual(pantry.Id, saved.PW_Program__c, 'In Food Pantry');
            Assert.areEqual('Sorted donations at the back dock', saved.PW_Description__c, 'What Was Done is saved');
            Assert.areEqual('Approved', saved.PW_Status__c, 'Staff-logged hours are Approved');
            Assert.areEqual(runner.Id, saved.PW_Approved_By__c, 'Approved By the coordinator');
            Assert.areEqual(Date.today(), saved.PW_Approved_On__c.date(), 'Approved On today');
            Assert.areEqual(
                12.5,
                [SELECT PW_Lifetime_Hours__c FROM Contact WHERE Id = :ana.Id WITH USER_MODE].PW_Lifetime_Hours__c,
                'Lifetime Hours is 12.50'
            );
            Assert.areEqual('TimeEntry', lines[0].source, 'The line is a Time Entry');
            Assert.areEqual('Approved', lines[0].status, 'The line is Approved');
            Assert.areEqual('Food Pantry', lines[0].programName, 'The line names the program');
            Assert.isTrue(queries <= 8, 'Within 8 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 2, 'Within 2 DML statements: ' + statements);
        }
    }

    @IsTest
    static void logHoursForAPersonOnTheirPlacement() {
        User runner = coordinator();
        System.runAs(runner) {
            Contact ana = person('Ruiz');
            PW_Program__c mentoring = PW_TestDataFactoryPrograms.program().put('Name', 'Youth Mentoring').insertOne();
            PW_Role__c mentor = PW_TestDataFactoryPrograms.role().withProgram(mentoring.Id).insertOne();
            PW_Placement__c placement = PW_TestDataFactoryScheduling.placement()
                .withContact(ana.Id)
                .withRole(mentor.Id)
                .insertOne();
            PW_TimeEntryInputDto entry = entryOf(yesterday(), 2, 'Weekly mentoring');
            entry.placementId = placement.Id;

            List<PW_TimeEntryViewDto> lines = service().logHours(requestFor(new List<Id>{ ana.Id }, entry));

            PW_Time_Entry__c saved = [SELECT PW_Placement__c, PW_Program__c FROM PW_Time_Entry__c WITH USER_MODE];
            Assert.areEqual(placement.Id, saved.PW_Placement__c, 'The entry is on the placement');
            Assert.areEqual(mentoring.Id, saved.PW_Program__c, 'The program comes from the placement');
            Assert.areEqual('Youth Mentoring', lines[0].programName, 'The line names the program');
            Assert.areEqual('Test Ruiz', lines[0].contactName, 'The line names the person');
        }
    }

    @IsTest
    static void logHoursIsRefusedWhenMoreThanFitInOneDay() {
        User runner = coordinator();
        System.runAs(runner) {
            Contact ana = person('Ruiz');
            PW_TestDataFactoryScheduling.timeEntry()
                .insertRows(new List<Map<SObjectField, Object>>{ approvedEntry(ana.Id, yesterday().addDays(-1), 10) });
            Decimal dailyLimit = PW_HoursEntryTotals.dailyLimit();

            Assert.areEqual(
                'PW_Error_Hrs_Hours_Too_High',
                refusalOf(requestFor(new List<Id>{ ana.Id }, entryOf(yesterday(), dailyLimit + 1, 'Too long'))),
                'More than the daily limit is refused'
            );
            Assert.areEqual(
                'PW_Error_Hrs_Hours_Too_High',
                refusalOf(
                    requestFor(new List<Id>{ ana.Id }, entryOf(yesterday().addDays(-1), dailyLimit - 9, 'On top'))
                ),
                'Hours on top of a full day are refused'
            );
            Assert.areEqual(1, [SELECT COUNT() FROM PW_Time_Entry__c WITH USER_MODE], 'No Time Entry is created');
        }
    }

    @IsTest
    static void logHoursIsRefusedForBadInput() {
        User runner = coordinator();
        System.runAs(runner) {
            Contact ana = person('Ruiz');
            Contact ben = person('Cole');
            List<Id> anaOnly = new List<Id>{ ana.Id };
            PW_TimeEntryInputDto bensPlacement = entryOf(yesterday(), 2, 'Mentoring');
            bensPlacement.placementId = PW_TestDataFactoryScheduling.placement().withContact(ben.Id).insertOne().Id;
            PW_TimeEntryInputDto badProgram = entryOf(yesterday(), 2, 'Mentoring');
            badProgram.programId = ana.Id;
            List<Id> tooMany = new List<Id>();
            for (Integer index = 0; index < 201; index++) {
                tooMany.add(ana.Id);
            }

            Assert.areEqual('PW_Error_Validation', refusalOf(null), 'No request is refused');
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(requestFor(anaOnly, entryOf(Date.today().addDays(1), 2, 'Later'))),
                'A future date is refused'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(requestFor(anaOnly, entryOf(yesterday(), 0, 'Nothing'))),
                'Zero hours are refused'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(requestFor(anaOnly, entryOf(yesterday(), 2, ' '))),
                'A blank description is refused'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(requestFor(anaOnly, badProgram)),
                'A program that is not a program is refused'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(requestFor(anaOnly, bensPlacement)),
                'Another person\'s placement is refused'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(requestFor(new List<Id>{ runner.Id }, entryOf(yesterday(), 2, 'Who'))),
                'A person who is not a Contact is refused'
            );
            Assert.areEqual(
                'PW_Error_Too_Many',
                refusalOf(requestFor(tooMany, entryOf(yesterday(), 2, 'Many'))),
                'More than 200 entries are refused'
            );
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Time_Entry__c WITH USER_MODE], 'No Time Entry is created');
        }
    }

    @IsTest
    static void loggingHoursChangesNothingForAUserWithoutAPortwoodPermissionSet() {
        Contact ana = person('Ruiz');
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        String refusal;
        System.runAs(outsider) {
            refusal = refusalOf(requestFor(new List<Id>{ ana.Id }, entryOf(yesterday(), 2, 'Sorting')));
            Assert.areEqual('PW_Error_Not_Authorized', refusal, 'The outsider is refused');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Time_Entry__c WITH SYSTEM_MODE], 'No Time Entry is created');
    }

    @IsTest
    static void totalsForPeopleInTheOrderAsked() {
        User runner = coordinator();
        System.runAs(runner) {
            Contact ana = PW_TestDataFactory.contact()
                .put('LastName', 'Ruiz')
                .put('PW_Hours_This_Year__c', 12)
                .put('PW_Lifetime_Hours__c', 40)
                .put('PW_First_Service_Date__c', Date.today().addYears(-2))
                .insertOne();
            Contact ben = person('Cole');

            List<PW_HoursTotalsDto> totals = service().getHoursTotals(new List<Id>{ ben.Id, ana.Id }, null);

            Assert.areEqual(2, totals.size(), 'Two entries');
            Assert.areEqual(ben.Id, totals[0].contactId, 'Ben comes first, as asked');
            Assert.areEqual(0, totals[0].lifetimeHours, 'Ben has no hours');
            Assert.areEqual(0, totals[0].valueOfTime, 'Ben\'s time has no value yet');
            Assert.isNull(totals[0].firstServedOn, 'Ben has not served');
            Assert.areEqual(12, totals[1].hoursThisYear, 'Ana has 12 hours this year');
            Assert.areEqual(40, totals[1].lifetimeHours, 'Ana has 40 hours');
            Assert.areEqual(
                (40 * PW_HoursEntryTotals.hourValue()).setScale(2),
                totals[1].valueOfTime,
                'Ana\'s 40 hours have a value'
            );
            Assert.isTrue(service().getHoursTotals(null, null).isEmpty(), 'No people, no totals');
        }
    }

    @IsTest
    static void totalsFor200PeopleInOneCallAndNoMore() {
        User runner = coordinator();
        System.runAs(runner) {
            List<Id> contactIds = new List<Id>(new Map<Id, Contact>(PW_TestDataFactory.createContacts(201)).keySet());
            List<Id> first200 = new List<Id>();
            for (Integer index = 0; index < 200; index++) {
                first200.add(contactIds[index]);
            }
            PW_IHoursEntryService hours = service();

            Test.startTest();
            List<PW_HoursTotalsDto> totals = hours.getHoursTotals(first200, null);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, totals.size(), '200 entries');
            Assert.isTrue(queries <= 2, 'Within 2 SOQL queries: ' + queries);
            Assert.areEqual(0, statements, 'No DML');
            Assert.isTrue(cpu <= 500, 'Within 500 ms of CPU: ' + cpu);
            try {
                hours.getHoursTotals(contactIds, null);
                Assert.fail('Totals for 201 people are refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'Totals for 201 people are refused');
            }
        }
    }

    @IsTest
    static void rollHoursUpToEachPerson() {
        User runner = coordinator();
        System.runAs(runner) {
            Contact ana = person('Ruiz');
            Date thisYear = Date.newInstance(Date.today().year(), 1, 1);
            Date lastYear = Date.newInstance(Date.today().year() - 1, 6, 1);
            PW_Shift__c january = pastShift(thisYear);
            PW_TestDataFactoryScheduling.assignment()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        served(january.Id, ana.Id, 3),
                        served(pastShift(lastYear).Id, ana.Id, 4),
                        new Map<SObjectField, Object>{
                            PW_Assignment__c.PW_Shift__c => pastShift(thisYear).Id,
                            PW_Assignment__c.PW_Contact__c => ana.Id,
                            PW_Assignment__c.PW_Status__c => 'No Show'
                        }
                    }
                );
            PW_TestDataFactoryScheduling.timeEntry()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        approvedEntry(ana.Id, thisYear, 2),
                        new Map<SObjectField, Object>{
                            PW_Time_Entry__c.PW_Contact__c => ana.Id,
                            PW_Time_Entry__c.PW_Date__c => thisYear,
                            PW_Time_Entry__c.PW_Hours__c => 6,
                            PW_Time_Entry__c.PW_Status__c => 'Pending'
                        }
                    }
                );

            Integer updated = service().recalculateTotals(new List<Id>{ ana.Id });

            Contact saved = [
                SELECT
                    PW_Lifetime_Hours__c,
                    PW_Hours_This_Year__c,
                    PW_Shifts_Completed__c,
                    PW_No_Show_Count__c,
                    PW_First_Service_Date__c,
                    PW_Last_Shift_Date__c
                FROM Contact
                WHERE Id = :ana.Id
                WITH USER_MODE
            ];
            Assert.areEqual(1, updated, 'One person updated');
            Assert.areEqual(9, saved.PW_Lifetime_Hours__c, 'Lifetime Hours is 9.00; the Pending 6.00 is not counted');
            Assert.areEqual(5, saved.PW_Hours_This_Year__c, 'Hours This Year is 5.00');
            Assert.areEqual(2, saved.PW_Shifts_Completed__c, 'Two shifts completed');
            Assert.areEqual(1, saved.PW_No_Show_Count__c, 'One no-show');
            Assert.areEqual(lastYear, saved.PW_First_Service_Date__c, 'First served last year');
            Assert.areEqual(thisYear, saved.PW_Last_Shift_Date__c, 'Last served this year');
            Assert.areEqual(0, service().recalculateTotals(new List<Id>{ ana.Id }), 'Nothing changes a second time');
            Assert.areEqual(0, service().recalculateTotals(null), 'No people, no updates');
        }
    }

    @IsTest
    static void rollUpHoursFor200PeopleInOneCall() {
        User runner = coordinator();
        System.runAs(runner) {
            List<Contact> people = PW_TestDataFactory.createContacts(200);
            List<PW_Shift__c> shifts = new List<PW_Shift__c>{
                pastShift(Date.today().addDays(-3)),
                pastShift(Date.today().addDays(-4)),
                pastShift(Date.today().addDays(-5))
            };
            List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
            List<Map<SObjectField, Object>> entries = new List<Map<SObjectField, Object>>();
            for (Contact each : people) {
                for (PW_Shift__c shift : shifts) {
                    bookings.add(served(shift.Id, each.Id, 2));
                }
                entries.add(approvedEntry(each.Id, Date.today().addDays(-6), 1.5));
                entries.add(approvedEntry(each.Id, Date.today().addDays(-7), 1.5));
            }
            PW_TestDataFactoryScheduling.assignment().insertRows(bookings);
            PW_TestDataFactoryScheduling.timeEntry().insertRows(entries);
            List<Id> contactIds = new List<Id>(new Map<Id, Contact>(people).keySet());
            PW_IHoursEntryService hours = service();

            Test.startTest();
            Integer updated = hours.recalculateTotals(contactIds);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, updated, '200 people updated');
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM Contact WHERE PW_Lifetime_Hours__c = 9 WITH USER_MODE],
                'Each has 9 approved hours'
            );
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 1, 'Within 1 DML statement: ' + statements);
            Assert.isTrue(cpu <= 5000, 'Within 5000 ms of CPU: ' + cpu);
            contactIds.add(people[0].Id);
            try {
                hours.recalculateTotals(contactIds);
                Assert.fail('More than 200 people are refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'More than 200 people are refused');
            }
        }
    }
}
