/**
 * Tests for PW_RecognitionAwardsService (REC-001): the award pass, milestones, badges given by hand,
 * and milestones. Hours totals and sends are test doubles. Certificates are in
 * PW_RecognitionAwardsCertificatesTest.
 */
@IsTest(
    testFor='ApexClass:PW_RecognitionAwardsService, ApexClass:PW_RecognitionAwardsPass, ApexClass:PW_RecognitionAwardsBadges, ApexClass:PW_RecognitionAwardsMilestones, ApexClass:PW_RecognitionAwardsSystem'
)
private class PW_RecognitionAwardsServiceTest {
    private static PW_IRecognitionAwardsService service() {
        return PW_RecognitionServices.awards();
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_Badge__c badge(String name) {
        return PW_TestDataFactoryRecognition.badge().put('Name', name).put('PW_Active__c', true).insertOne();
    }

    private static PW_TestDataFactoryRecognition.MilestoneBuilder milestone(
        String name,
        String type,
        Integer threshold
    ) {
        return PW_TestDataFactoryRecognition.milestone()
            .put('Name', name)
            .put('PW_Milestone_Type__c', type)
            .put('PW_Threshold__c', threshold)
            .put('PW_Active__c', true);
    }

    private static List<Id> idsOf(List<SObject> records) {
        return new List<Id>(new Map<Id, SObject>(records).keySet());
    }

    private static List<PW_Volunteer_Milestone__c> reachedBy(Set<Id> contactIds) {
        return [
            SELECT
                PW_Contact__c,
                PW_Milestone__c,
                PW_Milestone__r.Name,
                PW_Reached_On__c,
                PW_Notified__c,
                PW_Award_File_Id__c
            FROM PW_Volunteer_Milestone__c
            WHERE PW_Contact__c IN :contactIds
            ORDER BY PW_Milestone__r.Name
        ];
    }

    private static List<PW_Volunteer_Badge__c> badgesOf(Set<Id> contactIds) {
        return [
            SELECT PW_Contact__c, PW_Badge__r.Name, PW_Earned_On__c, PW_Given_By__c
            FROM PW_Volunteer_Badge__c
            WHERE PW_Contact__c IN :contactIds
            ORDER BY PW_Badge__r.Name
        ];
    }

    private static void assertRefused(String labelKey, PW_Exception error) {
        Assert.isNotNull(error, 'The call is refused');
        Assert.areEqual(labelKey, error.getLabelKey(), 'Refused with ' + labelKey);
    }

    private static void assertAnaReachedAndEarned(Id anaId) {
        Map<String, PW_Volunteer_Milestone__c> byName = new Map<String, PW_Volunteer_Milestone__c>();
        for (PW_Volunteer_Milestone__c row : reachedBy(new Set<Id>{ anaId })) {
            byName.put(row.PW_Milestone__r.Name, row);
        }
        Assert.areEqual(4, byName.size(), 'Ana has 50 Hours, 100 Hours, First Shift, and One Year');
        Assert.areEqual(Date.today(), byName.get('100 Hours').PW_Reached_On__c, '100 Hours reached today');
        Assert.isTrue(byName.get('100 Hours').PW_Notified__c, '100 Hours is marked Thanked');
        Assert.areEqual(Date.today(), byName.get('One Year').PW_Reached_On__c, 'One Year reached today');
        Assert.areEqual(Date.today().addMonths(-2), byName.get('50 Hours').PW_Reached_On__c, '50 Hours is untouched');
        List<PW_Volunteer_Badge__c> badges = badgesOf(new Set<Id>{ anaId });
        Assert.areEqual(2, badges.size(), 'Century and One Year badges, no Half Century again');
        Assert.areEqual('Century', badges[0].PW_Badge__r.Name, 'The Century badge');
        Assert.areEqual(Date.today(), badges[0].PW_Earned_On__c, 'Earned today');
        Assert.isNull(badges[0].PW_Given_By__c, 'A milestone gave it, not a person');
    }

    @IsTest
    static void evaluateAwardsGivesNewMilestonesAndBadgesAndThanksEach() {
        System.runAs(coordinator()) {
            PW_Badge__c halfCentury = badge('Half Century');
            PW_Badge__c century = badge('Century');
            PW_Badge__c oneYearBadge = badge('One Year');
            PW_Milestone__c fifty = milestone('50 Hours', 'Hours', 50).put('PW_Badge__c', halfCentury.Id).insertOne();
            PW_Milestone__c hundred = milestone('100 Hours', 'Hours', 100).put('PW_Badge__c', century.Id).insertOne();
            PW_Milestone__c oneYear = milestone('One Year', 'Years', 1).put('PW_Badge__c', oneYearBadge.Id).insertOne();
            milestone('500 Hours', 'Hours', 500).insertOne();
            milestone('First Shift', 'First Shift', 1).insertOne();
            PW_TestDataFactoryRecognition.milestone()
                .put('Name', 'Retired')
                .put('PW_Milestone_Type__c', 'Hours')
                .put('PW_Threshold__c', 1)
                .put('PW_Active__c', false)
                .insertOne();
            Contact ana = PW_TestDataFactory.contact()
                .put('FirstName', 'Ana')
                .put('LastName', 'Ruiz')
                .put('PW_Volunteer_Since__c', Date.today().addYears(-1))
                .insertOne();
            PW_TestDataFactoryRecognition.volunteerMilestone()
                .withContact(ana.Id)
                .withMilestone(fifty.Id)
                .put('PW_Reached_On__c', Date.today().addMonths(-2))
                .insertOne();
            PW_RecognitionAwardsDoubles.installHours(
                new PW_RecognitionAwardsDoubles.Hours().totals(new List<Id>{ ana.Id }, 104, 12)
            );
            PW_RecognitionAwardsDoubles.Sender sender = PW_RecognitionAwardsDoubles.installSender();

            Test.startTest();
            List<PW_AwardResultDto> results = service().evaluateAwards(new List<Id>{ ana.Id, ana.Id, null });
            Test.stopTest();

            assertAnaReachedAndEarned(ana.Id);

            Assert.areEqual(1, results.size(), 'One result for Ana');
            Assert.areEqual(3, results[0].milestoneIds.size(), 'Three new milestones');
            Assert.isTrue(
                new Set<Id>(results[0].milestoneIds).containsAll(new Set<Id>{ hundred.Id, oneYear.Id }),
                'Lists 100 Hours and One Year'
            );
            Assert.isTrue(
                new Set<Id>(results[0].badgeIds).equals(new Set<Id>{ century.Id, oneYearBadge.Id }),
                'Lists both badges'
            );
            Assert.areEqual(3, sender.sent.size(), 'One thank-you per new milestone');
            Assert.areEqual('PW_Milestone_Reached', sender.sent[0].templateKey, 'The milestone reached email');
            Assert.areEqual(ana.Id, sender.sent[0].contactId, 'Sent to Ana');
            Assert.isNotNull(sender.sent[0].relatedRecordId, 'Related to the Volunteer Milestone');
        }
    }

    @IsTest
    static void evaluateAwardsNeverGivesTheSameMilestoneTwice() {
        System.runAs(coordinator()) {
            PW_Badge__c century = badge('Century');
            PW_Milestone__c hundred = milestone('100 Hours', 'Hours', 100).put('PW_Badge__c', century.Id).insertOne();
            Contact ana = PW_TestDataFactory.contact().insertOne();
            PW_TestDataFactoryRecognition.volunteerMilestone()
                .withContact(ana.Id)
                .withMilestone(hundred.Id)
                .insertOne();
            PW_TestDataFactoryRecognition.volunteerBadge().withContact(ana.Id).withBadge(century.Id).insertOne();
            PW_RecognitionAwardsDoubles.installHours(
                new PW_RecognitionAwardsDoubles.Hours().totals(new List<Id>{ ana.Id }, 130, 20)
            );
            PW_RecognitionAwardsDoubles.Sender sender = PW_RecognitionAwardsDoubles.installSender();

            Test.startTest();
            List<PW_AwardResultDto> results = service().evaluateAwards(new List<Id>{ ana.Id });
            Test.stopTest();

            Assert.areEqual(1, reachedBy(new Set<Id>{ ana.Id }).size(), 'Still one 100 Hours');
            Assert.areEqual(1, badgesOf(new Set<Id>{ ana.Id }).size(), 'Still one Century');
            Assert.isTrue(results[0].milestoneIds.isEmpty(), 'No new milestones');
            Assert.isTrue(results[0].badgeIds.isEmpty(), 'No new badges');
            Assert.isTrue(sender.sent.isEmpty(), 'No email');
        }
    }

    @IsTest
    static void evaluateAwardsRefusesMoreThan200AndAnswersNothingForNone() {
        System.runAs(coordinator()) {
            List<Id> people = idsOf(PW_TestDataFactory.contact().insertMany(201));
            PW_Exception refused;
            Test.startTest();
            try {
                service().evaluateAwards(people);
            } catch (PW_Exception error) {
                refused = error;
            }
            Test.stopTest();
            assertRefused('PW_Error_Too_Many', refused);
            Assert.isTrue(service().evaluateAwards(null).isEmpty(), 'Nobody asked, nothing given');
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Volunteer_Milestone__c], 'Nothing reached');
        }
    }

    @IsTest
    static void evaluateAwardsFor200PeopleStaysWithinBudget() {
        System.runAs(coordinator()) {
            PW_Badge__c century = badge('Century');
            milestone('100 Hours', 'Hours', 100).put('PW_Badge__c', century.Id).insertOne();
            List<Id> people = idsOf(PW_TestDataFactory.contact().insertMany(200));
            PW_RecognitionAwardsDoubles.installHours(new PW_RecognitionAwardsDoubles.Hours().totals(people, 120, 15));
            PW_RecognitionAwardsDoubles.Sender sender = PW_RecognitionAwardsDoubles.installSender();

            Test.startTest();
            List<PW_AwardResultDto> results = service().evaluateAwards(people);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'A result each');
            Assert.areEqual(200, reachedBy(new Set<Id>(people)).size(), 'Each reached 100 Hours');
            Assert.areEqual(200, badgesOf(new Set<Id>(people)).size(), 'Each earned Century');
            Assert.areEqual(200, sender.sent.size(), 'A thank-you each');
            Assert.isTrue(queries <= 6, 'At most 6 queries, was ' + queries);
            Assert.isTrue(statements <= 4, 'At most 4 DML statements, was ' + statements);
            Assert.isTrue(cpu <= 3000, 'At most 3000 ms CPU, was ' + cpu);
        }
    }

    @IsTest
    static void saveMilestoneSetsTheTypeFromTheOneThreshold() {
        System.runAs(coordinator()) {
            PW_MilestoneDraftDto draft = new PW_MilestoneDraftDto();
            draft.name = ' 100 Hours ';
            draft.thresholdHours = 100;
            draft.emailCertificate = true;

            Test.startTest();
            PW_MilestoneViewDto saved = service().saveMilestone(draft);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            PW_MilestoneDraftDto shifts = new PW_MilestoneDraftDto();
            shifts.name = '25 Shifts';
            shifts.thresholdShifts = 25;
            PW_MilestoneViewDto shiftView = service().saveMilestone(shifts);
            PW_MilestoneDraftDto years = new PW_MilestoneDraftDto();
            years.milestoneId = saved.milestoneId;
            years.name = 'Five Years';
            years.thresholdYears = 5;
            years.emailCertificate = false;
            PW_MilestoneViewDto yearView = service().saveMilestone(years);
            Test.stopTest();

            Assert.areEqual('100 Hours', saved.name, 'The name, trimmed');
            Assert.areEqual(100, saved.thresholdHours, 'Counted in hours');
            Assert.isTrue(queries <= 1 && statements <= 1, 'Within 1 SOQL and 1 DML');
            Assert.areEqual(25, shiftView.thresholdShifts, 'Counted in shifts');
            Assert.areEqual(5, yearView.thresholdYears, 'Counted in years');
            Assert.areEqual(saved.milestoneId, yearView.milestoneId, 'The same milestone was changed');
            List<PW_Milestone__c> rows = [
                SELECT Name, PW_Milestone_Type__c, PW_Threshold__c, PW_Email_Award__c, PW_Active__c
                FROM PW_Milestone__c
                ORDER BY Name
            ];
            Assert.areEqual(2, rows.size(), 'Two milestones');
            Assert.areEqual('Shifts', rows[0].PW_Milestone_Type__c, '25 Shifts counts shifts');
            Assert.isFalse(rows[0].PW_Email_Award__c, 'No certificate unless asked');
            Assert.areEqual('Years', rows[1].PW_Milestone_Type__c, 'Five Years counts years');
            Assert.areEqual(5, rows[1].PW_Threshold__c, 'Reached at 5');
            Assert.isTrue(rows[1].PW_Active__c, 'Active');
        }
    }

    @IsTest
    static void saveMilestoneRefusesBadDrafts() {
        System.runAs(coordinator()) {
            Map<String, PW_MilestoneDraftDto> drafts = new Map<String, PW_MilestoneDraftDto>();
            drafts.put('none', draftOf('Big Helper', null, null));
            drafts.put('two', draftOf('Big Helper', 10, 5));
            drafts.put('blank', draftOf('', 10, null));
            drafts.put('fraction', draftOf('Half', 10.5, null));
            drafts.put('zero', draftOf('Zero', 0, null));
            drafts.put('notMilestone', draftOf('Wrong Id', 10, null));
            drafts.get('notMilestone').milestoneId = UserInfo.getUserId();
            Map<String, String> expected = new Map<String, String>{
                'none' => 'PW_Error_Rec_No_Threshold',
                'two' => 'PW_Error_Rec_No_Threshold',
                'blank' => 'PW_Error_Validation',
                'fraction' => 'PW_Error_Validation',
                'zero' => 'PW_Error_Validation',
                'notMilestone' => 'PW_Error_Validation'
            };
            Test.startTest();
            for (String key : drafts.keySet()) {
                PW_Exception refused;
                try {
                    service().saveMilestone(drafts.get(key));
                } catch (PW_Exception error) {
                    refused = error;
                }
                assertRefused(expected.get(key), refused);
            }
            Test.stopTest();
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Milestone__c], 'No milestone is saved');
        }
    }

    private static PW_MilestoneDraftDto draftOf(String name, Decimal hours, Integer shifts) {
        PW_MilestoneDraftDto draft = new PW_MilestoneDraftDto();
        draft.name = name;
        draft.thresholdHours = hours;
        draft.thresholdShifts = shifts;
        return draft;
    }

    @IsTest
    static void saveMilestoneChangesNothingWithoutAPortwoodPermissionSet() {
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            PW_Exception refused;
            Test.startTest();
            try {
                service().saveMilestone(draftOf('100 Hours', 100, null));
            } catch (PW_Exception error) {
                refused = error;
            }
            Test.stopTest();
            Assert.isNotNull(refused, 'The call is refused');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Milestone__c], 'No milestone is saved');
    }

    @IsTest
    static void listMilestonesShowsActiveMilestonesWithTheirThresholds() {
        System.runAs(coordinator()) {
            milestone('10 Hours', 'Hours', 10).insertOne();
            milestone('100 Hours', 'Hours', 100).insertOne();
            milestone('25 Shifts', 'Shifts', 25).insertOne();
            PW_TestDataFactoryRecognition.milestone().put('Name', 'Old').put('PW_Active__c', false).insertOne();

            Test.startTest();
            List<PW_MilestoneViewDto> views = service().listMilestones();
            Test.stopTest();

            Assert.areEqual(3, views.size(), 'Three active milestones');
            Assert.areEqual(10, views[0].thresholdHours, '10 Hours first');
            Assert.areEqual(100, views[1].thresholdHours, 'Then 100 Hours');
            Assert.areEqual(25, views[2].thresholdShifts, '25 Shifts counts shifts');
            for (PW_MilestoneViewDto view : views) {
                Assert.isNull(view.reachedOn, 'The list is not about one volunteer');
            }
        }
    }

    @IsTest
    static void awardBadgeGivesItToEachPersonAndReportsTheMissing() {
        Contact gone = PW_TestDataFactory.contact().insertOne();
        Id goneId = gone.Id;
        delete gone;
        User staff = coordinator();
        System.runAs(staff) {
            PW_Badge__c hero = badge('Food Rescue Hero');
            Contact ana = PW_TestDataFactory.contact().put('FirstName', 'Ana').insertOne();
            Contact ben = PW_TestDataFactory.contact().put('FirstName', 'Ben').insertOne();
            Contact cam = PW_TestDataFactory.contact().put('FirstName', 'Cam').insertOne();
            PW_Volunteer_Badge__c camHas = PW_TestDataFactoryRecognition.volunteerBadge()
                .withContact(cam.Id)
                .withBadge(hero.Id)
                .insertOne();

            Test.startTest();
            List<PW_RecordResultDto> results = service()
                .awardBadge(hero.Id, new List<Id>{ ana.Id, ben.Id, cam.Id, goneId });
            Test.stopTest();

            Assert.areEqual(4, results.size(), 'A result per person asked');
            Assert.isTrue(results[0].success && results[1].success, 'Ana and Ben got it');
            Assert.areEqual(camHas.Id, results[2].recordId, 'Cam keeps the one Cam had');
            Assert.isFalse(results[3].success, 'The deleted person did not');
            Assert.areEqual('PW_Error_Not_Found', results[3].errorKey, 'Not found');
            List<PW_Volunteer_Badge__c> given = badgesOf(new Set<Id>{ ana.Id, ben.Id });
            Assert.areEqual(2, given.size(), 'Two new badges');
            Assert.areEqual(staff.Id, given[0].PW_Given_By__c, 'Given by the coordinator');
            Assert.areEqual(Date.today(), given[0].PW_Earned_On__c, 'Earned today');
            Assert.areEqual(
                results[0].recordId,
                [SELECT Id FROM PW_Volunteer_Badge__c WHERE PW_Contact__c = :ana.Id].Id,
                'The new Volunteer Badge Id'
            );
        }
    }

    @IsTest
    static void awardBadgeRefusesAGoneBadgeAndTooManyPeople() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.contact().insertOne();
            PW_Badge__c old = badge('Old Badge');
            Id oldId = old.Id;
            delete old;
            List<Id> many = idsOf(PW_TestDataFactory.contact().insertMany(201));
            Map<String, PW_Exception> refused = new Map<String, PW_Exception>();
            Test.startTest();
            try {
                service().awardBadge(oldId, new List<Id>{ ana.Id });
            } catch (PW_Exception error) {
                refused.put('gone', error);
            }
            try {
                service().awardBadge(oldId, many);
            } catch (PW_Exception error) {
                refused.put('many', error);
            }
            Test.stopTest();
            assertRefused('PW_Error_Not_Found', refused.get('gone'));
            assertRefused('PW_Error_Too_Many', refused.get('many'));
            Assert.areEqual(0, badgesOf(new Set<Id>{ ana.Id }).size(), 'Ana has no badge');
        }
    }

    @IsTest
    static void awardBadgeTo200PeopleStaysWithinBudget() {
        System.runAs(coordinator()) {
            PW_Badge__c hero = badge('Food Rescue Hero');
            List<Id> people = idsOf(PW_TestDataFactory.contact().insertMany(200));

            Test.startTest();
            List<PW_RecordResultDto> results = service().awardBadge(hero.Id, people);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'A result each');
            for (PW_RecordResultDto result : results) {
                Assert.isTrue(result.success, 'Each one got it');
            }
            Assert.areEqual(200, badgesOf(new Set<Id>(people)).size(), 'Each has the badge');
            Assert.isTrue(queries <= 2, 'At most 2 queries, was ' + queries);
            Assert.isTrue(statements <= 1, 'At most 1 DML statement, was ' + statements);
            Assert.isTrue(cpu <= 500, 'At most 500 ms CPU, was ' + cpu);
        }
    }

    @IsTest
    static void markThankedChangesNothingForNoIds() {
        System.runAs(coordinator()) {
            Test.startTest();
            PW_RecognitionAwardsSystem.markThanked(new Set<Id>());
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(0, statements, 'No DML for nothing to mark');
        }
    }
}
