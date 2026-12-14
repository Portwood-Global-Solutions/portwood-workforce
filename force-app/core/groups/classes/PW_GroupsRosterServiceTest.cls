@IsTest(testFor='ApexClass:PW_GroupsRosterService, ApexClass:PW_GroupsRosterSelector, ApexClass:PW_GroupsRosterPlan')
private class PW_GroupsRosterServiceTest {
    private static final String NEEDS_GUARDIAN = 'PW_Error_Grp_Minor_Needs_Guardian';
    private static final String NOT_FOUND = 'PW_Error_Not_Found';
    private static final String TOO_MANY = 'PW_Error_Too_Many';
    private static final String ROLE_LEADER = 'Leader';
    private static final String ROLE_MEMBER = 'Member';
    private static final String ROLE_MINOR = 'Minor';
    private static final Integer BULK_SIZE = 200;

    private static final PW_GroupsRosterService SERVICE = new PW_GroupsRosterService();

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static User noAccess() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static Contact person(String firstName) {
        return PW_TestDataFactory.contact().put('FirstName', firstName).put('LastName', 'Rivera').insertMany(1)[0];
    }

    private static Contact child(String firstName) {
        return PW_TestDataFactory.contact()
            .withAge(9)
            .put('FirstName', firstName)
            .put('LastName', 'Rivera')
            .insertMany(1)[0];
    }

    private static PW_Volunteer_Group__c groupLedBy(Id leaderId) {
        return PW_TestDataFactoryPeople.volunteerGroup().withLeader(leaderId).insertMany(1)[0];
    }

    private static PW_Group_Member__c member(Id groupId, Id contactId, String role) {
        return PW_TestDataFactoryPeople.groupMember()
            .withVolunteerGroup(groupId)
            .withContact(contactId)
            .put('PW_Member_Type__c', role)
            .insertMany(1)[0];
    }

    private static Set<Id> stillThere(List<Id> memberIds) {
        return new Map<Id, PW_Group_Member__c>([SELECT Id FROM PW_Group_Member__c WHERE Id IN :memberIds]).keySet();
    }

    private static Id leaderOf(Id groupId) {
        return [SELECT PW_Leader__c FROM PW_Volunteer_Group__c WHERE Id = :groupId].PW_Leader__c;
    }

