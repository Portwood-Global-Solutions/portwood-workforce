@IsTest(
    testFor='ApexClass:PW_MatchingRankingService, ApexClass:PW_MatchingRankingScorer, ApexClass:PW_MatchingRankingSelector'
)
private class PW_MatchingRankingServiceTest {
    private static final String CHICAGO = 'America/Chicago';

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_MatchingRankingService service() {
        return new PW_MatchingRankingService();
    }

    // Next Saturday at the given hour, North Warehouse time.
    private static Datetime saturdayAt(Integer hour) {
        Date today = Date.today();
        // 1 January 1900 was a Monday, so Saturday is 5 days after any Monday, whatever the locale.
        Integer weekday = Math.mod(Date.newInstance(1900, 1, 1).daysBetween(today), 7);
        Date saturday = today.addDays(Math.mod(11 - weekday, 7) + 1);
        Datetime wallClock = Datetime.newInstanceGmt(saturday, Time.newInstance(hour, 0, 0, 0));
        return wallClock.addSeconds(-TimeZone.getTimeZone(CHICAGO).getOffset(wallClock) / 1000);
    }

    // The scenario's shift: Driver at North Warehouse, next Saturday 09:00 to 12:00, wanting Forklift.
    private static PW_Shift__c deliveryShift(PW_Skill__c forklift) {
        PW_Program__c food = PW_TestDataFactoryPrograms.program()
            .put('Name', 'Food Bank')
            .put('PW_Status__c', 'Active')
            .insertOne();
        PW_Role__c driver = PW_TestDataFactoryPrograms.role().withProgram(food.Id).put('Name', 'Driver').insertOne();
        PW_TestDataFactoryPrograms.roleSkill()
            .withRole(driver.Id)
            .withSkill(forklift.Id)
            .put('PW_Importance__c', 'Important')
            .insertOne();
        PW_Location__c warehouse = PW_TestDataFactoryPrograms.location()
            .put('Name', 'North Warehouse')
            .put('PW_Time_Zone__c', CHICAGO)
            .put('PW_Geolocation__Latitude__s', 41.95)
            .put('PW_Geolocation__Longitude__s', -87.65)
            .insertOne();
        return PW_TestDataFactoryScheduling.shift()
            .withRole(driver.Id)
            .withStart(saturdayAt(9))
            .withEnd(saturdayAt(12))
            .withCapacity(3)
            .put('PW_Location__c', warehouse.Id)
            .insertOne();
    }

    private static Contact volunteer(String lastName, Integer daysSinceShift) {
        return PW_TestDataFactoryPeople.contact()
            .withVolunteerStatus('Active')
            .put('LastName', lastName)
            .put('PW_Last_Shift_Date__c', daysSinceShift == null ? null : Date.today().addDays(-daysSinceShift))
            .put('MailingLatitude', 41.96)
            .put('MailingLongitude', -87.66)
            .insertOne();
    }

    private static void canDo(Contact person, PW_Skill__c skill, String level) {
        PW_TestDataFactoryPeople.volunteerSkill()
            .withContact(person.Id)
            .withSkill(skill.Id)
            .put('PW_Level__c', level)
            .insertOne();
    }

    // Free for five hours from the given hour.
    private static void freeOn(Contact person, String day, Integer fromHour) {
        PW_TestDataFactoryPeople.availability()
            .withContact(person.Id)
            .put('PW_Day_Of_Week__c', day)
            .put('PW_Start_Time__c', Time.newInstance(fromHour, 0, 0, 0))
            .put('PW_End_Time__c', Time.newInstance(fromHour + 5, 0, 0, 0))
            .insertOne();
    }

    // The scenario: Ava (Forklift Expert), Ben (Forklift Beginner), Cy (no skills), and Dee (busy).
    private static Map<String, Id> scenario() {
        PW_Skill__c forklift = PW_TestDataFactoryPeople.skill()
            .put('Name', 'Forklift')
            .put('PW_Category__c', 'Skill')
            .insertOne();
        PW_Shift__c shift = deliveryShift(forklift);
        Contact ava = volunteer('Ava Reed', 14);
        Contact ben = volunteer('Ben Ortiz', 200);
        Contact cy = volunteer('Cy Lane', null);
        Contact dee = volunteer('Dee Park', 7);
        canDo(ava, forklift, 'Expert');
        canDo(ben, forklift, 'Beginner');
        freeOn(ava, 'Saturday', 8);
        freeOn(ben, 'Saturday', 8);
        freeOn(cy, 'Monday', 18);
        PW_Shift__c other = PW_TestDataFactoryScheduling.shift()
            .withStart(saturdayAt(10))
            .withEnd(saturdayAt(11))
            .insertOne();
        PW_TestDataFactoryScheduling.assignment()
            .withShift(other.Id)
            .withContact(dee.Id)
            .withStatus('Confirmed')
            .insertOne();
        return new Map<String, Id>{
            'shift' => shift.Id,
            'Ava' => ava.Id,
            'Ben' => ben.Id,
            'Cy' => cy.Id,
            'Dee' => dee.Id
        };
    }

