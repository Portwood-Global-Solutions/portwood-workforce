@IsTest(testFor='ApexClass:PW_GroupsGroupsSelector')
private class PW_GroupsGroupsSelectorTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    @IsTest
    static void readsGroupsWithMembersContactsAndWaivers() {
        System.runAs(coordinator()) {
            List<Contact> people = PW_TestDataFactory.contact().insertMany(2);
            PW_Volunteer_Group__c team = PW_TestDataFactoryPeople.volunteerGroup()
                .withLeader(people[0].Id)
                .insertMany(1)[0];
            PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(team.Id).withContact(people[0].Id).insertMany(1);
            PW_TestDataFactoryCompliance.waiverAcceptance().withContact(people[0].Id).withStatus('Valid').insertMany(1);
            PW_TestDataFactoryCompliance.waiverAcceptance()
                .withContact(people[1].Id)
                .withStatus('Valid')
                .withExpiresOn(Date.today().addDays(-1))
                .insertMany(1);
            PW_GroupsGroupsSelector selector = new PW_GroupsGroupsSelector();

            List<PW_Volunteer_Group__c> groups = selector.groupsWithMembers(new Set<Id>{ team.Id });
            Map<Id, Contact> contacts = selector.contactsById(new Map<Id, Contact>(people).keySet());
            Set<Id> current = selector.contactsWithCurrentWaiver(new Map<Id, Contact>(people).keySet());

            Assert.areEqual(1, groups.size(), 'The group should be read');
            Assert.areEqual(1, groups[0].PW_Members__r.size(), 'Its member should come with it');
            Assert.areEqual(2, contacts.size(), 'Both Contacts should be read');
            Assert.areEqual(new Set<Id>{ people[0].Id }, current, 'Only the unexpired Valid waiver is current');
            Assert.isTrue(selector.contactsWithCurrentWaiver(new Set<Id>()).isEmpty(), 'No Contacts means no waivers');
        }
    }

    @IsTest
    static void aUserWithoutWaiverAccessSeesNoCurrentWaivers() {
        Contact person = PW_TestDataFactory.contact().insertMany(1)[0];
        PW_TestDataFactoryCompliance.waiverAcceptance().withContact(person.Id).withStatus('Valid').insertMany(1);
        User chapterCoordinator = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Chapter_Coordinator' }
        );
        System.runAs(chapterCoordinator) {
            Assert.isTrue(
                new PW_GroupsGroupsSelector().contactsWithCurrentWaiver(new Set<Id>{ person.Id }).isEmpty(),
                'A user who cannot read waivers should see none as current'
            );
        }
    }
}
