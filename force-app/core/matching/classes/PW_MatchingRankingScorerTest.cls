@IsTest(testFor='ApexClass:PW_MatchingRankingScorer')
private class PW_MatchingRankingScorerTest {
    private static final Id SKILL_A = Id.valueOf(
        PW_Skill__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
    );
    private static final Id SKILL_B = Id.valueOf(
        PW_Skill__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000002'
    );
    private static final Date DAY = Date.newInstance(2031, 3, 15);

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    // A Saturday shift from 09:00 to 12:00 UTC at a place with a map point, in memory.
    private static PW_Shift__c shift(Boolean overnight) {
        Datetime startsAt = Datetime.newInstanceGmt(DAY, Time.newInstance(9, 0, 0, 0));
        Map<String, Object> site = new Map<String, Object>{
            'PW_Time_Zone__c' => 'GMT',
            'PW_Geolocation__Latitude__s' => 0,
            'PW_Geolocation__Longitude__s' => 0
        };
        Map<String, Object> row = new Map<String, Object>{
            'PW_Start__c' => startsAt,
            'PW_End__c' => overnight ? startsAt.addHours(20) : startsAt.addHours(3),
            'PW_Location__r' => site
        };
        return (PW_Shift__c) JSON.deserialize(JSON.serialize(row), PW_Shift__c.class);
    }

    private static Map<String, Object> rows(List<Map<String, Object>> records) {
        return new Map<String, Object>{ 'totalSize' => records.size(), 'done' => true, 'records' => records };
    }

    private static Contact person(
        Map<String, Object> fields,
        List<Map<String, Object>> skills,
        List<Map<String, Object>> times
    ) {
        Map<String, Object> row = new Map<String, Object>{ 'Name' => 'Pat', 'PW_Volunteer_Status__c' => 'Active' };
        row.putAll(fields);
        row.put('PW_Skills__r', rows(skills));
        row.put('PW_Availability__r', rows(times));
        return (Contact) JSON.deserialize(JSON.serialize(row), Contact.class);
    }

    private static Map<String, Object> window(Integer fromHour, Integer toHour) {
        return new Map<String, Object>{
            'PW_Start_Time__c' => Time.newInstance(fromHour, 0, 0, 0),
            'PW_End_Time__c' => Time.newInstance(toHour, 0, 0, 0)
        };
    }

    private static PW_MatchingRankingScorer scorer(Boolean wantsSkills) {
        List<PW_Role_Skill__c> wanted = new List<PW_Role_Skill__c>();
        if (wantsSkills) {
            wanted.add(new PW_Role_Skill__c(PW_Skill__c = SKILL_A, PW_Importance__c = 'Important'));
            wanted.add(new PW_Role_Skill__c(PW_Skill__c = SKILL_B, PW_Importance__c = 'Nice to Have'));
        }
        return new PW_MatchingRankingScorer(shift(false), wanted);
    }

    @IsTest
    static void readsTheShiftsLocalDay() {
        System.runAs(admin()) {
            Assert.areEqual('Saturday', scorer(false).day, '15 March 2031 is a Saturday');
            Assert.areEqual(
                'Saturday',
                new PW_MatchingRankingScorer(shift(true), new List<PW_Role_Skill__c>()).day,
                'Overnight too'
            );
        }
    }

    @IsTest
    static void weighsSkillsByImportanceAndLevel() {
        System.runAs(admin()) {
            List<Map<String, Object>> skills = new List<Map<String, Object>>{
                new Map<String, Object>{ 'PW_Skill__c' => SKILL_A, 'PW_Level__c' => 'Intermediate' },
                new Map<String, Object>{ 'PW_Skill__c' => SKILL_B, 'PW_Level__c' => null }
            };
            Contact pat = person(new Map<String, Object>(), skills, new List<Map<String, Object>>());
            // Important counts 2 at half (1), Nice to Have 1 at Beginner (0.25): 1.25 of 3 is 17 of 40.
            Assert.areEqual(17, scorer(true).score(pat, new Set<Id>()).skillScore, 'Weighted by importance and level');
            Assert.areEqual(
                40,
                scorer(false).score(pat, new Set<Id>()).skillScore,
                'A role that wants no skills gives 40'
            );
        }
    }

    @IsTest
    static void countsWholeAndPartAvailabilityInEffect() {
        System.runAs(admin()) {
            Map<String, Object> ended = window(8, 13);
            ended.put('PW_Effective_To__c', DAY.addDays(-1));
            Map<String, Object> later = window(8, 13);
            later.put('PW_Effective_From__c', DAY.addDays(1));
            Contact part = person(
                new Map<String, Object>(),
                new List<Map<String, Object>>(),
                new List<Map<String, Object>>{ window(10, 14), ended, later }
            );
            Contact whole = person(
                new Map<String, Object>(),
                new List<Map<String, Object>>(),
                new List<Map<String, Object>>{ window(9, 12) }
            );
            Assert.areEqual(
                10,
                scorer(false).score(part, new Set<Id>()).availabilityScore,
                'Only part of the shift, and old windows do not count'
            );
            Assert.areEqual(20, scorer(false).score(whole, new Set<Id>()).availabilityScore, 'The whole shift');
        }
    }