    private static String refusal(Id shiftId, Integer limitCount) {
        try {
            service().rankCandidates(shiftId, limitCount);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void ranksEligibleFreeVolunteersBestFirst() {
        System.runAs(coordinator()) {
            Map<String, Id> ids = scenario();
            Test.startTest();
            List<PW_MatchCandidateDto> ranked = service().rankCandidates(ids.get('shift'), 10);
            Assert.isTrue(Limits.getQueries() <= 8, 'Ranking stays within 8 queries');
            Assert.areEqual(0, Limits.getDmlStatements(), 'Nothing is saved');
            Test.stopTest();

            Assert.areEqual(3, ranked.size(), 'Dee is busy, so three people');
            Assert.areEqual(ids.get('Ava'), ranked[0].contactId, 'Ava first');
            Assert.areEqual(ids.get('Ben'), ranked[1].contactId, 'Then Ben');
            Assert.areEqual(ids.get('Cy'), ranked[2].contactId, 'Then Cy');
            for (PW_MatchCandidateDto candidate : ranked) {
                Assert.isTrue(candidate.eligible, 'Every ranked person is eligible');
                Assert.areEqual(
                    candidate.skillScore +
                        candidate.availabilityScore +
                        candidate.distanceScore +
                        candidate.reliabilityScore +
                        candidate.recencyScore,
                    candidate.score,
                    'The score is the sum of its parts'
                );
            }
            Assert.isTrue(ranked[0].skillScore > ranked[1].skillScore, 'Expert beats Beginner');
            Assert.isTrue(ranked[0].recencyScore > ranked[1].recencyScore, '14 days ago beats 200 days ago');
            Assert.areEqual(40, ranked[0].skillScore, 'An Expert in every wanted skill gets all 40');
            Assert.areEqual(20, ranked[0].availabilityScore, 'Free for the whole shift');
            Assert.areEqual(0, ranked[2].availabilityScore, 'Cy is free only on Mondays');
            Assert.areEqual(15, ranked[0].distanceScore, 'Lives about 1 km away');
            Assert.areEqual(8, ranked[0].reliabilityScore, 'No Reliability Score yet counts half');
            Assert.areEqual(0, ranked[2].recencyScore, 'Cy never served');
        }
    }

    @IsTest
    static void givesTheSameAnswerEveryTime() {
        System.runAs(coordinator()) {
            Map<String, Id> ids = scenario();
            String first = JSON.serialize(service().rankCandidates(ids.get('shift'), 5));
            Assert.areEqual(
                first,
                JSON.serialize(service().rankCandidates(ids.get('shift'), 5)),
                'Second answer is the same'
            );
            Assert.areEqual(
                first,
                JSON.serialize(service().rankCandidates(ids.get('shift'), 5)),
                'Third answer is the same'
            );
        }
    }

    @IsTest
    static void scoresGivenPeopleTheSameWayRankingDoes() {
        System.runAs(coordinator()) {
            Map<String, Id> ids = scenario();
            Map<Id, Integer> rankedScores = new Map<Id, Integer>();
            for (PW_MatchCandidateDto candidate : service().rankCandidates(ids.get('shift'), 10)) {
                rankedScores.put(candidate.contactId, candidate.score);
            }
            Test.startTest();
            List<PW_MatchCandidateDto> scored = service()
                .scoreForShift(ids.get('shift'), new List<Id>{ ids.get('Cy'), ids.get('Ava'), ids.get('Dee') });
            Assert.isTrue(Limits.getQueries() <= 7, 'Scoring stays within 7 queries');
            Test.stopTest();

            Assert.areEqual(3, scored.size(), 'One for each person asked about');
            Assert.areEqual(ids.get('Cy'), scored[0].contactId, 'In the order asked');
            Assert.areEqual(rankedScores.get(ids.get('Cy')), scored[0].score, 'Cy scores as in the ranking');
            Assert.areEqual(rankedScores.get(ids.get('Ava')), scored[1].score, 'Ava scores as in the ranking');
            Assert.isFalse(scored[2].eligible, 'Dee is busy then');
            Assert.areEqual('PW_Error_Asg_Overlap', scored[2].blockedReason, 'Because of the other shift');
        }
    }

    @IsTest
    static void scoresTwoHundredPeopleInOneCall() {
        System.runAs(coordinator()) {
            PW_Skill__c forklift = PW_TestDataFactoryPeople.skill().put('Name', 'Forklift').insertOne();
            PW_Shift__c shift = deliveryShift(forklift);
            List<Contact> people = PW_TestDataFactoryPeople.contact().withVolunteerStatus('Active').insertMany(200);
            List<Map<SObjectField, Object>> skills = new List<Map<SObjectField, Object>>();
            for (Contact person : people) {
                skills.add(
                    new Map<SObjectField, Object>{
                        PW_Volunteer_Skill__c.PW_Contact__c => person.Id,
                        PW_Volunteer_Skill__c.PW_Skill__c => forklift.Id,
                        PW_Volunteer_Skill__c.PW_Level__c => 'Advanced'
                    }
                );
            }
            PW_TestDataFactoryPeople.volunteerSkill().insertRows(skills);
            List<Id> ids = new List<Id>(new Map<Id, Contact>(people).keySet());

            Test.startTest();
            List<PW_MatchCandidateDto> scored = service().scoreForShift(shift.Id, ids);
            Assert.isTrue(Limits.getQueries() <= 7, 'At most 7 queries');
            Assert.isTrue(Limits.getCpuTime() <= 4000, 'At most 4000 ms of CPU');
            Test.stopTest();

            Assert.areEqual(200, scored.size(), 'Everyone is scored');
            Assert.areEqual(30, scored[0].skillScore, 'Advanced is three quarters of 40');
        }
    }

    @IsTest
    static void refusesBadInput() {
        System.runAs(coordinator()) {
            Map<String, Id> ids = scenario();
            for (Integer bad : new List<Integer>{ 0, -5, 201, null }) {
                Assert.areEqual('PW_Error_Validation', refusal(ids.get('shift'), bad), 'Limit ' + bad + ' is refused');
            }
            Id shiftId = ids.get('shift');
            Database.delete(shiftId, true, AccessLevel.SYSTEM_MODE);
            Assert.areEqual('PW_Error_Not_Found', refusal(shiftId, 10), 'A deleted shift is not found');
            try {
                service().scoreForShift(shiftId, new List<Id>{ ids.get('Ava') });
                Assert.fail('A deleted shift cannot be scored');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Not_Found', error.getLabelKey(), 'Not found for scoring too');
            }
            List<Id> tooMany = new List<Id>();
            String prefix = Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
            for (Integer index = 0; index < 201; index++) {
                tooMany.add(Id.valueOf(prefix + String.valueOf(index).leftPad(12, '0')));
            }
            try {
                service().scoreForShift(shiftId, tooMany);
                Assert.fail('201 people are too many');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'Refused as too many');
            }
        }
    }

    @IsTest
    static void ranksInUserMode() {
        Map<String, Id> ids;
        System.runAs(coordinator()) {
            ids = scenario();
        }
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(una) {
            Boolean refused = false;
            try {
                service().rankCandidates(ids.get('shift'), 10);
            } catch (Exception error) {
                refused = true;
            }
            Assert.isTrue(refused, 'A user who cannot read shifts cannot rank for one');
        }
    }

    @IsTest
    static void scoresForSystemCallersWithoutObjectAccess() {
        Map<String, Id> ids;
        System.runAs(coordinator()) {
            ids = scenario();
        }
        User guestLike = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(guestLike) {
            List<PW_MatchCandidateDto> scored = service()
                .scoreForShift(ids.get('shift'), new List<Id>{ ids.get('Ava'), ids.get('Ben') });
            Assert.areEqual(2, scored.size(), 'A system caller scores people whatever the running user sees');
            Assert.isTrue(scored[0].score > scored[1].score, 'Ava still scores above Ben');
        }
    }

    @IsTest
    static void theOtherOperationsAreNotBuiltYet() {
        System.runAs(coordinator()) {
            Integer refused = 0;
            for (Integer operation = 0; operation < 3; operation++) {
                try {
                    callUnbuilt(operation);
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Not_Implemented', error.getLabelKey(), 'Not built yet');
                    refused++;
                }
            }
            Assert.areEqual(3, refused, 'All three answer not built yet');
        }
    }

    private static void callUnbuilt(Integer operation) {
        switch on operation {
            when 0 {
                service().inviteCandidates(new PW_FillShiftInviteDto());
            }
            when 1 {
                service().acceptInvite('key');
            }
            when else {
                service().recommendShifts(null, 5, 'All');
            }
        }
    }
}
