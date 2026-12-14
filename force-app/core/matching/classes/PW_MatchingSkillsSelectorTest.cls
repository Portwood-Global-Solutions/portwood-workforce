@IsTest(testFor='ApexClass:PW_MatchingSkillsSelector')
private class PW_MatchingSkillsSelectorTest {
    private static User userWith(List<String> access) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', access);
    }

    private static Contact personOwnedBy(Id ownerId) {
        return PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{ new Map<SObjectField, Object>{ Contact.OwnerId => ownerId } }
        )[0];
    }

    @IsTest
    static void readsOnePersonsSkillsAndAvailabilityInUserMode() {
        User staff = userWith(new List<String>{ 'PW_Coordinator' });
        Contact ava = personOwnedBy(staff.Id);
        Contact ben = personOwnedBy(staff.Id);
        PW_TestDataFactoryPeople.volunteerSkill().withContact(ava.Id).insertOne();
        PW_TestDataFactoryPeople.volunteerSkill().withContact(ben.Id).insertOne();
        PW_TestDataFactoryPeople.availability().withContact(ava.Id).insertMany(2);
        Contact hidden = personOwnedBy(UserInfo.getUserId());

        System.runAs(staff) {
            PW_MatchingSkillsSelector selector = new PW_MatchingSkillsSelector();
            Assert.isTrue(selector.canSeePerson(ava.Id), 'The coordinator sees Ava');
            Assert.areEqual(1, selector.selectSkills(ava.Id).size(), 'Only Ava\'s skill');
            Assert.areEqual(2, selector.selectAvailability(ava.Id).size(), 'Ava\'s two slots');
            Assert.isFalse(selector.canSeePerson(hidden.Id), 'A person the user cannot see');
        }
    }

    @IsTest
    static void readsNothingTheUserMayNotRead() {
        User lead = userWith(new List<String>{ 'PW_Event_Staff' });
        Contact ava = personOwnedBy(lead.Id);
        PW_TestDataFactoryPeople.volunteerSkill().withContact(ava.Id).insertOne();

        System.runAs(lead) {
            PW_MatchingSkillsSelector selector = new PW_MatchingSkillsSelector();
            Assert.isTrue(selector.selectSkills(ava.Id).isEmpty(), 'Event staff cannot read volunteer skills');
            Assert.isTrue(selector.selectAvailability(ava.Id).isEmpty(), 'Event staff cannot read availability');
        }
    }

    @IsTest
    static void refusesAUserWhoCannotReadPeople() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        System.runAs(userWith(new List<String>())) {
            try {
                new PW_MatchingSkillsSelector().canSeePerson(ava.Id);
                Assert.fail('A user who cannot read people must be refused');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.areEqual('PW_Error_Not_Authorized', error.getLabelKey(), 'Refused as not authorized');
            }
        }
    }
}
