@IsTest(testFor='ApexClass:PW_EligibilityComplianceSystem')
private class PW_EligibilityComplianceSystemTest {
    private static User noAccessUser() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    @IsTest
    static void readsOnlyTheOnePersonsRecords() {
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        PW_TestDataFactoryCompliance.requirement()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Requirement__c.Name => 'Background check',
                        PW_Requirement__c.PW_Requirement_Type__c => 'Background Check',
                        PW_Requirement__c.PW_Active__c => true
                    }
                }
            );
        for (Contact person : people) {
            PW_TestDataFactoryProviderSlots.backgroundCheck().withContact(person.Id).withStatus('Clear').insertOne();
            PW_TestDataFactoryCompliance.waiverAcceptance().withContact(person.Id).withStatus('Valid').insertOne();
            PW_TestDataFactoryCompliance.qualification().withContact(person.Id).withStatus('Valid').insertOne();
        }

        PW_EligibilityComplianceService.ComplianceRecords records;
        System.runAs(noAccessUser()) {
            records = new PW_EligibilityComplianceSystem().selectForPerson(people[0].Id);
        }

        Assert.areEqual(new Set<Id>{ people[0].Id }, records.contactIds, 'Only the signed-in person');
        Assert.areEqual(1, records.requirements.size(), 'The active requirement is read');
        Assert.areEqual(3, records.evidence.size(), 'The person\'s check, waiver, and credential');
        for (SObject record : records.evidence) {
            Assert.areEqual(people[0].Id, record.get('PW_Contact__c'), 'Every record is the person\'s own');
        }
    }

    @IsTest
    static void readsNothingWithoutAPersonOrRequirements() {
        Contact ana = PW_TestDataFactory.createContacts(1)[0];
        PW_TestDataFactoryCompliance.qualification().withContact(ana.Id).withStatus('Valid').insertOne();

        System.runAs(noAccessUser()) {
            Integer before = Limits.getQueries();
            PW_EligibilityComplianceService.ComplianceRecords nobody = new PW_EligibilityComplianceSystem()
                .selectForPerson(null);
            Assert.areEqual(before, Limits.getQueries(), 'No query without a person');
            Assert.isTrue(nobody.contactIds.isEmpty(), 'No person');

            PW_EligibilityComplianceService.ComplianceRecords noRules = new PW_EligibilityComplianceSystem()
                .selectForPerson(ana.Id);
            Assert.isTrue(noRules.evidence.isEmpty(), 'No records are read without requirements');
        }
    }
}
