/**
 * Tests the portal operations of the Entry part of the Hours service, which read and write through
 * PW_HoursEntrySystem, against the HRS-002 scenarios in score/acceptance/hrs.feature. They run as a
 * user with no Portwood access, as the site guest user does. Every record comes from
 * PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_HoursEntrySystem, ApexClass:PW_HoursEntryPortal, ApexClass:PW_HoursEntryService')
private class PW_HoursEntrySystemTest {
    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_IHoursEntryService service() {
        return PW_HoursServices.entry();
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactory.contact().put('FirstName', 'Test').put('LastName', lastName).insertOne();
    }

    private static PW_TimeEntryInputDto entryOf(Id programId, Decimal hours) {
        PW_TimeEntryInputDto entry = new PW_TimeEntryInputDto();
        entry.programId = programId;
        entry.entryDate = Date.today().addDays(-1);
        entry.hours = hours;
        entry.description = 'Phone mentoring call';
        return entry;
    }

    private static String refusalOf(PW_Identity identity, PW_TimeEntryInputDto entry) {
        try {
            service().submitTimeEntry(identity, entry);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_DateRangeDto lastDays(Integer days) {
        PW_DateRangeDto range = new PW_DateRangeDto();
        range.startDate = Date.today().addDays(-days);
        range.endDate = Date.today();
        return range;
    }

    private static Map<SObjectField, Object> entryRow(Id contactId, Integer daysAgo, String status) {
        return new Map<SObjectField, Object>{
            PW_Time_Entry__c.PW_Contact__c => contactId,
            PW_Time_Entry__c.PW_Date__c => Date.today().addDays(-daysAgo),
            PW_Time_Entry__c.PW_Hours__c => daysAgo == 5 ? 2 : 1,
            PW_Time_Entry__c.PW_Status__c => status
        };
    }

    @IsTest
    static void theSignedInPersonSubmitsOffSiteHoursForApproval() {
        System.runAs(guestLike()) {
            Contact ana = person('Ruiz');
            PW_Program__c mentoring = PW_TestDataFactoryPrograms.program()
                .put('Name', 'Youth Mentoring')
                .put('PW_Hours_Approval_Mode__c', 'Coordinator')
                .insertOne();
            PW_IHoursEntryService hours = service();
            PW_Identity me = signedIn(ana.Id);

            Test.startTest();
            PW_TimeEntryViewDto line = hours.submitTimeEntry(me, entryOf(mentoring.Id, 2));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            PW_Time_Entry__c saved = [
                SELECT PW_Contact__c, PW_Hours__c, PW_Date__c, PW_Program__c, PW_Status__c, PW_Is_Remote__c
                FROM PW_Time_Entry__c
                WHERE Id = :line.recordId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(ana.Id, saved.PW_Contact__c, 'The entry is Ana\'s');
            Assert.areEqual(2, saved.PW_Hours__c, '2.00 hours');
            Assert.areEqual(mentoring.Id, saved.PW_Program__c, 'In Youth Mentoring');
            Assert.areEqual('Pending', saved.PW_Status__c, 'The entry waits for approval');
            Assert.isTrue(saved.PW_Is_Remote__c, 'Off-site hours are remote');
            Assert.areEqual('TimeEntry', line.source, 'The answer is a Time Entry');
            Assert.areEqual('Pending', line.status, 'The answer is Pending');
            Assert.areEqual(ana.Id, line.contactId, 'The answer is Ana\'s');
            Assert.isNull(
                [SELECT PW_Lifetime_Hours__c FROM Contact WHERE Id = :ana.Id WITH SYSTEM_MODE].PW_Lifetime_Hours__c,
                'Lifetime Hours do not change yet'
            );
            Assert.isTrue(queries <= 3, 'Within 3 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 1, 'Within 1 DML statement: ' + statements);
        }
    }

    @IsTest
    static void hoursOnAnAutomaticProgramOrTheirOwnPlacementAreSaved() {
        System.runAs(guestLike()) {
            Contact ana = person('Ruiz');
            PW_Program__c automatic = PW_TestDataFactoryPrograms.program()
                .put('PW_Hours_Approval_Mode__c', 'Automatic')
                .insertOne();
            PW_Role__c mentor = PW_TestDataFactoryPrograms.role().withProgram(automatic.Id).insertOne();
            PW_Placement__c mine = PW_TestDataFactoryScheduling.placement()
                .withContact(ana.Id)
                .withRole(mentor.Id)
                .insertOne();
            PW_TimeEntryInputDto onPlacement = entryOf(null, 1);
            onPlacement.placementId = mine.Id;

            PW_TimeEntryViewDto approved = service().submitTimeEntry(signedIn(ana.Id), entryOf(automatic.Id, 2));
            PW_TimeEntryViewDto placed = service().submitTimeEntry(signedIn(ana.Id), onPlacement);
            PW_TimeEntryViewDto loose = service().submitTimeEntry(signedIn(ana.Id), entryOf(null, 1));

            Assert.areEqual('Approved', approved.status, 'An Automatic program approves the hours at once');
            Assert.areEqual(
                automatic.Id,
                [SELECT PW_Program__c FROM PW_Time_Entry__c WHERE Id = :placed.recordId WITH SYSTEM_MODE].PW_Program__c,
                'The program comes from the placement'
            );
            Assert.isNull(loose.programName, 'Hours need not name a program');
            Assert.areEqual(
                PW_HoursEntryTotals.approvalMode() == 'Automatic' ? 'Approved' : 'Pending',
                loose.status,
                'With no program, the org decides'
            );
        }
    }

    @IsTest
    static void submittingHoursIsRefusedOnAnotherPersonsPlacementOrPastTheDailyLimit() {
        System.runAs(guestLike()) {
            Contact ana = person('Ruiz');
            Contact ben = person('Cole');
            PW_TimeEntryInputDto bensPlacement = entryOf(null, 2);
            bensPlacement.placementId = PW_TestDataFactoryScheduling.placement().withContact(ben.Id).insertOne().Id;
            PW_TimeEntryInputDto missingProgram = entryOf(PW_TestDataFactoryPrograms.program().insertOne().Id, 2);
            Database.delete(missingProgram.programId, true, AccessLevel.SYSTEM_MODE);

            Assert.areEqual(
                'PW_Error_Not_Authorized',
                refusalOf(signedIn(ana.Id), bensPlacement),
                'Ben\'s placement is refused'
            );
            Assert.areEqual(
                'PW_Error_Hrs_Hours_Too_High',
                refusalOf(signedIn(ana.Id), entryOf(null, PW_HoursEntryTotals.dailyLimit() + 1)),
                'Too many hours are refused'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(signedIn(ana.Id), missingProgram),
                'A missing program is refused'
            );
            Assert.areEqual('PW_Error_Validation', refusalOf(signedIn(ana.Id), null), 'No entry is refused');
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Time_Entry__c WITH SYSTEM_MODE], 'No Time Entry is created');
        }
    }

    @IsTest
    static void hoursEntryRefusesASessionWithoutTheSelfScope() {
        System.runAs(guestLike()) {
            Contact ana = person('Ruiz');
            PW_Identity kiosk = new PW_Identity(ana.Id, PW_Identity.MODE_KIOSK, null);
            List<String> refusals = new List<String>{
                refusalOf(null, entryOf(null, 1)),
                refusalOf(kiosk, entryOf(null, 1))
            };
            try {
                service().listMyHours(kiosk, lastDays(30));
            } catch (PW_Exception error) {
                refusals.add(error.getLabelKey());
            }
            try {
                service().getMyHoursTotals(null);
            } catch (PW_Exception error) {
                refusals.add(error.getLabelKey());
            }

            Assert.areEqual(
                new List<String>{
                    'PW_Error_Not_Authorized',
                    'PW_Error_Not_Authorized',
                    'PW_Error_Not_Authorized',
                    'PW_Error_Not_Authorized'
                },
                refusals,
                'Every call is refused'
            );
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Time_Entry__c WITH SYSTEM_MODE], 'No Time Entry is created');
        }
    }

    @IsTest
    static void theSignedInPersonsHoursLinesNewestFirst() {
        System.runAs(guestLike()) {
            Contact ana = person('Ruiz');
            Contact ben = person('Cole');
            Date tenDaysAgo = Date.today().addDays(-10);
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .withStart(Datetime.newInstance(tenDaysAgo, Time.newInstance(9, 0, 0, 0)))
                .withEnd(Datetime.newInstance(tenDaysAgo, Time.newInstance(12, 0, 0, 0)))
                .insertOne();
            PW_TestDataFactoryScheduling.assignment()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Assignment__c.PW_Shift__c => shift.Id,
                            PW_Assignment__c.PW_Contact__c => ana.Id,
                            PW_Assignment__c.PW_Status__c => 'Completed',
                            PW_Assignment__c.PW_Hours__c => 3,
                            PW_Assignment__c.PW_Hours_Status__c => 'Approved'
                        }
                    }
                );
            PW_TestDataFactoryScheduling.timeEntry()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        entryRow(ana.Id, 5, 'Pending'),
                        entryRow(ana.Id, 3, 'Rejected'),
                        entryRow(ben.Id, 4, 'Approved')
                    }
                );

            List<PW_TimeEntryViewDto> lines = service().listMyHours(signedIn(ana.Id), lastDays(30));

            Assert.areEqual(3, lines.size(), 'Three lines, none of them Ben\'s');
            Assert.areEqual('Rejected', lines[0].status, 'The newest is the rejected entry');
            Assert.areEqual(1, lines[0].hours, 'It has 1.00 hour');
            Assert.areEqual('Pending', lines[1].status, 'Then the pending entry');
            Assert.areEqual(2, lines[1].hours, 'It has 2.00 hours');
            Assert.areEqual('Shift', lines[2].source, 'Then the shift');
            Assert.areEqual('Approved', lines[2].status, 'The shift hours are approved');
            Assert.areEqual(3, lines[2].hours, 'It has 3.00 hours');
            Assert.areEqual(tenDaysAgo, lines[2].workDate, 'Worked ten days ago');
        }
    }

    @IsTest
    static void myHoursWithAnEndBeforeTheStartIsRefused() {
        System.runAs(guestLike()) {
            Contact ana = person('Ruiz');
            PW_DateRangeDto backwards = new PW_DateRangeDto();
            backwards.startDate = Date.today();
            backwards.endDate = Date.today().addDays(-30);
            String refusal;

            try {
                service().listMyHours(signedIn(ana.Id), backwards);
            } catch (PW_Exception error) {
                refusal = error.getLabelKey();
            }

            Assert.areEqual('PW_Error_Validation', refusal, 'A backwards range is refused');
        }
    }

    @IsTest
    static void theSignedInPersonsTotalsAndTheValueOfTheirTime() {
        System.runAs(guestLike()) {
            Contact ana = PW_TestDataFactory.contact()
                .put('LastName', 'Ruiz')
                .put('PW_Hours_This_Year__c', 12)
                .put('PW_Lifetime_Hours__c', 40)
                .put('PW_Shifts_Completed__c', 9)
                .put('PW_No_Show_Count__c', 1)
                .put('PW_First_Service_Date__c', Date.today().addYears(-2))
                .put('PW_Last_Shift_Date__c', Date.today().addDays(-3))
                .insertOne();
            person('Cole');

            PW_HoursTotalsDto totals = service().getMyHoursTotals(signedIn(ana.Id));

            Assert.areEqual(ana.Id, totals.contactId, 'The totals are Ana\'s');
            Assert.areEqual(12, totals.hoursThisYear, '12 hours this year');
            Assert.areEqual(40, totals.lifetimeHours, '40 hours in all');
            Assert.areEqual(9, totals.shiftsCompleted, '9 shifts completed');
            Assert.areEqual(1, totals.noShows, '1 no-show');
            Assert.areEqual(
                (40 * PW_HoursEntryTotals.hourValue()).setScale(2),
                totals.valueOfTime,
                '40 hours times the value of an hour'
            );
            Assert.areEqual(Date.today().addYears(-2), totals.firstServedOn, 'First served two years ago');
            Assert.areEqual(Date.today().addDays(-3), totals.lastServedOn, 'Last served three days ago');
        }
    }
}
