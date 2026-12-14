@IsTest(
    testFor='ApexClass:PW_MatchingRankingShifts, ApexClass:PW_MatchingRankingOrder, ApexClass:PW_MatchingRankingService, ApexClass:PW_MatchingRankingSelector, ApexClass:PW_MatchingRankingSystem'
)
private class PW_MatchingRankingShiftsTest {
    private static final String ZONE = 'America/Chicago';
    private static final Decimal SITE_LAT = 41.95;
    private static final Decimal SITE_LNG = -87.65;

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_MatchingRankingService matching() {
        return new PW_MatchingRankingService();
    }

    // A wall-clock time next week, Chicago time: 0 is Monday, 5 is Saturday.
    private static Datetime nextWeek(Integer weekday, Integer hour) {
        Integer todayIs = Math.mod(Date.newInstance(1900, 1, 1).daysBetween(Date.today()), 7);
        Date onDay = Date.today().addDays(7 - todayIs + weekday);
        Datetime local = Datetime.newInstanceGmt(onDay, Time.newInstance(hour, 0, 0, 0));
        return local.addSeconds(-TimeZone.getTimeZone(ZONE).getOffset(local) / 1000);
    }

    // A role at a Chicago site that wants one skill, as Important.
    private static Map<String, Id> roleWanting(String skillName) {
        PW_Skill__c skill = PW_TestDataFactoryPeople.skill().put('Name', skillName).insertOne();
        PW_Role__c role = PW_TestDataFactoryPrograms.role().put('Name', 'Sorter').insertOne();
        PW_TestDataFactoryPrograms.roleSkill()
            .withRole(role.Id)
            .withSkill(skill.Id)
            .put('PW_Importance__c', 'Important')
            .insertOne();
        PW_Location__c site = PW_TestDataFactoryPrograms.location()
            .put('Name', 'Sort Center')
            .put('PW_Time_Zone__c', ZONE)
            .put('PW_Geolocation__Latitude__s', SITE_LAT)
            .put('PW_Geolocation__Longitude__s', SITE_LNG)
            .insertOne();
        return new Map<String, Id>{ 'skill' => skill.Id, 'role' => role.Id, 'site' => site.Id };
    }

    private static Map<SObjectField, Object> shiftRow(Map<String, Id> setup, Datetime startsAt) {
        return new Map<SObjectField, Object>{
            PW_Shift__c.PW_Role__c => setup.get('role'),
            PW_Shift__c.PW_Location__c => setup.get('site'),
            PW_Shift__c.PW_Start__c => startsAt,
            PW_Shift__c.PW_End__c => startsAt.addHours(3),
            PW_Shift__c.PW_Capacity__c => 3
        };
    }

    private static Id addShift(Map<String, Id> setup, Datetime startsAt) {
        return PW_TestDataFactoryScheduling.shift()
                .insertRows(new List<Map<SObjectField, Object>>{ shiftRow(setup, startsAt) })[0]
            .Id;
    }

    // A person living the given km north of the site, last serving the given days ago (null: never).
    private static Id person(String lastName, Decimal kmNorth, Integer servedDaysAgo) {
        return PW_TestDataFactoryPeople.contact()
            .withVolunteerStatus('Active')
            .put('LastName', lastName)
            .put('MailingLatitude', SITE_LAT + kmNorth / 111.2)
            .put('MailingLongitude', SITE_LNG)
            .put('PW_Last_Shift_Date__c', servedDaysAgo == null ? null : Date.today().addDays(-servedDaysAgo))
            .insertOne()
            .Id;
    }

