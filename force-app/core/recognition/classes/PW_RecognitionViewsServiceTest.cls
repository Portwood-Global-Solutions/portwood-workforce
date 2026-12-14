/**
 * Tests for the staff half of PW_RecognitionViewsService (REC-002): Volunteer 360 recognition,
 * recent awards, and milestones reached in a year. The portal half is in
 * PW_RecognitionViewsSystemTest.
 */
@IsTest(testFor='ApexClass:PW_RecognitionViewsService')
private class PW_RecognitionViewsServiceTest {
    private static PW_IRecognitionViewsService service() {
        return PW_RecognitionServices.views();
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_Milestone__c hoursMilestone(String name, Integer hours) {
        return PW_TestDataFactoryRecognition.milestone()
            .put('Name', name)
            .put('PW_Milestone_Type__c', 'Hours')
            .put('PW_Threshold__c', hours)
            .put('PW_Active__c', true)
            .insertOne();
    }

    private static PW_TestDataFactoryRecognition.VolunteerMilestoneBuilder reaching(
        Id contactId,
        Id milestoneId,
        Date reachedOn
    ) {
        return PW_TestDataFactoryRecognition.volunteerMilestone()
            .withContact(contactId)
            .withMilestone(milestoneId)
            .put('PW_Reached_On__c', reachedOn);
    }

    private static PW_Volunteer_Milestone__c reached(Id contactId, Id milestoneId, Date reachedOn) {
        return reaching(contactId, milestoneId, reachedOn).insertOne();
    }

    private static PW_Volunteer_Badge__c earned(Id contactId, String badgeName, Date earnedOn) {
        PW_Badge__c badge = PW_TestDataFactoryRecognition.badge()
            .put('Name', badgeName)
            .put('PW_Icon_Name__c', 'trophy')
            .insertOne();
        return PW_TestDataFactoryRecognition.volunteerBadge()
            .withContact(contactId)
            .withBadge(badge.Id)
            .put('PW_Earned_On__c', earnedOn)
            .insertOne();
    }

    @IsTest
    static void getRecognitionListsMilestonesBadgesAndTheNextOne() {
        User staff = coordinator();
        System.runAs(staff) {
            Contact ana = PW_TestDataFactory.contact()
                .put('FirstName', 'Ana')
                .put('LastName', 'Ruiz')
                .put('PW_Lifetime_Hours__c', 104)
                .insertOne();
            PW_Milestone__c fifty = hoursMilestone('50 Hours', 50);
            PW_Milestone__c hundred = hoursMilestone('100 Hours', 100);
            hoursMilestone('250 Hours', 250);
            reached(ana.Id, fifty.Id, Date.today().addMonths(-3));
            reached(ana.Id, hundred.Id, Date.today().addDays(-7));
            earned(ana.Id, 'Half Century', Date.today().addMonths(-3));
            earned(ana.Id, 'Century', Date.today().addDays(-7));

            Test.startTest();
            PW_RecognitionSummaryDto summary = service().getRecognition(ana.Id);
            Test.stopTest();

            Assert.areEqual(ana.Id, summary.contactId, 'The summary is for Ana');
            Assert.areEqual(2, summary.milestones.size(), 'Ana reached two milestones');
            Assert.areEqual('50 Hours', summary.milestones[0].name, 'Oldest milestone first');
            Assert.areEqual(50, summary.milestones[0].thresholdHours, 'An hours milestone shows its hours');
            Assert.areEqual(Date.today().addDays(-7), summary.milestones[1].reachedOn, 'Each milestone has its date');
            Assert.areEqual(2, summary.badges.size(), 'Ana earned two badges');
            Assert.areEqual('Half Century', summary.badges[0].name, 'Oldest badge first');
            Assert.areEqual('trophy', summary.badges[0].iconKey, 'Each badge has its icon');
            Assert.areEqual('250 Hours', summary.nextMilestoneName, 'The next hours milestone');
            Assert.areEqual(146, summary.hoursToNext, '250 less 104 hours');
        }
    }

    @IsTest
    static void getRecognitionShowsEveryMilestoneType() {
        System.runAs(coordinator()) {
            Contact person = PW_TestDataFactory.contact().insertOne();
            List<String> types = new List<String>{ 'Shifts', 'First Shift', 'Years' };
            for (String milestoneType : types) {
                PW_Milestone__c milestone = PW_TestDataFactoryRecognition.milestone()
                    .put('PW_Milestone_Type__c', milestoneType)
                    .put('PW_Threshold__c', 5)
                    .insertOne();
                reached(person.Id, milestone.Id, Date.today());
            }
            PW_RecognitionSummaryDto summary = service().getRecognition(person.Id);
            Assert.areEqual(5, summary.milestones[0].thresholdShifts, 'A shifts milestone shows its count');
            Assert.areEqual(1, summary.milestones[1].thresholdShifts, 'First Shift is one shift');
            Assert.areEqual(5, summary.milestones[2].thresholdYears, 'A years milestone shows its years');
            Assert.isNull(summary.nextMilestoneName, 'No hours milestone is left');
        }
    }

    @IsTest
    static void getRecognitionRefusesAMissingPerson() {
        System.runAs(coordinator()) {
            Id gone = PW_RestTestSupport.ids(1)[0];
            for (Id contactId : new List<Id>{ gone, null }) {
                try {
                    service().getRecognition(contactId);
                    Assert.fail('A missing person is refused');
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Not_Found', error.getLabelKey(), 'Refused as not found');
                }
            }
        }
    }

    @IsTest
    static void getRecognitionShowsNothingToAUserWithoutPortwoodAccess() {
        Contact ana = PW_TestDataFactory.contact().insertOne();
        earned(ana.Id, 'Century', Date.today());
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            try {
                service().getRecognition(ana.Id);
                Assert.fail('A user without Portwood access sees nothing');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Not_Found', error.getLabelKey(), 'Refused as not found');
            }
        }
    }

