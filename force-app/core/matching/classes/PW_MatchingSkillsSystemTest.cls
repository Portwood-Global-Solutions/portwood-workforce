@IsTest(testFor='ApexClass:PW_MatchingSkillsSystem')
private class PW_MatchingSkillsSystemTest {
    private static User noAccessUser() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    @IsTest
    static void readsTheCatalogAndOnePersonsRecordsWithoutPermissions() {
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        PW_Skill__c active = (PW_Skill__c) PW_TestDataFactoryPeople.skill().put('PW_Active__c', true).insertOne();
        PW_Skill__c retired = (PW_Skill__c) PW_TestDataFactoryPeople.skill().put('PW_Active__c', false).insertOne();
        for (Contact person : people) {
            PW_TestDataFactoryPeople.volunteerSkill().withContact(person.Id).withSkill(active.Id).insertOne();
            PW_TestDataFactoryPeople.availability().withContact(person.Id).insertOne();
        }

        System.runAs(noAccessUser()) {
            PW_MatchingSkillsSystem store = new PW_MatchingSkillsSystem();
            Assert.areEqual(1, store.activeSkills().size(), 'Only the active skill');
            Assert.areEqual(
                new Set<Id>{ active.Id },
                store.activeSkillIds(new Set<Id>{ active.Id, retired.Id }),
                'Only active Ids'
            );
            List<PW_Volunteer_Skill__c> skills = store.skillsOf(people[0].Id);
            Assert.areEqual(1, skills.size(), 'Only the person\'s own skill');
            Assert.areEqual(1, store.availabilityOf(people[0].Id).size(), 'Only the person\'s own slot');
        }
    }

    @IsTest
    static void savesAndSkipsEmptyChanges() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        PW_Skill__c active = (PW_Skill__c) PW_TestDataFactoryPeople.skill().put('PW_Active__c', true).insertOne();
        PW_Availability__c old = PW_TestDataFactoryPeople.availability().withContact(ava.Id).insertOne();

        System.runAs(noAccessUser()) {
            PW_MatchingSkillsSystem store = new PW_MatchingSkillsSystem();
            Integer before = Limits.getDmlStatements();
            store.saveChanges(new List<SObject>(), new List<PW_Volunteer_Skill__c>(), new List<PW_Availability__c>());
            Assert.areEqual(before, Limits.getDmlStatements(), 'Nothing to save, no DML');
            store.saveChanges(
                new List<SObject>{ old },
                new List<PW_Volunteer_Skill__c>{
                    new PW_Volunteer_Skill__c(PW_Contact__c = ava.Id, PW_Skill__c = active.Id, PW_Level__c = 'Expert')
                },
                new List<PW_Availability__c>{
                    new PW_Availability__c(
                        PW_Contact__c = ava.Id,
                        PW_Day_Of_Week__c = 'Sunday',
                        PW_Start_Time__c = Time.newInstance(9, 0, 0, 0)
                    )
                }
            );
            Assert.areEqual('Sunday', store.availabilityOf(ava.Id)[0].PW_Day_Of_Week__c, 'The old slot is replaced');
            Assert.areEqual('Expert', store.skillsOf(ava.Id)[0].PW_Level__c, 'The skill is saved');
        }
    }

    @IsTest
    static void readsAndSavesHowFarOnePersonWillTravel() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];

        System.runAs(noAccessUser()) {
            PW_MatchingSkillsSystem store = new PW_MatchingSkillsSystem();
            Assert.isNull(store.distanceOf(ava.Id), 'No distance yet');
            store.saveDistance(ava.Id, 30);
            Assert.areEqual(30, store.distanceOf(ava.Id), 'The saved distance');
            Assert.isNull(store.distanceOf(PW_TestDataFactoryPeople.skill().insertOne().Id), 'Not a person');
        }
    }
}
