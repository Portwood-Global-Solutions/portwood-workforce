@IsTest(testFor='ApexClass:PW_GroupsDirectorySelector')
private class PW_GroupsDirectorySelectorTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    @IsTest
    static void readsPagesInEachOrderAfterAnAnchor() {
        System.runAs(coordinator()) {
            List<PW_Volunteer_Group__c> groups = PW_TestDataFactoryPeople.volunteerGroup().insertMany(3);
            Contact busy = PW_TestDataFactory.contact().put('PW_Hours_This_Year__c', 4).insertMany(1)[0];
            PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(groups[0].Id).withContact(busy.Id).insertMany(1);
            PW_GroupsDirectorySelector selector = new PW_GroupsDirectorySelector();

            PW_Volunteer_Group__c anchor = selector.anchorOf(groups[0].Id);
            List<PW_Volunteer_Group__c> byName = selector.byName(null);
            List<PW_Volunteer_Group__c> largest = selector.byLargest(null);

            Assert.areEqual(groups[0].Id, anchor.Id, 'The anchor should be read');
            Assert.areEqual(1, anchor.PW_Member_Count__c, 'The anchor should bring its member count');
            Assert.areEqual(3, byName.size(), 'The first page should hold every active group');
            Assert.areEqual(groups[0].Id, largest[0].Id, 'The group with a member should be largest');
            Assert.isNull(
                largest[0].PW_Hours_This_Year__c,
                'The group brings its own Hours This Year, not its members'
            );
            Assert.areEqual(3, selector.byNewest(null).size(), 'Newest should list every active group');
            Assert.areEqual(2, selector.byLargest(anchor).size(), 'Two groups come after the largest');
            Assert.isNull(selector.anchorOf(busy.Id), 'An Id that is not a group finds no anchor');
        }
    }

    @IsTest
    static void readsOneGroupWithItsMembersAndWaivers() {
        System.runAs(coordinator()) {
            Contact maria = PW_TestDataFactory.contact().insertMany(1)[0];
            PW_Volunteer_Group__c team = PW_TestDataFactoryPeople.volunteerGroup()
                .withLeader(maria.Id)
                .insertMany(1)[0];
            PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(team.Id).withContact(maria.Id).insertMany(1);
            PW_TestDataFactoryCompliance.waiverAcceptance().withContact(maria.Id).withStatus('Valid').insertMany(1);
            PW_GroupsDirectorySelector selector = new PW_GroupsDirectorySelector();

            PW_Volunteer_Group__c found = selector.groupWithMembers(team.Id);

            Assert.areEqual(1, found.PW_Members__r.size(), 'The member should come with the group');
            Assert.areEqual(maria.Id, found.PW_Members__r[0].PW_Contact__c, 'The member should be Maria');
            Assert.areEqual(
                new Set<Id>{ maria.Id },
                selector.contactsWithCurrentWaiver(new Set<Id>{ maria.Id }),
                'Maria has a current waiver'
            );
            Assert.isNull(selector.groupWithMembers(maria.Id), 'An Id that is not a group finds nothing');
        }
    }
}
