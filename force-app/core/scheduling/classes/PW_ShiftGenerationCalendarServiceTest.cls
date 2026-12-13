/**
 * Tests the Calendar part of the ShiftGeneration service against the SHF-003 scenarios in
 * score/acceptance/shf.feature. Every record comes from PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationCalendarService')
private class PW_ShiftGenerationCalendarServiceTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static Datetime tomorrowAt(Integer hour) {
        return Datetime.newInstance(Date.today().addDays(1), Time.newInstance(hour, 0, 0, 0));
    }

    private static PW_Role__c sorterRole() {
        PW_Program__c program = PW_TestDataFactoryPrograms.program().put('Name', 'Food Rescue').insertOne();
        return PW_TestDataFactoryPrograms.role().withProgram(program.Id).put('Name', 'Sorter').insertOne();
    }

    private static PW_ShiftDraftDto draftFor(Id roleId, Datetime startsAt, Datetime endsAt) {
        PW_ShiftDraftDto draft = new PW_ShiftDraftDto();
        draft.roleId = roleId;
        draft.startsAt = startsAt;
        draft.endsAt = endsAt;
        draft.capacity = 5;
        return draft;
    }

    private static PW_ShiftDraftDto draftNeeding(Id roleId, Integer capacity) {
        PW_ShiftDraftDto draft = draftFor(roleId, tomorrowAt(9), tomorrowAt(12));
        draft.capacity = capacity;
        return draft;
    }

    private static PW_CalendarQueryDto calendarQuery(Date startDate, Date endDate) {
        PW_CalendarQueryDto query = new PW_CalendarQueryDto();
        query.range = new PW_DateRangeDto();
        query.range.startDate = startDate;
        query.range.endDate = endDate;
        return query;
    }

    private static PW_IShiftGenerationCalendarService service() {
        return PW_ShiftGenerationServices.calendar();
    }

    @IsTest
    static void makeOneShiftByHand() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Role__c role = sorterRole();
            PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().put('Name', 'Main Warehouse').insertOne();
            Contact ben = PW_TestDataFactory.contact().put('FirstName', 'Ben').put('LastName', 'Cole').insertOne();
            PW_ShiftDraftDto draft = draftFor(role.Id, tomorrowAt(9), tomorrowAt(12));
            draft.locationId = warehouse.Id;
            draft.visibility = 'Volunteers Only';
            draft.leadContactId = ben.Id;

            Test.startTest();
            PW_ShiftViewDto view = service().createShift(draft);
            Test.stopTest();

            PW_Shift__c saved = [
                SELECT
                    PW_Role__c,
                    PW_Start__c,
                    PW_End__c,
                    PW_Capacity__c,
                    PW_Status__c,
                    PW_Visibility__c,
                    PW_Lead_Contact__c,
                    PW_Location__c
                FROM PW_Shift__c
                WHERE Id = :view.shiftId
                WITH USER_MODE
            ];
            Assert.areEqual(role.Id, saved.PW_Role__c, 'The shift is on the role');
            Assert.areEqual(tomorrowAt(9), saved.PW_Start__c, 'The shift starts at 9:00');
            Assert.areEqual(tomorrowAt(12), saved.PW_End__c, 'The shift ends at 12:00');
            Assert.areEqual(5, saved.PW_Capacity__c, 'People Needed is 5');
            Assert.areEqual('Open', saved.PW_Status__c, 'A new shift is Open');
            Assert.areEqual('Volunteers Only', saved.PW_Visibility__c, 'Who Can See It is kept');
            Assert.areEqual(ben.Id, saved.PW_Lead_Contact__c, 'Ben leads the shift');
            Assert.areEqual(warehouse.Id, saved.PW_Location__c, 'The shift is at the warehouse');
            Assert.areEqual('Sorter', view.roleName, 'The view names the role');
            Assert.areEqual('Food Rescue', view.programName, 'The view names the program');
            Assert.areEqual(0, view.filled, 'Nobody is booked yet');
            Assert.areEqual(5, view.openSpots, 'Every spot is open');
            Assert.areEqual('Main Warehouse', view.locationName, 'The view names the location');
            Assert.areEqual(warehouse.Id, view.locationId, 'The view carries the location');
            Assert.areEqual('Ben Cole', view.leadName, 'The view names the lead');
        }
    }

    @IsTest
    static void aShiftFromAPatternTakesThePatternLocation() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Location__c roleWarehouse = PW_TestDataFactoryPrograms.location().insertOne();
            PW_Location__c dock = PW_TestDataFactoryPrograms.location().put('Name', 'Back Dock').insertOne();
            PW_Role__c role = PW_TestDataFactoryPrograms.role().put('PW_Location__c', roleWarehouse.Id).insertOne();
            PW_Shift_Pattern__c pattern = PW_TestDataFactoryScheduling.shiftPattern()
                .put('PW_Role__c', role.Id)
                .put('PW_Location__c', dock.Id)
                .insertOne();
            Date day = Date.today().addDays(5);
            PW_TestDataFactoryScheduling.shift()
                .withRole(role.Id)
                .withStart(Datetime.newInstance(day, Time.newInstance(9, 0, 0, 0)))
                .withEnd(Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0)))
                .put('PW_Shift_Pattern__c', pattern.Id)
                .insertOne();
            PW_CalendarQueryDto atDock = calendarQuery(day, day);
            atDock.locationIds = new List<Id>{ dock.Id };

            List<PW_ShiftViewDto> views = service().listCalendar(atDock);

            Assert.areEqual(1, views.size(), 'The shift is found at its pattern\'s place');
            Assert.areEqual(dock.Id, views[0].locationId, 'The view carries the pattern location');
            Assert.areEqual('Back Dock', views[0].locationName, 'The view names the pattern location');
        }
    }

    @IsTest
    static void aShiftWithNoVisibilityFollowsItsRoleAndTakesTheRoleLocation() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().put('Name', 'Role Warehouse').insertOne();
            PW_Role__c role = PW_TestDataFactoryPrograms.role().put('PW_Location__c', warehouse.Id).insertOne();

            PW_ShiftViewDto view = service().createShift(draftNeeding(role.Id, 3));

            Assert.areEqual('Same as Role', view.visibility, 'Blank visibility follows the role');
            Assert.areEqual('Role Warehouse', view.locationName, 'A shift with no place shows the role location');
            Assert.areEqual(warehouse.Id, view.locationId, 'A shift with no place carries the role location');
            Assert.isNull(view.leadName, 'Nobody leads the shift');
        }
    }

    @IsTest
    static void createShiftIsRefusedWhenItEndsBeforeItStarts() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Role__c role = sorterRole();
            try {
                service().createShift(draftFor(role.Id, tomorrowAt(12), tomorrowAt(9)));
                Assert.fail('A shift that ends before it starts is refused');
            } catch (PW_Exception error) {
                Assert.areEqual(
                    'PW_Error_Shf_Ends_Before_Start',
                    error.getLabelKey(),
                    'The error says the shift ends before it starts'
                );
            }
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift__c WITH USER_MODE], 'No shift is saved');
        }
    }

    @IsTest
    static void createShiftIsRefusedWhenNobodyIsNeeded() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Role__c role = sorterRole();
            try {
                service().createShift(draftNeeding(role.Id, 0));
                Assert.fail('A shift that needs nobody is refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'The error asks for a fix');
            }
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift__c WITH USER_MODE], 'No shift is saved');
        }
    }

    @IsTest
    static void createShiftIsRefusedForBadInput() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Role__c role = sorterRole();
            List<PW_ShiftDraftDto> drafts = new List<PW_ShiftDraftDto>{
                null,
                draftFor(null, tomorrowAt(9), tomorrowAt(12)),
                draftFor(UserInfo.getUserId(), tomorrowAt(9), tomorrowAt(12)),
                draftFor(role.Id, null, tomorrowAt(12)),
                draftFor(role.Id, tomorrowAt(9), null),
                draftNeeding(role.Id, null)
            };
            PW_ShiftDraftDto badVisibility = draftFor(role.Id, tomorrowAt(9), tomorrowAt(12));
            badVisibility.visibility = 'Everyone';
            drafts.add(badVisibility);
            PW_ShiftDraftDto badEvent = draftFor(role.Id, tomorrowAt(9), tomorrowAt(12));
            badEvent.eventId = role.Id;
            drafts.add(badEvent);
            Integer refused = 0;
            for (PW_ShiftDraftDto draft : drafts) {
                try {
                    service().createShift(draft);
                } catch (PW_Exception.ValidationException error) {
                    refused++;
                }
            }
            Assert.areEqual(drafts.size(), refused, 'Every bad draft is refused');
        }
    }

    @IsTest
    static void createShiftChangesNothingForAUserWithoutAPortwoodPermissionSet() {
        PW_Role__c role = sorterRole();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            try {
                service().createShift(draftFor(role.Id, tomorrowAt(9), tomorrowAt(12)));
                Assert.fail('A user without Portwood access is refused');
            } catch (PW_Exception error) {
                Assert.isNotNull(error.getLabelKey(), 'The refusal carries a label');
            }
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift__c], 'No shift is saved');
    }

    @IsTest
    static void makeAShiftWith200ShiftsAlreadyOnTheRole() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Role__c role = sorterRole();
            PW_TestDataFactoryScheduling.shift().withRole(role.Id).insertMany(200);

            Test.startTest();
            service().createShift(draftFor(role.Id, tomorrowAt(9), tomorrowAt(12)));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.isTrue(queries <= 3, 'Within 3 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 1, 'Within 1 DML statement: ' + statements);
            Assert.isTrue(cpu <= 500, 'Within 500 ms of CPU: ' + cpu);
            Assert.areEqual(
                201,
                [SELECT COUNT() FROM PW_Shift__c WHERE PW_Role__c = :role.Id WITH USER_MODE],
                'The role has 201 shifts'
            );
        }
    }

    @IsTest
    static void shiftsForTheCalendarColoredByFillRate() {
        User runner = coordinator();
        System.runAs(runner) {
            Date monday = Date.today().toStartOfWeek().addDays(1);
            PW_Program__c food = PW_TestDataFactoryPrograms.program().put('Name', 'Food Rescue').insertOne();
            PW_Program__c garden = PW_TestDataFactoryPrograms.program().put('Name', 'Garden Days').insertOne();
            PW_Role__c sorter = PW_TestDataFactoryPrograms.role()
                .withProgram(food.Id)
                .put('Name', 'Sorter')
                .insertOne();
            PW_Role__c weeder = PW_TestDataFactoryPrograms.role()
                .withProgram(garden.Id)
                .put('Name', 'Weeder')
                .insertOne();
            PW_Shift__c satSort = shiftOn(sorter.Id, monday.addDays(5), 'Full');
            PW_Shift__c sunSort = shiftOn(sorter.Id, monday.addDays(6), 'Open');
            shiftOn(weeder.Id, monday.addDays(2), 'Open');
            shiftOn(sorter.Id, monday.addDays(40), 'Open');
            PW_TestDataFactoryScheduling.assignment().put('PW_Shift__c', satSort.Id).insertMany(6);
            PW_TestDataFactoryScheduling.assignment().put('PW_Shift__c', sunSort.Id).insertMany(2);
            PW_CalendarQueryDto query = calendarQuery(monday, monday.addDays(6));
            query.programIds = new List<Id>{ food.Id };

            List<PW_ShiftViewDto> views = service().listCalendar(query);

            Assert.areEqual(2, views.size(), 'Only this week\'s Food Rescue shifts');
            Assert.areEqual(satSort.Id, views[0].shiftId, 'Saturday comes first');
            Assert.areEqual(6, views[0].filled, 'Saturday is filled');
            Assert.areEqual(0, views[0].openSpots, 'Saturday has no spots');
            Assert.areEqual('Full', views[0].status, 'Saturday is Full');
            Assert.areEqual(sunSort.Id, views[1].shiftId, 'Sunday comes next');
            Assert.areEqual(2, views[1].filled, 'Sunday has two people');
            Assert.areEqual(4, views[1].openSpots, 'Sunday has four spots');
        }
    }

    @IsTest
    static void theCalendarFiltersByLocationAndChapter() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Chapter__c chapter = PW_TestDataFactoryPrograms.chapter().insertOne();
            PW_Program__c inChapter = PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', chapter.Id).insertOne();
            PW_Program__c elsewhere = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Location__c north = PW_TestDataFactoryPrograms.location().insertOne();
            PW_Role__c northRole = PW_TestDataFactoryPrograms.role()
                .withProgram(inChapter.Id)
                .put('PW_Location__c', north.Id)
                .insertOne();
            PW_Role__c otherRole = PW_TestDataFactoryPrograms.role().withProgram(elsewhere.Id).insertOne();
            Date day = Date.today().addDays(3);
            PW_Shift__c atRolePlace = shiftOn(northRole.Id, day, 'Open');
            PW_Shift__c atShiftPlace = PW_TestDataFactoryScheduling.shift()
                .withRole(otherRole.Id)
                .put('PW_Location__c', north.Id)
                .withStart(Datetime.newInstance(day, Time.newInstance(9, 0, 0, 0)))
                .withEnd(Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0)))
                .insertOne();
            shiftOn(otherRole.Id, day, 'Open');

            PW_CalendarQueryDto byLocation = calendarQuery(day, day);
            byLocation.locationIds = new List<Id>{ north.Id, null };
            PW_CalendarQueryDto byChapter = calendarQuery(day, day);
            byChapter.chapterId = chapter.Id;

            Set<Id> located = new Set<Id>();
            for (PW_ShiftViewDto view : service().listCalendar(byLocation)) {
                located.add(view.shiftId);
            }
            List<PW_ShiftViewDto> chapterViews = service().listCalendar(byChapter);

            Assert.areEqual(
                new Set<Id>{ atRolePlace.Id, atShiftPlace.Id },
                located,
                'Shifts at the place, directly or through the role'
            );
            Assert.areEqual(1, chapterViews.size(), 'Only the chapter\'s shift');
            Assert.areEqual(atRolePlace.Id, chapterViews[0].shiftId, 'The chapter\'s shift');
        }
    }

    @IsTest
    static void theCalendarIsRefusedWhenTheRangeEndsBeforeItStarts() {
        User runner = coordinator();
        System.runAs(runner) {
            Date nextMonday = Date.today().toStartOfWeek().addDays(8);
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(calendarQuery(nextMonday, nextMonday.addDays(-14))),
                'A backwards range is refused'
            );
        }
    }

    @IsTest
    static void theCalendarIsRefusedForMoreThan92DaysOrNoRange() {
        User runner = coordinator();
        System.runAs(runner) {
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(calendarQuery(Date.today(), Date.today().addDays(92))),
                '93 days is too long'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(calendarQuery(Date.today(), null)),
                'A range needs an end'
            );
            Assert.areEqual('PW_Error_Validation', refusalOf(new PW_CalendarQueryDto()), 'A query needs a range');
            Assert.areEqual('PW_Error_Validation', refusalOf(null), 'A query is needed');
            Assert.areEqual(
                0,
                service().listCalendar(calendarQuery(Date.today(), Date.today().addDays(91))).size(),
                'Exactly 92 days is allowed'
            );
        }
    }

    private static String refusalOf(PW_CalendarQueryDto query) {
        try {
            service().listCalendar(query);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void aMonthWith200ShiftsLoadsInsideTheBudget() {
        User runner = coordinator();
        System.runAs(runner) {
            Date first = Date.today().toStartOfMonth();
            List<PW_Role__c> roles = new List<PW_Role__c>();
            for (PW_Program__c program : PW_TestDataFactoryPrograms.program().insertMany(4)) {
                roles.add(PW_TestDataFactoryPrograms.role().withProgram(program.Id).insertOne());
            }
            List<PW_Shift__c> shifts = new List<PW_Shift__c>();
            for (PW_Role__c role : roles) {
                shifts.addAll(
                    PW_TestDataFactoryScheduling.shift()
                        .withRole(role.Id)
                        .withStart(Datetime.newInstance(first.addDays(1), Time.newInstance(9, 0, 0, 0)))
                        .withEnd(Datetime.newInstance(first.addDays(1), Time.newInstance(12, 0, 0, 0)))
                        .insertMany(50)
                );
            }
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (PW_Shift__c shift : shifts) {
                rows.add(new Map<SObjectField, Object>{ PW_Assignment__c.PW_Shift__c => shift.Id });
            }
            PW_TestDataFactoryScheduling.assignment().insertRows(rows);

            Test.startTest();
            List<PW_ShiftViewDto> views = service().listCalendar(calendarQuery(first, first.addMonths(1).addDays(-1)));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Integer rowCount = Limits.getQueryRows();
            Test.stopTest();

            Assert.areEqual(200, views.size(), 'Every shift this month');
            Assert.areEqual(1, views[0].filled, 'Each shift has one person');
            Assert.isTrue(queries <= 2, 'Within 2 SOQL queries: ' + queries);
            Assert.areEqual(0, statements, 'No DML');
            Assert.isTrue(cpu <= 1500, 'Within 1500 ms of CPU: ' + cpu);
            Assert.isTrue(rowCount <= 5000, 'Within 5000 rows: ' + rowCount);
        }
    }

    @IsTest
    static void aShiftTheDatabaseRefusesIsRefusedInPlainWords() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Role__c role = sorterRole();
            try {
                service().createShift(draftNeeding(role.Id, 1000000));
                Assert.fail('A number too big to save is refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'The error asks for a fix');
            }
        }
    }

    private static PW_Shift__c shiftOn(Id roleId, Date day, String status) {
        return PW_TestDataFactoryScheduling.shift()
            .withRole(roleId)
            .withCapacity(6)
            .withStatus(status)
            .withStart(Datetime.newInstance(day, Time.newInstance(9, 0, 0, 0)))
            .withEnd(Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0)))
            .insertOne();
    }
}
