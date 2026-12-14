@IsTest(testFor='ApexClass:PW_EligibilityComplianceSelector')
private class PW_EligibilityComplianceSelectorTest {
    private static final String MINIMUM = 'Minimum Access - Salesforce';

    // Contacts without an Account are private to their owner in an org with private Accounts, so
    // the staff user who reads them owns them.
    private static Contact personOwnedBy(Id ownerId) {
        return PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{ new Map<SObjectField, Object>{ Contact.OwnerId => ownerId } }
        )[0];
    }

    private static void makeRecords(Id contactId) {
        PW_TestDataFactoryCompliance.requirement()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Requirement__c.Name => 'Background check',
                        PW_Requirement__c.PW_Requirement_Type__c => 'Background Check',
                        PW_Requirement__c.PW_Active__c => true
                    },
                    new Map<SObjectField, Object>{
                        PW_Requirement__c.Name => 'Old rule',
                        PW_Requirement__c.PW_Requirement_Type__c => 'Waiver',
                        PW_Requirement__c.PW_Active__c => false
                    },
                    new Map<SObjectField, Object>{
                        PW_Requirement__c.Name => 'Age 16 or older',
                        PW_Requirement__c.PW_Requirement_Type__c => 'Minimum Age',
                        PW_Requirement__c.PW_Active__c => true
                    }
                }
            );
        PW_TestDataFactoryProviderSlots.backgroundCheck().withContact(contactId).withStatus('Clear').insertOne();
        PW_TestDataFactoryProviderSlots.backgroundCheck().withContact(contactId).withStatus('Cancelled').insertOne();
        PW_TestDataFactoryCompliance.waiverAcceptance().withContact(contactId).withStatus('Revoked').insertOne();
        PW_TestDataFactoryCompliance.qualification().withContact(contactId).withStatus('Valid').insertOne();
    }

    private static Integer countOf(List<SObject> records, Schema.SObjectType objectType) {
        Integer count = 0;
        for (SObject record : records) {
            count += record.getSObjectType() == objectType ? 1 : 0;
        }
        return count;
    }

    @IsTest
    static void readsOnlyActiveSummaryRequirementsAndCountingRecords() {
        User officer = PW_TestDataFactory.createUser(MINIMUM, new List<String>{ 'PW_Safety_Officer' });
        Contact ana = personOwnedBy(officer.Id);
        makeRecords(ana.Id);

        PW_EligibilityComplianceService.ComplianceRecords records;
        System.runAs(officer) {
            records = new PW_EligibilityComplianceSelector().selectForPeople(new Set<Id>{ ana.Id });
        }

        Assert.areEqual(new Set<Id>{ ana.Id }, records.contactIds, 'The person is visible');
        Assert.areEqual(
            1,
            records.requirements.size(),
            'Only active Waiver, Training, Certification, and Background Check rules'
        );
        Assert.areEqual('Background check', records.requirements[0].Name, 'The active check rule is read');
        Assert.areEqual(
            1,
            countOf(records.evidence, PW_Background_Check__c.SObjectType),
            'Cancelled checks do not count'
        );
        Assert.areEqual(
            0,
            countOf(records.evidence, PW_Waiver_Acceptance__c.SObjectType),
            'Revoked signatures do not count'
        );
        Assert.areEqual(1, countOf(records.evidence, PW_Qualification__c.SObjectType), 'The valid credential is read');
    }

    @IsTest
    static void leavesOutRecordsTheUserMayNotRead() {
        User staff = PW_TestDataFactory.createUser(MINIMUM, new List<String>{ 'PW_Coordinator' });
        Contact ana = personOwnedBy(staff.Id);
        Contact hidden = personOwnedBy(UserInfo.getUserId());
        makeRecords(ana.Id);

        PW_EligibilityComplianceService.ComplianceRecords records;
        System.runAs(staff) {
            records = new PW_EligibilityComplianceSelector().selectForPeople(new Set<Id>{ ana.Id, hidden.Id });
        }

        Assert.areEqual(new Set<Id>{ ana.Id }, records.contactIds, 'People the user cannot see are left out');
        Assert.areEqual(1, records.requirements.size(), 'Coordinators read requirements');
        Assert.areEqual(
            0,
            countOf(records.evidence, PW_Background_Check__c.SObjectType),
            'Coordinators cannot read background checks'
        );
        Assert.areEqual(1, countOf(records.evidence, PW_Qualification__c.SObjectType), 'Coordinators read credentials');
    }

    @IsTest
    static void stopsEarlyWhenNoPersonOrRequirementIsFound() {
        User staff = PW_TestDataFactory.createUser(MINIMUM, new List<String>{ 'PW_Coordinator' });
        Contact ana = personOwnedBy(staff.Id);
        PW_TestDataFactoryCompliance.qualification().withContact(ana.Id).withStatus('Valid').insertOne();

        System.runAs(staff) {
            Integer before = Limits.getQueries();
            PW_EligibilityComplianceService.ComplianceRecords noRules = new PW_EligibilityComplianceSelector()
                .selectForPeople(new Set<Id>{ ana.Id });
            Assert.areEqual(2, Limits.getQueries() - before, 'With no requirements only people and rules are read');
            Assert.isTrue(noRules.evidence.isEmpty(), 'No records are read without requirements');

            PW_EligibilityComplianceService.ComplianceRecords nobody = new PW_EligibilityComplianceSelector()
                .selectForPeople(new Set<Id>());
            Assert.isTrue(nobody.contactIds.isEmpty(), 'No people, no records');
            Assert.isTrue(nobody.requirements.isEmpty(), 'No people, no requirements read');
        }
    }

    @IsTest
    static void refusesAUserWhoCannotReadRequirements() {
        Contact ana = PW_TestDataFactory.createContacts(1)[0];
        User outsider = PW_TestDataFactory.createUser(MINIMUM, new List<String>());

        System.runAs(outsider) {
            try {
                new PW_EligibilityComplianceSelector().selectForPeople(new Set<Id>{ ana.Id });
                Assert.fail('A user without access must be refused');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.areEqual('PW_Error_Not_Authorized', error.getLabelKey(), 'Refused as not authorized');
            }
        }
    }
}
