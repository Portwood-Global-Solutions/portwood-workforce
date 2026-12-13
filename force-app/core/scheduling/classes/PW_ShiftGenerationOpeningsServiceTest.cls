/**
 * Tests for the Openings part of the ShiftGeneration service: SHF-007 in score/tasks/shf.yaml and
 * its scenarios in score/acceptance/shf.feature. The calls run as a user with no Portwood access,
 * the way the portal's guest user calls them.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationOpeningsService, ApexClass:PW_ShiftGenerationOpeningsSystem')
private class PW_ShiftGenerationOpeningsServiceTest {
    // The service, through the registry, as the portal resource reaches it.
    private static PW_IShiftGenerationOpeningsService service() {
        return PW_ShiftGenerationServices.openings();
    }

    // A user like the site guest: no Portwood object access and no sharing.
    private static User visitor() {
        return PW_TestDataFactory.user().insertOne();
    }

    private static PW_Program__c program(String name, String status, String visibility) {
        return PW_TestDataFactoryPrograms.program()
            .put('Name', name)
            .put('PW_Status__c', status)
            .put('PW_Visibility__c', visibility)
            .insertOne();
    }

    private static PW_Role__c role(Id programId, String name, String visibility) {
        return PW_TestDataFactoryPrograms.role()
            .withProgram(programId)
            .put('Name', name)
            .put('PW_Status__c', 'Active')
            .put('PW_Visibility__c', visibility)
            .insertOne();
    }

    // An Open shift for 6 people, three hours long.
    private static Map<SObjectField, Object> shiftRow(Id roleId, Datetime startsAt, String visibility) {
        return new Map<SObjectField, Object>{
            PW_Shift__c.PW_Role__c => roleId,
            PW_Shift__c.PW_Start__c => startsAt,
            PW_Shift__c.PW_End__c => startsAt.addHours(3),
            PW_Shift__c.PW_Status__c => 'Open',
            PW_Shift__c.PW_Capacity__c => 6,
            PW_Shift__c.PW_Visibility__c => visibility
        };
    }

    private static Map<SObjectField, Object> withStatus(Map<SObjectField, Object> row, String status) {
        row.put(PW_Shift__c.PW_Status__c, status);
        return row;
    }

    private static List<PW_Shift__c> insertShifts(List<Map<SObjectField, Object>> rows) {
        return (List<PW_Shift__c>) PW_TestDataFactoryScheduling.shift().insertRows(rows);
    }

    private static PW_Shift__c insertShift(Id roleId, Datetime startsAt, String visibility) {
        return insertShifts(new List<Map<SObjectField, Object>>{ shiftRow(roleId, startsAt, visibility) })[0];
    }

    private static PW_OpenShiftQueryDto query(Date startDate, Date endDate) {
        PW_OpenShiftQueryDto asked = new PW_OpenShiftQueryDto();
        asked.programIds = new List<Id>();
        asked.chapterIds = new List<Id>();
        if (startDate != null || endDate != null) {
            asked.range = new PW_DateRangeDto();
            asked.range.startDate = startDate;
            asked.range.endDate = endDate;
        }
        return asked;
    }

    // The label key a refused call answers with, or null when the call is not refused.
    private static String refusal(PW_OpenShiftQueryDto asked) {
        try {
            service().listOpenShifts(asked);
            return null;
        } catch (PW_Exception.ValidationException error) {
            return error.getLabelKey();
        }
    }

    // Fifty-one well-formed Ids of one object.
    private static List<Id> tooManyIds(SObjectType type) {
        String prefix = type.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
        List<Id> ids = new List<Id>();
        for (Integer index = 0; index < 51; index++) {
            ids.add(prefix + String.valueOf(index).leftPad(12, '0'));
        }
        return ids;
    }

    @IsTest
    static void listsOnlyOpenPublicFutureShiftsInActivePrograms() {
        PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().put('Name', 'Main Warehouse').insertOne();
        PW_Program__c rescue = program('Food Rescue', 'Active', 'Public');
        PW_Role__c sorter = PW_TestDataFactoryPrograms.role()
            .withProgram(rescue.Id)
            .put('Name', 'Sorter')
            .put('PW_Status__c', 'Active')
            .put('PW_Visibility__c', 'Public')
            .put('PW_Location__c', warehouse.Id)
            .insertOne();
        Datetime soon = Datetime.now().addDays(3);
        List<PW_Shift__c> shifts = insertShifts(
            new List<Map<SObjectField, Object>>{
                shiftRow(sorter.Id, soon, 'Same as Role'),
                shiftRow(sorter.Id, soon.addDays(1), 'Public'),
                withStatus(shiftRow(sorter.Id, soon.addHours(4), 'Public'), 'Full'),
                withStatus(shiftRow(sorter.Id, soon.addDays(2), 'Public'), 'Cancelled'),
                withStatus(shiftRow(sorter.Id, soon.addDays(2), 'Public'), 'Completed'),
                shiftRow(sorter.Id, Datetime.now().addDays(-1), 'Public'),
                shiftRow(sorter.Id, soon.addDays(3), 'Volunteers Only'),
                shiftRow(sorter.Id, soon.addDays(4), 'Invite Only')
            }
        );
        List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
        for (Contact person : PW_TestDataFactory.createContacts(2)) {
            bookings.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shifts[0].Id,
                    PW_Assignment__c.PW_Contact__c => person.Id,
                    PW_Assignment__c.PW_Status__c => 'Confirmed'
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(bookings);
        for (String status : new List<String>{ 'Draft', 'Paused', 'Closed' }) {
            PW_Program__c other = program(status + ' Program', status, 'Public');
            insertShift(role(other.Id, status + ' Role', 'Public').Id, soon, 'Public');
        }

        List<PW_OpenShiftViewDto> views;
        Integer queries;
        System.runAs(visitor()) {
            Test.startTest();
            views = service().listOpenShifts(query(null, null));
            queries = Limits.getQueries();
            Test.stopTest();
        }

        Assert.areEqual(2, views.size(), 'Only the two open, public, future shifts are listed');
        Assert.areEqual(shifts[0].Id, views[0].shiftId, 'Sat Sort comes first, soonest first');
        Assert.areEqual(shifts[1].Id, views[1].shiftId, 'Sun Sort comes second');
        PW_OpenShiftViewDto sat = views[0];
        Assert.areEqual('Sorter', sat.roleName, 'The role is named');
        Assert.areEqual('Food Rescue', sat.programName, 'The program is named');
        Assert.areEqual('Main Warehouse', sat.locationName, 'A shift with no place uses its role place');
        Assert.areEqual(4, sat.spotsLeft, 'Spots left is People Needed less Confirmed');
        Assert.areEqual(soon, sat.startsAt, 'The start is given');
        Assert.areEqual(soon.addHours(3), sat.endsAt, 'The end is given');
        Assert.isNull(sat.eventName, 'A shift with no event names none');
        Assert.isTrue(queries <= 2, 'The call stays within 2 SOQL queries');
    }

    @IsTest
    static void theAnswerNamesNoPersonAndNoLead() {
        PW_Program__c rescue = program('Food Rescue', 'Active', 'Public');
        PW_Role__c sorter = role(rescue.Id, 'Sorter', 'Public');
        Contact lead = PW_TestDataFactory.createContacts(1)[0];
        PW_Event__c drive = PW_TestDataFactoryEvents.event()
            .withProgram(rescue.Id)
            .put('Name', 'Food Drive')
            .insertOne();
        PW_Location__c dock = PW_TestDataFactoryPrograms.location().put('Name', 'Loading Dock').insertOne();
        Map<SObjectField, Object> row = shiftRow(sorter.Id, Datetime.now().addDays(2), 'Public');
        row.put(PW_Shift__c.PW_Lead_Contact__c, lead.Id);
        row.put(PW_Shift__c.PW_Event__c, drive.Id);
        row.put(PW_Shift__c.PW_Location__c, dock.Id);
        insertShifts(new List<Map<SObjectField, Object>>{ row });

        List<PW_OpenShiftViewDto> views;
        System.runAs(visitor()) {
            Test.startTest();
            views = service().listOpenShifts(null);
            Test.stopTest();
        }

        Assert.areEqual(1, views.size(), 'The shift is listed');
        Assert.areEqual('Food Drive', views[0].eventName, 'The event is named');
        Assert.areEqual('Loading Dock', views[0].locationName, 'The shift place wins over the role place');
        String answer = JSON.serialize(views);
        Assert.isFalse(answer.contains(lead.Id), 'The lead is never named');
        Map<String, Object> fields = (Map<String, Object>) ((List<Object>) JSON.deserializeUntyped(answer))[0];
        Assert.areEqual(
            new Set<String>{
                'shiftId',
                'roleName',
                'programName',
                'startsAt',
                'endsAt',
                'locationName',
                'eventName',
                'spotsLeft'
            },
            fields.keySet(),
            'Only the allow-listed fields are sent'
        );
    }

    @IsTest
    static void sameAsRoleFollowsTheRoleAndTheRoleFollowsTheProgram() {
        PW_Program__c rescue = program('Food Rescue', 'Active', 'Volunteers Only');
        PW_Shift__c sat = insertShift(
            role(rescue.Id, 'Sorter', 'Same as Program').Id,
            Datetime.now().addDays(4),
            'Same as Role'
        );
        PW_Program__c garden = program('Garden', 'Active', 'Public');
        insertShift(role(garden.Id, 'Weeder', 'Invite Only').Id, Datetime.now().addDays(4), 'Same as Role');
        PW_Program__c mentors = program('Mentors', 'Active', 'Invite Only');
        PW_Shift__c meet = insertShift(
            role(mentors.Id, 'Mentor', 'Public').Id,
            Datetime.now().addDays(5),
            'Same as Role'
        );
        User guest = visitor();

        List<PW_OpenShiftViewDto> before;
        List<PW_OpenShiftViewDto> after;
        Test.startTest();
        System.runAs(guest) {
            before = service().listOpenShifts(null);
        }
        rescue.PW_Visibility__c = 'Public';
        update as system rescue;
        System.runAs(guest) {
            after = service().listOpenShifts(null);
        }
        Test.stopTest();

        Assert.areEqual(1, before.size(), 'Only the Public role shows while its program is not Public');
        Assert.areEqual(meet.Id, before[0].shiftId, 'A Public role wins over its program');
        Assert.areEqual(2, after.size(), 'The shift follows its program once the program is Public');
        Assert.areEqual(sat.Id, after[0].shiftId, 'The Sorter shift is listed, soonest first');
    }

    @IsTest
    static void filtersByProgramChapterAndDates() {
        PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne();
        PW_Chapter__c south = PW_TestDataFactoryPrograms.chapter().put('Name', 'South').insertOne();
        PW_Program__c northPantry = program('North Pantry', 'Active', 'Public');
        PW_Program__c southPantry = program('South Pantry', 'Active', 'Public');
        northPantry.PW_Chapter__c = north.Id;
        southPantry.PW_Chapter__c = south.Id;
        update as system new List<PW_Program__c>{ northPantry, southPantry };
        Id northRole = role(northPantry.Id, 'North Packer', 'Public').Id;
        Id southRole = role(southPantry.Id, 'South Packer', 'Public').Id;
        List<PW_Shift__c> shifts = insertShifts(
            new List<Map<SObjectField, Object>>{
                shiftRow(northRole, Datetime.now().addDays(5), 'Public'),
                shiftRow(northRole, Datetime.now().addDays(35), 'Public'),
                shiftRow(southRole, Datetime.now().addDays(5), 'Public'),
                shiftRow(southRole, Datetime.now().addDays(35), 'Public'),
                shiftRow(southRole, Datetime.now().addDays(90), 'Public')
            }
        );
        PW_OpenShiftQueryDto byProgram = query(Date.today(), Date.today().addDays(14));
        byProgram.programIds.add(northPantry.Id);
        PW_OpenShiftQueryDto byChapter = query(null, null);
        byChapter.chapterIds.add(south.Id);
        byChapter.chapterIds.add(null);

        List<PW_OpenShiftViewDto> northTwoWeeks;
        List<PW_OpenShiftViewDto> southDefault;
        System.runAs(visitor()) {
            Test.startTest();
            northTwoWeeks = service().listOpenShifts(byProgram);
            southDefault = service().listOpenShifts(byChapter);
            Test.stopTest();
        }

        Assert.areEqual(1, northTwoWeeks.size(), 'One North Pantry shift falls in the next two weeks');
        Assert.areEqual(shifts[0].Id, northTwoWeeks[0].shiftId, 'It is the North Pantry shift next week');
        Assert.areEqual(2, southDefault.size(), 'A blank range lists the next 60 days of the chapter');
        Assert.areEqual(shifts[2].Id, southDefault[0].shiftId, 'The South shift next week comes first');
        Assert.areEqual(shifts[3].Id, southDefault[1].shiftId, 'The South shift in five weeks comes next');
    }

    @IsTest
    static void refusesARangeThatEndsBeforeItStartsAndOtherBadQueries() {
        PW_OpenShiftQueryDto tooManyPrograms = query(null, null);
        tooManyPrograms.programIds = tooManyIds(PW_Program__c.SObjectType);
        PW_OpenShiftQueryDto tooManyChapters = query(null, null);
        tooManyChapters.chapterIds = tooManyIds(PW_Chapter__c.SObjectType);
        Map<String, PW_OpenShiftQueryDto> bad = new Map<String, PW_OpenShiftQueryDto>{
            'a range that ends before it starts' => query(Date.today().addDays(7), Date.today().addDays(-7)),
            'a range over 366 days' => query(Date.today(), Date.today().addDays(367)),
            'a range with no end' => query(Date.today(), null),
            'more than 50 program Ids' => tooManyPrograms,
            'more than 50 chapter Ids' => tooManyChapters
        };
        Map<String, String> answers = new Map<String, String>();
        String longest;
        System.runAs(visitor()) {
            Test.startTest();
            for (String why : bad.keySet()) {
                answers.put(why, refusal(bad.get(why)));
            }
            longest = refusal(query(Date.today(), Date.today().addDays(366)));
            Test.stopTest();
        }
        for (String why : bad.keySet()) {
            Assert.areEqual('PW_Error_Validation', answers.get(why), 'Refuses ' + why + ' with PW_Error_Validation');
        }
        Assert.isNull(longest, 'A 366-day range is allowed');
    }

    @IsTest
    static void returnsTheFirst200Of250SoonestFirstWithinBudget() {
        PW_Program__c rescue = program('Food Rescue', 'Active', 'Public');
        Id sorter = role(rescue.Id, 'Sorter', 'Public').Id;
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        Datetime first = Datetime.now().addHours(2);
        for (Integer index = 249; index >= 0; index--) {
            rows.add(shiftRow(sorter, first.addMinutes(index * 300), 'Public'));
        }
        insertShifts(rows);

        List<PW_OpenShiftViewDto> views;
        Integer queries;
        Integer cpu;
        System.runAs(visitor()) {
            Test.startTest();
            views = service().listOpenShifts(query(null, null));
            queries = Limits.getQueries();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }

        Assert.areEqual(200, views.size(), 'At most 200 shifts come back');
        Assert.areEqual(first, views[0].startsAt, 'The soonest shift is first');
        for (Integer index = 1; index < views.size(); index++) {
            Assert.isTrue(views[index - 1].startsAt <= views[index].startsAt, 'Soonest first');
        }
        Assert.isTrue(queries <= 2, 'Within 2 SOQL queries');
        Assert.isTrue(cpu <= 1500, 'Within 1500 ms of CPU');
    }

    // SHF-008: tests written apart from the code, from the listOpenShifts contract, the SHF-007
    // scenarios and test plan, and the Shift model (Open Spots, Filled, Open-Ended).

    @IsTest
    static void spotsLeftCountsOnlyPeopleWhoHoldASpot() {
        Id sorter = role(program('Food Rescue', 'Active', 'Public').Id, 'Sorter', 'Public').Id;
        PW_Shift__c sat = insertShift(sorter, Datetime.now().addDays(3), 'Public');
        List<String> statuses = new List<String>{
            'Confirmed',
            'Checked In',
            'Requested',
            'Waitlisted',
            'Cancelled',
            'No Show'
        };
        List<Contact> people = PW_TestDataFactory.createContacts(statuses.size());
        List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < statuses.size(); i++) {
            bookings.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => sat.Id,
                    PW_Assignment__c.PW_Contact__c => people[i].Id,
                    PW_Assignment__c.PW_Status__c => statuses[i]
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(bookings);

        List<PW_OpenShiftViewDto> views;
        System.runAs(visitor()) {
            views = service().listOpenShifts(null);
        }

        Assert.areEqual(1, views.size(), 'The shift is listed');
        Assert.areEqual(4, views[0].spotsLeft, 'Only Confirmed and Checked In hold a spot of the 6');
    }

    @IsTest
    static void anOpenShiftWithEverySpotTakenIsLeftOut() {
        Id sorter = role(program('Food Rescue', 'Active', 'Public').Id, 'Sorter', 'Public').Id;
        Map<SObjectField, Object> row = shiftRow(sorter, Datetime.now().addDays(3), 'Public');
        row.put(PW_Shift__c.PW_Capacity__c, 2);
        PW_Shift__c full = insertShifts(new List<Map<SObjectField, Object>>{ row })[0];
        List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
        for (Contact person : PW_TestDataFactory.createContacts(2)) {
            bookings.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => full.Id,
                    PW_Assignment__c.PW_Contact__c => person.Id,
                    PW_Assignment__c.PW_Status__c => 'Confirmed'
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(bookings);

        List<PW_OpenShiftViewDto> views;
        System.runAs(visitor()) {
            views = service().listOpenShifts(null);
        }

        Assert.isTrue(views.isEmpty(), 'A shift still marked Open but with no spots left is not offered');
    }

    @IsTest
    static void aDropInShiftWithNoLimitOnPeopleIsListed() {
        Id greeter = role(program('Response', 'Active', 'Public').Id, 'Greeter', 'Public').Id;
        Map<SObjectField, Object> row = shiftRow(greeter, Datetime.now().addDays(2), 'Public');
        row.put(PW_Shift__c.PW_Open_Ended__c, true);
        PW_Shift__c dropIn = insertShifts(new List<Map<SObjectField, Object>>{ row })[0];

        List<PW_OpenShiftViewDto> views;
        System.runAs(visitor()) {
            views = service().listOpenShifts(null);
        }

        Assert.areEqual(1, views.size(), 'An open-ended shift always has spots left, so it is listed');
        Assert.areEqual(dropIn.Id, views[0].shiftId, 'The drop-in shift');
        Assert.isNull(views[0].spotsLeft, 'A drop-in shift has no limit, so spotsLeft is blank');
    }

    @IsTest
    static void aShiftThatAlreadyStartedTodayIsLeftOut() {
        Id sorter = role(program('Food Rescue', 'Active', 'Public').Id, 'Sorter', 'Public').Id;
        List<PW_Shift__c> shifts = insertShifts(
            new List<Map<SObjectField, Object>>{
                shiftRow(sorter, Datetime.now().addMinutes(-30), 'Public'),
                shiftRow(sorter, Datetime.now().addHours(1), 'Public')
            }
        );

        List<PW_OpenShiftViewDto> views;
        System.runAs(visitor()) {
            views = service().listOpenShifts(query(Date.today(), Date.today().addDays(7)));
        }

        Assert.areEqual(1, views.size(), 'Only the shift that has not started');
        Assert.areEqual(shifts[1].Id, views[0].shiftId, 'The one starting in an hour');
    }

    @IsTest
    static void aBlankRangeEndsSixtyDaysAhead() {
        Id sorter = role(program('Food Rescue', 'Active', 'Public').Id, 'Sorter', 'Public').Id;
        List<PW_Shift__c> shifts = insertShifts(
            new List<Map<SObjectField, Object>>{
                shiftRow(sorter, Datetime.now().addDays(59), 'Public'),
                shiftRow(sorter, Datetime.now().addDays(62), 'Public')
            }
        );

        List<PW_OpenShiftViewDto> views;
        System.runAs(visitor()) {
            views = service().listOpenShifts(query(null, null));
        }

        Assert.areEqual(1, views.size(), 'Day 59 is in, day 62 is out');
        Assert.areEqual(shifts[0].Id, views[0].shiftId, 'The shift 59 days ahead');
    }

    @IsTest
    static void fiftyProgramAndChapterIdsAreAllowed() {
        PW_OpenShiftQueryDto fifty = query(null, null);
        fifty.programIds = tooManyIds(PW_Program__c.SObjectType);
        fifty.programIds.remove(50);
        fifty.chapterIds = tooManyIds(PW_Chapter__c.SObjectType);
        fifty.chapterIds.remove(50);

        String answer;
        System.runAs(visitor()) {
            answer = refusal(fifty);
        }

        Assert.isNull(answer, '50 program Ids and 50 chapter Ids are allowed');
    }

    @IsTest
    static void programAndChapterFiltersBothApply() {
        PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne();
        PW_Program__c northPantry = program('North Pantry', 'Active', 'Public');
        PW_Program__c southPantry = program('South Pantry', 'Active', 'Public');
        northPantry.PW_Chapter__c = north.Id;
        update as system northPantry;
        PW_Shift__c northShift = insertShift(
            role(northPantry.Id, 'North Packer', 'Public').Id,
            Datetime.now().addDays(5),
            'Public'
        );
        insertShift(role(southPantry.Id, 'South Packer', 'Public').Id, Datetime.now().addDays(5), 'Public');
        PW_OpenShiftQueryDto both = query(null, null);
        both.programIds.add(northPantry.Id);
        both.programIds.add(southPantry.Id);
        both.chapterIds.add(north.Id);

        List<PW_OpenShiftViewDto> views;
        System.runAs(visitor()) {
            views = service().listOpenShifts(both);
        }

        Assert.areEqual(1, views.size(), 'A shift must match the programs and the chapters');
        Assert.areEqual(northShift.Id, views[0].shiftId, 'The North Pantry shift');
    }

    @IsTest
    static void thePlaceComesFromTheShiftThenTheRoleThenTheProgram() {
        PW_Location__c dock = PW_TestDataFactoryPrograms.location().put('Name', 'Loading Dock').insertOne();
        PW_Location__c hall = PW_TestDataFactoryPrograms.location().put('Name', 'Church Hall').insertOne();
        PW_Program__c rescue = program('Food Rescue', 'Active', 'Public');
        rescue.PW_Default_Location__c = hall.Id;
        update as system rescue;
        Id sorter = role(rescue.Id, 'Sorter', 'Public').Id;
        Map<SObjectField, Object> atDock = shiftRow(sorter, Datetime.now().addDays(2), 'Public');
        atDock.put(PW_Shift__c.PW_Location__c, dock.Id);
        insertShifts(
            new List<Map<SObjectField, Object>>{ atDock, shiftRow(sorter, Datetime.now().addDays(3), 'Public') }
        );

        List<PW_OpenShiftViewDto> views;
        System.runAs(visitor()) {
            views = service().listOpenShifts(null);
        }

        Assert.areEqual('Loading Dock', views[0].locationName, 'The shift place wins');
        Assert.areEqual('Church Hall', views[1].locationName, 'With no shift or role place, the program place');
    }

    @IsTest
    static void aForgedSessionInTheBodyChangesNothing() {
        Id sorter = role(program('Food Rescue', 'Active', 'Public').Id, 'Sorter', 'Public').Id;
        insertShift(sorter, Datetime.now().addDays(3), 'Public');

        RestResponse plain;
        String plainBody;
        RestResponse forged;
        System.runAs(visitor()) {
            PW_RestTestSupport.prepare(
                '/portwood/v1/shift-generation/listOpenShifts',
                new Map<String, Object>{ 'query' => new Map<String, Object>() }
            );
            PW_GuestShiftGenerationResource.handle();
            plain = RestContext.response;
            plainBody = plain.responseBody.toString();
            PW_RestTestSupport.prepare(
                '/portwood/v1/shift-generation/listOpenShifts',
                new Map<String, Object>{ 'query' => new Map<String, Object>(), 'session' => 'forged-session-key' }
            );
            PW_GuestShiftGenerationResource.handle();
            forged = RestContext.response;
        }

        Assert.areEqual(200, plain.statusCode, 'No session is fine for a public read');
        Assert.areEqual(plain.statusCode, forged.statusCode, 'A forged session gets the same status');
        Assert.areEqual(plainBody, forged.responseBody.toString(), 'And the same answer');
        Assert.isTrue(plainBody.contains('Sorter'), 'The answer lists the open shift');
    }
}
