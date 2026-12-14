@IsTest(testFor='ApexClass:PW_GroupsGroupsSystem')
private class PW_GroupsGroupsSystemTest {
    private static User noAccess() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    @IsTest
    static void readsOnlyTheLeadersActiveGroup() {
        Contact leader = PW_TestDataFactory.contact().insertMany(1)[0];
        PW_Volunteer_Group__c team = PW_TestDataFactoryPeople.volunteerGroup().withLeader(leader.Id).insertMany(1)[0];
        PW_TestDataFactoryPeople.volunteerGroup().withLeader(leader.Id).put('PW_Active__c', false).insertMany(1);
        PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(team.Id).withContact(leader.Id).insertMany(1);
        Contact stranger = PW_TestDataFactory.contact().insertMany(1)[0];
        System.runAs(noAccess()) {
            PW_Volunteer_Group__c found = PW_GroupsGroupsSystem.groupLedBy(leader.Id);
            Assert.areEqual(team.Id, found.Id, 'The active group should be found without object access');
            Assert.areEqual(leader.Id, found.PW_Leader__r.Id, 'The leader should come with it');
            Assert.areEqual(1, found.PW_Members__r.size(), 'Its members should come with it');
            Assert.isNull(PW_GroupsGroupsSystem.groupLedBy(stranger.Id), 'Someone who leads nothing gets no group');
        }
    }

    @IsTest
    static void scopesContactsToTheLeadersWardsAndHousehold() {
        Account household = PW_TestDataFactory.account().insertMany(1)[0];
        Contact leader = PW_TestDataFactory.contact().put('AccountId', household.Id).insertMany(1)[0];
        Contact ward = PW_TestDataFactory.contact().put('PW_Guardian__c', leader.Id).insertMany(1)[0];
        Contact sibling = PW_TestDataFactory.contact().put('AccountId', household.Id).insertMany(1)[0];
        Contact stranger = PW_TestDataFactory.contact().insertMany(1)[0];
        Set<Id> asked = new Set<Id>{ ward.Id, sibling.Id, stranger.Id };
        System.runAs(noAccess()) {
            Assert.areEqual(
                new Set<Id>{ ward.Id, sibling.Id },
                PW_GroupsGroupsSystem.contactsInLeaderScope(asked, leader.Id, household.Id).keySet(),
                'A household manager may add wards and household members'
            );
            Assert.areEqual(
                new Set<Id>{ ward.Id },
                PW_GroupsGroupsSystem.contactsInLeaderScope(asked, leader.Id, null).keySet(),
                'Without a managed household only wards are in scope'
            );
        }
    }

    @IsTest
    static void writesAndDeletesMembersWithoutObjectAccess() {
        Contact leader = PW_TestDataFactory.contact().insertMany(1)[0];
        PW_Volunteer_Group__c team = PW_TestDataFactoryPeople.volunteerGroup().withLeader(leader.Id).insertMany(1)[0];
        PW_TestDataFactoryCompliance.waiverAcceptance().withContact(leader.Id).withStatus('Valid').insertMany(1);
        System.runAs(noAccess()) {
            Contact added = new Contact(LastName = 'Added');
            PW_GroupsGroupsSystem.insertContacts(new List<Contact>{ added });
            PW_GroupsGroupsSystem.insertContacts(new List<Contact>());
            PW_Group_Member__c member = new PW_Group_Member__c(
                PW_Volunteer_Group__c = team.Id,
                PW_Contact__c = added.Id
            );
            PW_GroupsGroupsSystem.insertMembers(new List<PW_Group_Member__c>{ member });
            PW_GroupsGroupsSystem.insertMembers(new List<PW_Group_Member__c>());
            Assert.areEqual(
                1,
                PW_GroupsGroupsSystem.membersById(new Set<Id>{ member.Id }).size(),
                'The member should be saved'
            );
            Assert.areEqual(
                new Set<Id>{ leader.Id },
                PW_GroupsGroupsSystem.contactsWithCurrentWaiver(new Set<Id>{ leader.Id, added.Id }),
                'The leader has a current waiver'
            );
            Assert.isTrue(
                PW_GroupsGroupsSystem.contactsWithCurrentWaiver(new Set<Id>()).isEmpty(),
                'No Contacts means no waivers'
            );
            PW_GroupsGroupsSystem.deleteMember(member);
            Assert.isTrue(
                PW_GroupsGroupsSystem.membersById(new Set<Id>{ member.Id }).isEmpty(),
                'The member should be gone'
            );
        }
    }
}