    // The MAT-008 scenario: Monday Sort wants Forklift; Ava fits it well and Ben does not. A
    // Saturday shift of the same role checks that Ava's Monday window counts only on Monday.
    private static Map<String, Id> mondaySort() {
        Map<String, Id> ids = roleWanting('Forklift');
        ids.put('monday', addShift(ids, nextWeek(0, 9)));
        ids.put('saturday', addShift(ids, nextWeek(5, 9)));
        ids.put('Ava', person('Ava Reed', 4, 20));
        ids.put('Ben', person('Ben Ortiz', 50, null));
        PW_TestDataFactoryPeople.volunteerSkill()
            .withContact(ids.get('Ava'))
            .withSkill(ids.get('skill'))
            .put('PW_Level__c', 'Expert')
            .insertOne();
        PW_TestDataFactoryPeople.availability()
            .withContact(ids.get('Ava'))
            .put('PW_Day_Of_Week__c', 'Monday')
            .put('PW_Start_Time__c', Time.newInstance(8, 0, 0, 0))
            .put('PW_End_Time__c', Time.newInstance(13, 0, 0, 0))
            .insertOne();
        return ids;
    }

    @IsTest
    static void scoresForManyShiftsMatchScoringEachAlone() {
        System.runAs(coordinator()) {
            Map<String, Id> ids = mondaySort();
            List<Id> people = new List<Id>{ ids.get('Ben'), ids.get('Ava') };
            Test.startTest();
            List<PW_ShiftScoresDto> many = matching()
                .scoreForShifts(new List<Id>{ ids.get('saturday'), ids.get('monday') }, people);
            List<PW_MatchCandidateDto> alone = matching().scoreForShift(ids.get('monday'), people);
            Test.stopTest();

            Assert.areEqual(ids.get('saturday'), many[0].shiftId, 'In the order given');
            Assert.areEqual(ids.get('monday'), many[1].shiftId, 'In the order given');
            // scoreForShift answers in the order asked (Ben, Ava); scoreForShifts best first (Ava, Ben).
            Assert.areEqual(JSON.serialize(alone[1]), JSON.serialize(many[1].candidates[0]), 'Ava scores the same');
            Assert.areEqual(JSON.serialize(alone[0]), JSON.serialize(many[1].candidates[1]), 'Ben scores the same');

            PW_MatchCandidateDto ava = many[1].candidates[0];
            Assert.areEqual(ids.get('Ava'), ava.contactId, 'Ava is best');
            Assert.areEqual(40, ava.skillScore, 'Forklift Expert');
            Assert.areEqual(20, ava.availabilityScore, 'Her Monday window covers the shift');
            Assert.areEqual(15, ava.distanceScore, 'About 4 km away');
            Assert.areEqual(10, ava.recencyScore, 'Served 20 days ago');
            PW_MatchCandidateDto ben = many[1].candidates[1];
            Assert.areEqual(0, ben.skillScore, 'No Forklift');
            Assert.areEqual(0, ben.distanceScore, 'Beyond 40 km');
            Assert.areEqual(8, ben.reliabilityScore, 'A blank reliability counts 8');
            Assert.areEqual(0, many[0].candidates[0].availabilityScore, 'A Monday window does not count on Saturday');
        }
    }

