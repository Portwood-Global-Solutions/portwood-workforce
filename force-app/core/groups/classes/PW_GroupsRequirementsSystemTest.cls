@IsTest(testFor='ApexClass:PW_GroupsRequirementsSystem')
private class PW_GroupsRequirementsSystemTest {
    @IsTest
    static void readsAndSavesForAPortalRequest() {
        Contact jordan = PW_TestDataFactory.contact().put('LastName', 'Lee').insertMany(1)[0];
        Contact sam = PW_TestDataFactory.contact().put('LastName', 'Patel').insertMany(1)[0];
        PW_Service_Requirement__c school = PW_TestDataFactoryScheduling.serviceRequirement()
            .withContact(jordan.Id)
            .insertOne();
        PW_TestDataFactoryScheduling.serviceRequirement().withContact(sam.Id).insertOne();
        PW_TestDataFactoryScheduling.timeEntry()
            .withContact(jordan.Id)
            .put('PW_Service_Requirement__c', school.Id)
            .put('PW_Hours__c', 3)
            .put('PW_Status__c', 'Approved')
            .insertMany(1);
        Id missing =
            PW_Service_Requirement__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
            '000000000009';
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            List<PW_Service_Requirement__c> mine = PW_GroupsRequirementsSystem.requirementsForContact(jordan.Id);
            Assert.areEqual(1, mine.size(), 'Only Jordan\'s requirement is read');
            Assert.areEqual(
                school.Id,
                PW_GroupsRequirementsSystem.requirementById(school.Id).Id,
                'A requirement is read by Id'
            );
            Assert.isNull(PW_GroupsRequirementsSystem.requirementById(missing), 'A missing requirement reads as null');
            Assert.areEqual(
                3,
                PW_GroupsRequirementsSystem.approvedHours(new Set<Id>{ school.Id }).get(school.Id),
                'Approved hours add up'
            );

            ContentVersion letter = new ContentVersion(
                Title = 'Letter',
                PathOnClient = 'Letter.pdf',
                VersionData = Blob.valueOf('%PDF-1.4'),
                FirstPublishLocationId = school.Id
            );
            school.PW_Status__c = 'Met';
            PW_GroupsRequirementsSystem.saveLetter(school, letter);
            Assert.areEqual(
                'Letter.pdf',
                PW_GroupsRequirementsSystem.letterVersion(letter.Id).PathOnClient,
                'The letter is read back'
            );
            Assert.isNull(PW_GroupsRequirementsSystem.letterVersion(null), 'No Id reads as null');
        }
        PW_Service_Requirement__c saved = [
            SELECT PW_Status__c, PW_Letter_File_Id__c
            FROM PW_Service_Requirement__c
            WHERE Id = :school.Id
        ];
        Assert.areEqual('Met', saved.PW_Status__c, 'The requirement is Met');
        Assert.isNotNull(saved.PW_Letter_File_Id__c, 'The requirement keeps the file');
    }
}
