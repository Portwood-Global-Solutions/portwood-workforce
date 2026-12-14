@IsTest(testFor='ApexClass:PW_GroupsRequirementsSelector')
private class PW_GroupsRequirementsSelectorTest {
    private static User userWith(List<String> accessNames) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', accessNames);
    }

    @IsTest
    static void readsRequirementsHoursAndPeopleAsStaff() {
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            Contact jordan = PW_TestDataFactory.contact().put('LastName', 'Lee').insertMany(1)[0];
            PW_Service_Requirement__c school = PW_TestDataFactoryScheduling.serviceRequirement()
                .withContact(jordan.Id)
                .insertOne();
            PW_TestDataFactoryScheduling.timeEntry()
                .withContact(jordan.Id)
                .put('PW_Service_Requirement__c', school.Id)
                .put('PW_Hours__c', 4)
                .put('PW_Status__c', 'Approved')
                .insertMany(2);
            PW_GroupsRequirementsSelector selector = new PW_GroupsRequirementsSelector();

            Assert.isTrue(
                selector.contactsById(new Set<Id>{ jordan.Id }).containsKey(jordan.Id),
                'The coordinator sees Jordan'
            );
            Assert.areEqual(
                1,
                selector.requirementsById(new Set<Id>{ school.Id }).size(),
                'The requirement is read by Id'
            );
            Assert.areEqual(
                1,
                selector.requirementsForContacts(new Set<Id>{ jordan.Id }).size(),
                'The requirement is read by person'
            );
            Assert.areEqual(
                8,
                selector.approvedHours(new Set<Id>{ school.Id }).get(school.Id),
                'Approved hours add up'
            );
            Assert.isTrue(selector.lettersById(new Set<Id>()).isEmpty(), 'No letters are read for no Ids');
        }
    }

    @IsTest
    static void readsNothingWithoutAccess() {
        Contact jordan = PW_TestDataFactory.contact().put('LastName', 'Lee').insertMany(1)[0];
        PW_TestDataFactoryScheduling.serviceRequirement().withContact(jordan.Id).insertOne();
        Boolean refused = false;
        System.runAs(userWith(new List<String>())) {
            try {
                new PW_GroupsRequirementsSelector().requirementsForContacts(new Set<Id>{ jordan.Id });
            } catch (QueryException error) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'A user with no Portwood access cannot read requirements');
    }
}