    @IsTest
    static void getRecognitionWith200AwardsStaysInsideItsBudget() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.contact().insertOne();
            PW_TestDataFactoryRecognition.volunteerMilestone().withContact(ana.Id).insertMany(100);
            PW_TestDataFactoryRecognition.volunteerBadge().withContact(ana.Id).insertMany(100);
            Test.startTest();
            PW_RecognitionSummaryDto summary = service().getRecognition(ana.Id);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(100, summary.milestones.size(), 'Every milestone is listed');
            Assert.areEqual(100, summary.badges.size(), 'Every badge is listed');
            Assert.isTrue(queries <= 4, 'At most 4 queries, used ' + queries);
            Assert.areEqual(0, statements, 'No DML');
        }
    }

    @IsTest
    static void listRecentAwardsKeepsToTheWindowNewestFirst() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.contact().put('LastName', 'Ruiz').insertOne();
            Contact ben = PW_TestDataFactory.contact().put('LastName', 'Cole').insertOne();
            reaching(ana.Id, hoursMilestone('100 Hours', 100).Id, Date.today().addDays(-2))
                .put('PW_Award_File_Id__c', 'not-a-file')
                .insertOne();
            earned(ana.Id, 'Century', Date.today().addDays(-1));
            earned(ben.Id, 'First Shift', Date.today().addDays(-10));

            Test.startTest();
            List<PW_RecentAwardDto> awards = service().listRecentAwards(7);
            Test.stopTest();

            Assert.areEqual(2, awards.size(), 'Only awards from the last 7 days');
            Assert.areEqual('Century', awards[0].awardName, 'Newest first');
            Assert.areEqual('100 Hours', awards[1].awardName, 'Then the milestone');
            Assert.areEqual(ana.Id, awards[1].contactId, 'Both are Ana\'s');
            Assert.isNull(awards[1].certificate, 'No certificate link without a readable file');
        }
    }

    @IsTest
    static void listRecentAwardsRefusesDaysOutsideOneTo90() {
        System.runAs(coordinator()) {
            for (Integer days : new List<Integer>{ 0, 91, null }) {
                try {
                    service().listRecentAwards(days);
                    Assert.fail('Days outside 1 to 90 are refused: ' + days);
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'Refused as a validation error');
                }
            }
        }
    }

    @IsTest
    static void listReachedMilestonesKeepsToTheYearAndCertificateChoice() {
        System.runAs(coordinator()) {
            List<Contact> people = PW_TestDataFactory.createContacts(3);
            Id hundred = hoursMilestone('100 Hours', 100).Id;
            Integer year = Date.today().year();
            reaching(people[0].Id, hundred, Date.newInstance(year, 1, 5))
                .put('PW_Award_File_Id__c', String.valueOf(PW_RestTestSupport.ids(1)[0]))
                .insertOne();
            PW_Volunteer_Milestone__c ben = reached(people[1].Id, hundred, Date.newInstance(year, 1, 6));
            reached(people[2].Id, hundred, Date.newInstance(year - 1, 12, 31));

            PW_ReachedMilestoneQueryDto query = new PW_ReachedMilestoneQueryDto();
            query.year = year;
            query.withoutCertificateOnly = true;
            Test.startTest();
            List<PW_ReachedMilestoneDto> withoutCertificate = service().listReachedMilestones(query);
            query.withoutCertificateOnly = false;
            List<PW_ReachedMilestoneDto> all = service().listReachedMilestones(query);
            Test.stopTest();

            Assert.areEqual(1, withoutCertificate.size(), 'Only Ben has no certificate');
            Assert.areEqual(ben.Id, withoutCertificate[0].volunteerMilestoneId, 'Ben\'s Volunteer Milestone');
            Assert.areEqual('100 Hours', withoutCertificate[0].milestoneName, 'With the milestone name');
            Assert.areEqual(2, all.size(), 'Ana and Ben, not last year\'s');
            Assert.areEqual(ben.Id, all[0].volunteerMilestoneId, 'Newest first');
        }
    }

    @IsTest
    static void listReachedMilestonesRefusesAMissingYear() {
        System.runAs(coordinator()) {
            for (
                PW_ReachedMilestoneQueryDto query : new List<PW_ReachedMilestoneQueryDto>{
                    null,
                    new PW_ReachedMilestoneQueryDto()
                }
            ) {
                try {
                    service().listReachedMilestones(query);
                    Assert.fail('A query with no year is refused');
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'Refused as a validation error');
                }
            }
        }
    }
}