    @IsTest
    static void takesMembersOutKeepsTheirContactsAndClearsTheLeader() {
        System.runAs(coordinator()) {
            Contact pat = person('Pat');
            Contact ana = person('Ana');
            Contact ben = person('Ben');
            PW_Volunteer_Group__c team = groupLedBy(pat.Id);
            PW_Group_Member__c patMember = member(team.Id, pat.Id, ROLE_LEADER);
            PW_Group_Member__c anaMember = member(team.Id, ana.Id, ROLE_MEMBER);
            PW_Group_Member__c benMember = member(team.Id, ben.Id, ROLE_MEMBER);

            Test.startTest();
            List<PW_RecordResultDto> results = SERVICE.removeMembers(new List<Id>{ anaMember.Id, patMember.Id });
            Assert.isTrue(Limits.getQueries() <= 2, 'removeMembers should stay within 2 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'removeMembers should stay within 2 DML statements');
            Test.stopTest();

            Assert.areEqual(2, results.size(), 'One result per member');
            Assert.areEqual(anaMember.Id, results[0].recordId, 'Results keep the order asked');
            Assert.isTrue(results[0].success, 'Ana should be taken out');
            Assert.isTrue(results[1].success, 'Pat should be taken out');
            Assert.areEqual(
                new Set<Id>{ benMember.Id },
                stillThere(new List<Id>{ anaMember.Id, patMember.Id, benMember.Id }),
                'Only Ben should stay'
            );
            Assert.areEqual(
                3,
                [SELECT COUNT() FROM Contact WHERE Id IN :new List<Id>{ pat.Id, ana.Id, ben.Id }],
                'Contacts stay'
            );
            Assert.isNull(leaderOf(team.Id), 'Taking out the Leader clears the group Leader');
        }
    }

    @IsTest
    static void theLastAdultOfAGroupWithAMinorIsRefused() {
        System.runAs(coordinator()) {
            Contact maria = person('Maria');
            PW_Volunteer_Group__c family = groupLedBy(maria.Id);
            PW_Group_Member__c mariaMember = member(family.Id, maria.Id, ROLE_LEADER);
            member(family.Id, child('Leo').Id, ROLE_MINOR);

            Test.startTest();
            List<PW_RecordResultDto> results = SERVICE.removeMembers(new List<Id>{ mariaMember.Id });
            Test.stopTest();

            Assert.isFalse(results[0].success, 'Maria should be refused');
            Assert.areEqual(NEEDS_GUARDIAN, results[0].errorKey, 'The refusal names the guardian rule');
            Assert.areEqual(1, stillThere(new List<Id>{ mariaMember.Id }).size(), 'Maria is still a member');
            Assert.areEqual(maria.Id, leaderOf(family.Id), 'Maria still leads the group');
        }
    }

    @IsTest
    static void onlyTheLastAdultIsRefusedWhileTheOthersGoOut() {
        System.runAs(coordinator()) {
            Contact maria = person('Maria');
            PW_Volunteer_Group__c family = groupLedBy(maria.Id);
            PW_Group_Member__c mariaMember = member(family.Id, maria.Id, ROLE_LEADER);
            PW_Group_Member__c carlosMember = member(family.Id, person('Carlos').Id, ROLE_MEMBER);
            member(family.Id, child('Leo').Id, ROLE_MINOR);

            Test.startTest();
            List<PW_RecordResultDto> results = SERVICE.removeMembers(
                new List<Id>{ carlosMember.Id, mariaMember.Id, carlosMember.Id }
            );
            Test.stopTest();

            Assert.isTrue(results[0].success, 'Carlos goes out first');
            Assert.areEqual(NEEDS_GUARDIAN, results[1].errorKey, 'Maria is the last adult, so she stays');
            Assert.isTrue(results[2].success, 'Carlos asked twice gets the same answer twice');
            Assert.areEqual(
                new Set<Id>{ mariaMember.Id },
                stillThere(new List<Id>{ carlosMember.Id, mariaMember.Id }),
                'Only Maria should stay'
            );
        }
    }

    @IsTest
    static void theMinorAndTheLastAdultCanGoOutTogether() {
        System.runAs(coordinator()) {
            Contact maria = person('Maria');
            PW_Volunteer_Group__c family = groupLedBy(maria.Id);
            PW_Group_Member__c mariaMember = member(family.Id, maria.Id, ROLE_LEADER);
            PW_Group_Member__c leoMember = member(family.Id, child('Leo').Id, ROLE_MEMBER);

            Test.startTest();
            List<PW_RecordResultDto> results = SERVICE.removeMembers(new List<Id>{ mariaMember.Id, leoMember.Id });
            Test.stopTest();

            Assert.isTrue(results[0].success && results[1].success, 'No minor stays, so both go out');
            Assert.isTrue(stillThere(new List<Id>{ mariaMember.Id, leoMember.Id }).isEmpty(), 'Both are gone');
        }
    }

    @IsTest
    static void aMemberThatIsGoneAnswersNotFound() {
        System.runAs(coordinator()) {
            Contact pat = person('Pat');
            PW_Volunteer_Group__c team = groupLedBy(pat.Id);
            PW_Group_Member__c patMember = member(team.Id, pat.Id, ROLE_LEADER);
            Id goneId =
                PW_Group_Member__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                '000000000009';

            Test.startTest();
            List<PW_RecordResultDto> results = SERVICE.removeMembers(new List<Id>{ goneId, patMember.Id });
            Test.stopTest();

            Assert.areEqual(NOT_FOUND, results[0].errorKey, 'A missing member answers Not Found');
            Assert.isTrue(results[1].success, 'The rest still go out');
        }
    }

    @IsTest
    static void aUserWithoutAccessTakesNoOneOut() {
        PW_Group_Member__c patMember;
        System.runAs(coordinator()) {
            Contact pat = person('Pat');
            patMember = member(groupLedBy(pat.Id).Id, pat.Id, ROLE_LEADER);
        }
        List<PW_RecordResultDto> results;
        System.runAs(noAccess()) {
            Test.startTest();
            results = SERVICE.removeMembers(new List<Id>{ patMember.Id });
            Test.stopTest();
        }
        Assert.isFalse(results[0].success, 'The user takes no one out');
        Assert.areEqual(NOT_FOUND, results[0].errorKey, 'A hidden member answers Not Found');
        Assert.areEqual(1, stillThere(new List<Id>{ patMember.Id }).size(), 'Pat is still a member');
    }

    @IsTest
    static void moreThanTwoHundredIdsAreRefused() {
        System.runAs(coordinator()) {
            List<Id> memberIds = new List<Id>();
            for (Integer i = 0; i <= BULK_SIZE; i++) {
                memberIds.add(
                    PW_Group_Member__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                    String.valueOf(i).leftPad(12, '0')
                );
            }
            try {
                SERVICE.removeMembers(memberIds);
                Assert.fail('201 Ids should be refused');
            } catch (PW_Exception error) {
                Assert.areEqual(TOO_MANY, error.getLabelKey(), 'The refusal says too many');
            }
            Assert.isTrue(SERVICE.removeMembers(null).isEmpty(), 'No Ids give no results');
        }
    }

    @IsTest
    static void twoHundredMembersGoOutInOneCall() {
        System.runAs(coordinator()) {
            Contact pat = person('Pat');
            PW_Volunteer_Group__c team = groupLedBy(pat.Id);
            // The factory gives each member its own Contact.
            List<PW_Group_Member__c> members = PW_TestDataFactoryPeople.groupMember()
                .withVolunteerGroup(team.Id)
                .put('PW_Member_Type__c', ROLE_MEMBER)
                .insertMany(BULK_SIZE);
            List<Id> memberIds = new List<Id>(new Map<Id, PW_Group_Member__c>(members).keySet());

            Test.startTest();
            List<PW_RecordResultDto> results = SERVICE.removeMembers(memberIds);
            Assert.isTrue(Limits.getQueries() <= 2, 'removeMembers should stay within 2 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'removeMembers should stay within 2 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 1000, 'removeMembers should stay within 1000 ms of CPU');
            Test.stopTest();

            Integer taken = 0;
            for (PW_RecordResultDto result : results) {
                taken += result.success ? 1 : 0;
            }
            Assert.areEqual(BULK_SIZE, taken, 'All 200 should be taken out');
            Assert.isTrue(stillThere(memberIds).isEmpty(), 'None of the 200 should stay');
            Assert.areEqual(pat.Id, leaderOf(team.Id), 'Pat still leads the group');
        }
    }

    @IsTest
    static void theRegistryHandsOutTheRosterService() {
        System.runAs(coordinator()) {
            Assert.isInstanceOfType(
                PW_GroupsServices.roster(),
                PW_GroupsRosterService.class,
                'The Roster part should be this service, not the stub'
            );
        }
    }
}
