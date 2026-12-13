/**
 * Tests for PW_RecognitionAwardsSelector (REC-001): what each query returns, and that user mode hides
 * records from a user without Portwood access.
 */
@IsTest(testFor='ApexClass:PW_RecognitionAwardsSelector')
private class PW_RecognitionAwardsSelectorTest {
    @IsTest
    static void readsWhatThePeopleAlreadyHave() {
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            PW_Badge__c century = PW_TestDataFactoryRecognition.badge().put('PW_Active__c', true).insertOne();
            PW_Milestone__c hundred = PW_TestDataFactoryRecognition.milestone()
                .put('Name', '100 Hours')
                .put('PW_Badge__c', century.Id)
                .put('PW_Active__c', true)
                .insertOne();
            Contact ana = PW_TestDataFactory.contact().put('FirstName', 'Ana').put('LastName', 'Ruiz').insertOne();
            Contact ben = PW_TestDataFactory.contact().insertOne();
            PW_Volunteer_Milestone__c reached = PW_TestDataFactoryRecognition.volunteerMilestone()
                .withContact(ana.Id)
                .withMilestone(hundred.Id)
                .insertOne();
            PW_TestDataFactoryRecognition.volunteerBadge().withContact(ana.Id).withBadge(century.Id).insertOne();
            Set<Id> both = new Set<Id>{ ana.Id, ben.Id };
            PW_RecognitionAwardsSelector selector = new PW_RecognitionAwardsSelector();

            Test.startTest();
            List<Contact> people = selector.people(both);
            List<PW_Milestone__c> active = selector.activeMilestones();
            List<PW_Volunteer_Milestone__c> had = selector.reachedBy(both);
            List<PW_Volunteer_Badge__c> earned = selector.earnedBy(both);
            List<Contact> withBadge = selector.peopleWithBadge(both, century.Id);
            List<PW_Volunteer_Milestone__c> forFiles = selector.forCertificates(new Set<Id>{ reached.Id });
            Test.stopTest();

            Assert.areEqual(2, people.size(), 'Both people');
            Assert.areEqual(century.Id, active[0].PW_Badge__c, 'The milestone with its badge');
            Assert.isTrue(active[0].PW_Badge__r.PW_Active__c, 'The badge is active');
            Assert.areEqual(1, had.size(), 'Ana reached one milestone');
            Assert.areEqual(1, earned.size(), 'Ana earned one badge');
            Assert.areEqual(century.Id, selector.activeBadge(century.Id).Id, 'The active badge');
            Map<Id, Contact> byId = new Map<Id, Contact>(withBadge);
            Assert.areEqual(1, byId.get(ana.Id).PW_Badges__r.size(), 'Ana already has it');
            Assert.isTrue(byId.get(ben.Id).PW_Badges__r.isEmpty(), 'Ben does not');
            Assert.areEqual('Ruiz', forFiles[0].PW_Contact__r.LastName, 'The person name');
            Assert.areEqual('100 Hours', forFiles[0].PW_Milestone__r.Name, 'The milestone name');
        }
    }

    @IsTest
    static void userModeHidesMilestonesFromAUserWithoutAccess() {
        PW_TestDataFactoryRecognition.milestone().put('PW_Active__c', true).insertOne();
        PW_Badge__c badge = PW_TestDataFactoryRecognition.badge().put('PW_Active__c', true).insertOne();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            Boolean refused = false;
            Boolean badgeRefused = false;
            Test.startTest();
            try {
                new PW_RecognitionAwardsSelector().activeMilestones();
            } catch (QueryException error) {
                refused = true;
            }
            try {
                new PW_RecognitionAwardsSelector().activeBadge(badge.Id);
            } catch (QueryException error) {
                badgeRefused = true;
            }
            Test.stopTest();
            Assert.isTrue(refused, 'A user without Portwood access cannot read milestones');
            Assert.isTrue(badgeRefused, 'Nor badges');
        }
    }
}