    @IsTest
    static void scoresFiftyShiftsForFourHundredPeopleWithFixedQueries() {
        System.runAs(coordinator()) {
            Map<String, Id> setup = roleWanting('Forklift');
            List<Map<SObjectField, Object>> shiftRows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < 50; index++) {
                shiftRows.add(shiftRow(setup, nextWeek(5, 9).addHours(index * 3)));
            }
            List<Id> shiftIds = new List<Id>();
            for (PW_Shift__c shift : PW_TestDataFactoryScheduling.shift().insertRows(shiftRows)) {
                shiftIds.add(shift.Id);
            }
            List<Contact> people = PW_TestDataFactoryPeople.contact().withVolunteerStatus('Active').insertMany(400);
            List<Map<SObjectField, Object>> skills = new List<Map<SObjectField, Object>>();
            List<Map<SObjectField, Object>> windows = new List<Map<SObjectField, Object>>();
            for (Contact each : people) {
                skills.add(
                    new Map<SObjectField, Object>{
                        PW_Volunteer_Skill__c.PW_Contact__c => each.Id,
                        PW_Volunteer_Skill__c.PW_Skill__c => setup.get('skill'),
                        PW_Volunteer_Skill__c.PW_Level__c => 'Advanced'
                    }
                );
                windows.add(
                    new Map<SObjectField, Object>{
                        PW_Availability__c.PW_Contact__c => each.Id,
                        PW_Availability__c.PW_Day_Of_Week__c => 'Saturday',
                        PW_Availability__c.PW_Start_Time__c => Time.newInstance(8, 0, 0, 0),
                        PW_Availability__c.PW_End_Time__c => Time.newInstance(13, 0, 0, 0)
                    }
                );
            }
            PW_TestDataFactoryPeople.volunteerSkill().insertRows(skills);
            PW_TestDataFactoryPeople.availability().insertRows(windows);
            List<Id> contactIds = new List<Id>(new Map<Id, Contact>(people).keySet());

            Test.startTest();
            matching().scoreForShifts(new List<Id>{ shiftIds[0] }, contactIds);
            Integer oneShift = Limits.getQueries();
            Integer cpuBefore = Limits.getCpuTime();
            List<PW_ShiftScoresDto> scored = matching().scoreForShifts(shiftIds, contactIds);
            Integer fiftyShifts = Limits.getQueries() - oneShift;
            Integer cpu = Limits.getCpuTime() - cpuBefore;
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.isTrue(fiftyShifts <= 5, 'At most 5 queries, used ' + fiftyShifts);
            Assert.areEqual(oneShift, fiftyShifts, '1 shift and 50 shifts use the same number of queries');
            Assert.isTrue(cpu <= 10000, 'At most 10000 ms of CPU, used ' + cpu);
            Assert.areEqual(0, dml, 'Nothing is saved');
            Assert.areEqual(50, scored.size(), 'One entry per shift');
            Assert.areEqual(shiftIds[49], scored[49].shiftId, 'In the order given');
            Assert.areEqual(400, scored[49].candidates.size(), 'Everyone is scored for the last shift');
            PW_MatchCandidateDto best = scored[0].candidates[0];
            Assert.areEqual(30, best.skillScore, 'Advanced is three quarters of 40');
            Assert.areEqual(20, best.availabilityScore, 'The Saturday window covers the first shift');
            Assert.isTrue(best.score >= scored[0].candidates[399].score, 'Best first');
        }
    }

    @IsTest
    static void refusesMoreThanFiftyShiftsOrFourHundredPeople() {
        System.runAs(coordinator()) {
            Map<String, Id> ids = mondaySort();
            Assert.areEqual(
                'PW_Error_Too_Many',
                refusal(fakeIds(PW_Shift__c.SObjectType, 51), new List<Id>{ ids.get('Ava') }),
                '51 shifts are too many'
            );
            Assert.areEqual(
                'PW_Error_Too_Many',
                refusal(new List<Id>{ ids.get('monday') }, fakeIds(Contact.SObjectType, 401)),
                '401 people are too many'
            );
        }
    }

    @IsTest
    static void skipsUnknownShiftsAndScoresTheRest() {
        System.runAs(coordinator()) {
            Map<String, Id> ids = mondaySort();
            Id gone = ids.get('saturday');
            Database.delete(gone, true, AccessLevel.SYSTEM_MODE);
            List<PW_ShiftScoresDto> scored = matching()
                .scoreForShifts(
                    new List<Id>{ gone, null, ids.get('monday') },
                    new List<Id>{ ids.get('Ava'), ids.get('Ben') }
                );
            Assert.areEqual(3, scored.size(), 'One entry per shift given');
            Assert.isTrue(scored[0].candidates.isEmpty(), 'A deleted shift gets an empty list');
            Assert.isTrue(scored[1].candidates.isEmpty(), 'A blank shift gets an empty list');
            Assert.areEqual(2, scored[2].candidates.size(), 'The other shift is still scored');
            Assert.isTrue(matching().scoreForShifts(null, null).isEmpty(), 'No shifts asked, none answered');
            Assert.isTrue(
                matching().scoreForShifts(new List<Id>{ ids.get('monday') }, null)[0].candidates.isEmpty(),
                'No people asked, none scored'
            );
        }
    }

    @IsTest
    static void putsBusyPeopleLast() {
        System.runAs(coordinator()) {
            Map<String, Id> ids = mondaySort();
            Id busyShift = addShift(ids, nextWeek(0, 10));
            PW_TestDataFactoryScheduling.assignment()
                .withShift(busyShift)
                .withContact(ids.get('Ava'))
                .withStatus('Confirmed')
                .insertOne();
            List<PW_MatchCandidateDto> candidates = matching()
                    .scoreForShifts(
                        new List<Id>{ ids.get('monday') },
                        new List<Id>{ ids.get('Ava'), ids.get('Ben') }
                    )[0]
                .candidates;
            Assert.areEqual(ids.get('Ben'), candidates[0].contactId, 'Ben is free, so first');
            Assert.areEqual(ids.get('Ava'), candidates[1].contactId, 'Ava is busy, so last despite her score');
            Assert.areEqual('PW_Error_Asg_Overlap', candidates[1].blockedReason, 'Because of the overlapping shift');
        }
    }

    @IsTest
    static void staffReadsStayInUserModeAndSystemReadsDoNot() {
        Map<String, Id> ids;
        System.runAs(coordinator()) {
            ids = mondaySort();
        }
        Set<Id> shiftIds = new Set<Id>{ ids.get('monday') };
        Set<Id> people = new Set<Id>{ ids.get('Ava') };
        User noAccess = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(noAccess) {
            PW_MatchingRankingSelector staff = new PW_MatchingRankingSelector();
            Assert.areEqual(0, rowsSeen(staff, ids, people), 'User mode: a user without access reads nothing');
            Boolean refused = false;
            try {
                matching().rankCandidates(ids.get('monday'), 10);
            } catch (Exception error) {
                refused = true;
            }
            Assert.isTrue(refused, 'The staff ranking still reads in user mode');

            PW_MatchingRankingSelector systemReads = new PW_MatchingRankingSystem();
            List<PW_Shift__c> shifts = systemReads.selectShifts(shiftIds);
            Assert.areEqual(1, shifts.size(), 'The system selector reads the shift');
            Assert.areEqual(
                1,
                systemReads.selectPeople(people, new Set<Id>(), new Set<String>{ 'Monday' }).size(),
                'And the person'
            );
            Assert.isTrue(systemReads.selectBookings(people, shifts).isEmpty(), 'Ava has no bookings');
            Assert.areEqual(
                1,
                systemReads.selectRoleSkills(new Set<Id>{ ids.get('role') }).size(),
                'And the role skill'
            );
            Assert.areEqual(
                1,
                matching().scoreForShifts(new List<Id>(shiftIds), new List<Id>(people))[0].candidates.size(),
                'So a system caller scores whatever the running user sees'
            );
        }
    }

    // How many rows the user-mode reads answer; a read the user may not make answers none.
    private static Integer rowsSeen(PW_MatchingRankingSelector selector, Map<String, Id> ids, Set<Id> people) {
        Integer rows = 0;
        try {
            rows += selector.selectShifts(new Set<Id>{ ids.get('monday') }).size();
        } catch (QueryException error) {
            rows += 0;
        }
        try {
            rows += selector.selectPeople(people, new Set<Id>(), new Set<String>{ 'Monday' }).size();
        } catch (QueryException error) {
            rows += 0;
        }
        try {
            rows += selector.selectRoleSkills(new Set<Id>{ ids.get('role') }).size();
        } catch (QueryException error) {
            rows += 0;
        }
        return rows;
    }

    private static List<Id> fakeIds(SObjectType kind, Integer count) {
        String prefix = kind.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
        List<Id> ids = new List<Id>();
        for (Integer index = 0; index < count; index++) {
            ids.add(Id.valueOf(prefix + String.valueOf(index).leftPad(12, '0')));
        }
        return ids;
    }

    private static String refusal(List<Id> shiftIds, List<Id> contactIds) {
        try {
            matching().scoreForShifts(shiftIds, contactIds);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }
}