    @IsTest
    static void scoresDistanceReliabilityRecencyAndBlocks() {
        System.runAs(admin()) {
            List<Map<String, Object>> none = new List<Map<String, Object>>();
            List<List<Object>> cases = new List<List<Object>>{
                // latitude, reliability, days since last shift, distance points, reliability points, recency points
                new List<Object>{ 0.1, 100, 60, 10, 15, 7 },
                new List<Object>{ 0.3, 0, 120, 5, 0, 4 },
                new List<Object>{ 1.0, 50, 400, 0, 8, 2 }
            };
            for (List<Object> c : cases) {
                Contact pat = person(
                    new Map<String, Object>{
                        'MailingLatitude' => c[0],
                        'MailingLongitude' => 0,
                        'PW_Reliability_Score__c' => c[1],
                        'PW_Last_Shift_Date__c' => Date.today().addDays(0 - Integer.valueOf(c[2]))
                    },
                    none,
                    none
                );
                PW_MatchCandidateDto scored = scorer(false).score(pat, new Set<Id>());
                Assert.areEqual(c[3], scored.distanceScore, 'Distance points at latitude ' + String.valueOf(c[0]));
                Assert.areEqual(c[4], scored.reliabilityScore, 'Reliability points for ' + String.valueOf(c[1]));
                Assert.areEqual(c[5], scored.recencyScore, 'Recency points for ' + String.valueOf(c[2]) + ' days');
            }
            Contact away = person(new Map<String, Object>{ 'PW_Volunteer_Status__c' => 'Inactive' }, none, none);
            PW_MatchCandidateDto blocked = scorer(false).score(away, new Set<Id>());
            Assert.isFalse(blocked.eligible, 'Inactive people are not eligible');
            Assert.areEqual('PW_Error_Asg_Not_Eligible', blocked.blockedReason, 'With the reason');
            Assert.isNull(blocked.distanceKm, 'No address, no distance');
            Assert.areEqual(0, blocked.distanceScore, 'And no distance points');
        }
    }

    // hours: the booked shift's start hour, then its end hour (null when it has no end).
    private static PW_Assignment__c booking(Id contactId, Id shiftId, List<Integer> hours) {
        Integer fromHour = hours[0];
        Integer toHour = hours[1];
        Map<String, Object> shift = new Map<String, Object>{
            'PW_Start__c' => Datetime.newInstanceGmt(DAY, Time.newInstance(fromHour, 0, 0, 0)),
            'PW_End__c' => toHour == null ? null : Datetime.newInstanceGmt(DAY, Time.newInstance(toHour, 0, 0, 0))
        };
        Map<String, Object> row = new Map<String, Object>{
            'PW_Contact__c' => contactId,
            'PW_Shift__c' => shiftId,
            'PW_Shift__r' => shift
        };
        return (PW_Assignment__c) JSON.deserialize(JSON.serialize(row), PW_Assignment__c.class);
    }

    @IsTest
    static void findsBusyPeopleInMemory() {
        System.runAs(admin()) {
            String contactPrefix = Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
            String shiftPrefix = PW_Shift__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
            Id onIt = Id.valueOf(contactPrefix + '000000000001');
            Id overlapping = Id.valueOf(contactPrefix + '000000000002');
            Id later = Id.valueOf(contactPrefix + '000000000003');
            Id openEnded = Id.valueOf(contactPrefix + '000000000004');
            Id thisShift = Id.valueOf(shiftPrefix + '000000000001');
            Id otherShift = Id.valueOf(shiftPrefix + '000000000002');
            PW_Shift__c shift = shift(false);
            shift.Id = thisShift;
            PW_MatchingRankingScorer scorer = new PW_MatchingRankingScorer(shift, new List<PW_Role_Skill__c>());
            Set<Id> busy = scorer.busyAmong(
                new List<PW_Assignment__c>{
                    booking(onIt, thisShift, new List<Integer>{ 9, 12 }),
                    booking(overlapping, otherShift, new List<Integer>{ 11, 14 }),
                    booking(later, otherShift, new List<Integer>{ 12, 15 }),
                    booking(openEnded, otherShift, new List<Integer>{ 10, null })
                }
            );
            Assert.areEqual(new Set<Id>{ onIt, overlapping }, busy, 'Booked on it, or on a shift that overlaps it');
        }
    }

    @IsTest
    static void countsWindowsOnlyOnTheirOwnDayAndOnlyWantedSkills() {
        System.runAs(admin()) {
            Map<String, Object> monday = window(8, 13);
            monday.put('PW_Day_Of_Week__c', 'Monday');
            Map<String, Object> saturday = window(9, 11);
            saturday.put('PW_Day_Of_Week__c', 'Saturday');
            String skillPrefix = PW_Skill__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
            List<Map<String, Object>> skills = new List<Map<String, Object>>{
                new Map<String, Object>{ 'PW_Skill__c' => SKILL_A, 'PW_Level__c' => 'Expert' },
                new Map<String, Object>{
                    'PW_Skill__c' => Id.valueOf(skillPrefix + '000000000009'),
                    'PW_Level__c' => 'Expert'
                }
            };
            Contact pat = person(new Map<String, Object>(), skills, new List<Map<String, Object>>{ monday });
            PW_MatchCandidateDto mondayOnly = scorer(true).score(pat, new Set<Id>());
            Assert.areEqual(0, mondayOnly.availabilityScore, 'A Monday window does not count on Saturday');
            // Important Expert counts 2 of 3; the skill the role does not want is ignored.
            Assert.areEqual(27, mondayOnly.skillScore, 'Only wanted skills count');
            Contact sam = person(new Map<String, Object>(), skills, new List<Map<String, Object>>{ monday, saturday });
            Assert.areEqual(
                10,
                scorer(true).score(sam, new Set<Id>()).availabilityScore,
                'The Saturday window overlaps'
            );
        }
    }
}
