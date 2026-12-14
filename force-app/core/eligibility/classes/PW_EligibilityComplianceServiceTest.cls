@IsTest(testFor='ApexClass:PW_EligibilityComplianceService')
private class PW_EligibilityComplianceServiceTest {
    private static final String SERIES = 'general-waiver';
    private static final String MINIMUM = 'Minimum Access - Salesforce';

    private static User userWith(List<String> access) {
        return PW_TestDataFactory.createUser(MINIMUM, access);
    }

    // Contacts without an Account are private to their owner in an org with private Accounts, so
    // the staff user who reads them owns them, as a coordinator who adds volunteers would.
    private static List<Contact> peopleOwnedBy(Integer count, Id ownerId) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(new Map<SObjectField, Object>{ Contact.OwnerId => ownerId });
        }
        return PW_TestDataFactory.createContacts(rows);
    }

    private static PW_Waiver_Template__c template(Integer version, String status) {
        return (PW_Waiver_Template__c) PW_TestDataFactoryCompliance.waiverTemplate()
            .put('PW_Series__c', SERIES)
            .put('PW_Version__c', version)
            .put('PW_Status__c', status)
            .insertOne();
    }

    private static PW_Requirement__c requirement(String name, String type, Map<SObjectField, Object> extra) {
        Map<SObjectField, Object> row = new Map<SObjectField, Object>{
            PW_Requirement__c.Name => name,
            PW_Requirement__c.PW_Requirement_Type__c => type,
            PW_Requirement__c.PW_Blocking__c => true,
            PW_Requirement__c.PW_Active__c => true
        };
        row.putAll(extra);
        return PW_TestDataFactoryCompliance.requirement().insertRows(new List<Map<SObjectField, Object>>{ row })[0];
    }

    // Who holds a record, its status, and its last day.
    private class Fact {
        Id contactId;
        String status;
        Date expiresOn;

        Fact(Id contactId, String status, Date expiresOn) {
            this.contactId = contactId;
            this.status = status;
            this.expiresOn = expiresOn;
        }
    }

    private static Map<SObjectField, Object> waiver(Fact fact, Id templateId) {
        return new Map<SObjectField, Object>{
            PW_Waiver_Acceptance__c.PW_Contact__c => fact.contactId,
            PW_Waiver_Acceptance__c.PW_Waiver_Template__c => templateId,
            PW_Waiver_Acceptance__c.PW_Status__c => fact.status,
            PW_Waiver_Acceptance__c.PW_Expires_On__c => fact.expiresOn
        };
    }

    private static Map<SObjectField, Object> credential(Fact fact, String type, String name) {
        return new Map<SObjectField, Object>{
            PW_Qualification__c.PW_Contact__c => fact.contactId,
            PW_Qualification__c.PW_Qualification_Type__c => type,
            PW_Qualification__c.PW_Qualification_Name__c => name,
            PW_Qualification__c.PW_Status__c => fact.status,
            PW_Qualification__c.PW_Expires_On__c => fact.expiresOn
        };
    }

    private static Map<String, PW_RequirementStatusDto> itemsByName(PW_ComplianceSummaryDto summary) {
        Map<String, PW_RequirementStatusDto> items = new Map<String, PW_RequirementStatusDto>();
        for (PW_RequirementStatusDto item : summary.items) {
            items.put(item.name, item);
        }
        return items;
    }

    private static String labelKeyOf(Exception error) {
        return error instanceof PW_Exception ? ((PW_Exception) error).getLabelKey() : error.getTypeName();
    }

    private static void assertAna(PW_ComplianceSummaryDto summary, Contact ana) {
        Assert.areEqual(ana.Id, summary.contactId, 'Summaries keep the order asked');
        Assert.areEqual('Green', summary.badge, 'Ana meets everything');
        Assert.areEqual(Date.today().addDays(200), summary.nextExpiry, 'The next expiry is the waiver');
        for (PW_RequirementStatusDto item : summary.items) {
            Assert.areEqual('Met', item.state, item.name + ' is met for Ana');
            Assert.isNull(item.actionKey, 'Nothing to do for a met item');
        }
    }

    private static void assertBen(PW_ComplianceSummaryDto summary) {
        PW_RequirementStatusDto card = itemsByName(summary).get('Food Handler');
        Assert.areEqual('Amber', summary.badge, 'Ben has a card running out soon');
        Assert.areEqual('Expiring', card.state, 'The card expires in 20 days');
        Assert.areEqual(Date.today().addDays(20), card.expiresOn, 'The item carries its expiry');
        Assert.areEqual('addCredential', card.actionKey, 'Ben can renew the card');
    }

    private static void assertCal(
        PW_ComplianceSummaryDto summary,
        PW_Requirement__c waiverRule,
        PW_Requirement__c foodRule
    ) {
        Map<String, PW_RequirementStatusDto> items = itemsByName(summary);
        PW_RequirementStatusDto calWaiver = items.get('General Waiver 2027');
        Assert.areEqual('Red', summary.badge, 'Cal is not cleared');
        Assert.areEqual('Expired', calWaiver.state, 'Cal\'s waiver expired');
        Assert.isTrue(calWaiver.blocking, 'The waiver blocks');
        Assert.areEqual('signWaiver', calWaiver.actionKey, 'Cal signs again');
        Assert.areEqual(waiverRule.Id, calWaiver.requirementId, 'The item names its requirement');
        Assert.areEqual('Waiver', calWaiver.requirementType, 'The item names its type');
        Assert.areEqual('Missing', items.get('Food Handler').state, 'Cal has no card');
        Assert.areEqual(foodRule.Id, items.get('Food Handler').requirementId, 'The item names its requirement');
        Assert.isNull(summary.nextExpiry, 'Nothing Cal holds is current');
    }

    @IsTest
    static void givesEachPersonABadgeAndTheirRequirements() {
        User staff = userWith(new List<String>{ 'PW_Coordinator' });
        PW_Waiver_Template__c waiver2027 = template(2, 'Active');
        PW_Requirement__c waiverRule = requirement(
            'General Waiver 2027',
            'Waiver',
            new Map<SObjectField, Object>{ PW_Requirement__c.PW_Waiver_Template__c => waiver2027.Id }
        );
        PW_Requirement__c foodRule = requirement(
            'Food Handler',
            'Certification',
            new Map<SObjectField, Object>{ PW_Requirement__c.PW_Qualification_Name__c => 'Food Handler' }
        );
        List<Contact> people = peopleOwnedBy(3, staff.Id);
        Date today = Date.today();
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    waiver(new Fact(people[0].Id, 'Valid', today.addDays(200)), waiver2027.Id),
                    waiver(new Fact(people[1].Id, 'Valid', today.addDays(200)), waiver2027.Id),
                    waiver(new Fact(people[2].Id, 'Expired', today.addDays(-3)), waiver2027.Id)
                }
            );
        PW_TestDataFactoryCompliance.qualification()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    credential(new Fact(people[0].Id, 'Valid', today.addDays(300)), 'Certification', 'Food Handler'),
                    credential(new Fact(people[1].Id, 'Valid', today.addDays(20)), 'Certification', 'food handler ')
                }
            );

        List<PW_ComplianceSummaryDto> summaries;
        Integer queries;
        System.runAs(staff) {
            Test.startTest();
            summaries = new PW_EligibilityComplianceService()
                .getComplianceSummary(new List<Id>{ people[0].Id, people[1].Id, people[2].Id });
            queries = Limits.getQueries();
            Assert.areEqual(0, Limits.getDmlStatements(), 'A summary changes nothing');
            Test.stopTest();
        }

        Assert.isTrue(queries <= 6, 'The summary stays within 6 queries, used ' + queries);
        Assert.areEqual(3, summaries.size(), 'One summary per person');
        assertAna(summaries[0], people[0]);
        assertBen(summaries[1]);
        assertCal(summaries[2], waiverRule, foodRule);
    }

    @IsTest
    static void givesTheSignedInPersonOnlyTheirOwnToDos() {
        PW_Waiver_Template__c waiver2026 = template(1, 'Retired');
        PW_Waiver_Template__c waiver2027 = template(2, 'Active');
        requirement(
            'General Waiver 2027',
            'Waiver',
            new Map<SObjectField, Object>{ PW_Requirement__c.PW_Waiver_Template__c => waiver2027.Id }
        );
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        Date yesterday = Date.today().addDays(-1);
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    waiver(new Fact(people[0].Id, 'Expired', yesterday), waiver2026.Id),
                    waiver(new Fact(people[1].Id, 'Valid', null), waiver2027.Id)
                }
            );
        User portalLike = userWith(new List<String>());

        PW_ComplianceSummaryDto summary;
        Integer queries;
        System.runAs(portalLike) {
            Test.startTest();
            PW_Identity identity = new PW_Identity(people[0].Id, PW_Identity.MODE_MAGIC_LINK, null);
            summary = new PW_EligibilityComplianceService().getMyComplianceSummary(identity);
            queries = Limits.getQueries();
            Test.stopTest();
        }

        Assert.isTrue(queries <= 6, 'The summary stays within 6 queries, used ' + queries);
        Assert.areEqual(people[0].Id, summary.contactId, 'The answer is about Ana');
        Assert.areEqual('Red', summary.badge, 'Ana must sign the new waiver');
        Assert.areEqual(1, summary.items.size(), 'One requirement applies');
        Assert.areEqual('General Waiver 2027', summary.items[0].name, 'The item is the 2027 waiver');
        Assert.areEqual('Expired', summary.items[0].state, 'Her 2026 signature of the same waiver expired');
        Assert.areEqual(yesterday, summary.items[0].expiresOn, 'The item shows when it ran out');
        Assert.areEqual('signWaiver', summary.items[0].actionKey, 'Her to-do is to sign it');
    }

    @IsTest
    static void refusesAnIdentityWithoutTheSelfScope() {
        Contact ana = PW_TestDataFactory.createContacts(1)[0];
        List<PW_Identity> identities = new List<PW_Identity>{
            null,
            new PW_Identity(ana.Id, PW_Identity.MODE_KIOSK, null)
        };
        System.runAs(userWith(new List<String>())) {
            for (PW_Identity identity : identities) {
                Integer before = Limits.getQueries();
                try {
                    new PW_EligibilityComplianceService().getMyComplianceSummary(identity);
                    Assert.fail('A call without the self scope must be refused');
                } catch (PW_Exception.NotAuthorizedException error) {
                    Assert.areEqual('PW_Error_Not_Authorized', error.getLabelKey(), 'Refused as not authorized');
                }
                Assert.areEqual(before, Limits.getQueries(), 'No query runs before the identity check');
            }
        }
    }

    @IsTest
    static void refusesAnEmptyOrBadList() {
        Contact ana = PW_TestDataFactory.createContacts(1)[0];
        PW_Requirement__c notAPerson = requirement(
            'Background check',
            'Background Check',
            new Map<SObjectField, Object>()
        );
        List<List<Id>> badLists = new List<List<Id>>{
            null,
            new List<Id>(),
            new List<Id>{ ana.Id, null },
            new List<Id>{ notAPerson.Id }
        };
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            for (List<Id> contactIds : badLists) {
                try {
                    new PW_EligibilityComplianceService().getComplianceSummary(contactIds);
                    Assert.fail('A bad list must be refused: ' + contactIds);
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Validation', labelKeyOf(error), 'Refused as a validation error');
                }
            }
        }
    }

    @IsTest
    static void refusesMoreThanTwoHundredPeople() {
        String prefix = Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
        List<Id> contactIds = new List<Id>();
        for (Integer i = 1; i <= 201; i++) {
            contactIds.add(Id.valueOf(prefix + String.valueOf(i).leftPad(12, '0')));
        }
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            try {
                new PW_EligibilityComplianceService().getComplianceSummary(contactIds);
                Assert.fail('201 people must be refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', labelKeyOf(error), 'Refused as too many');
            }
        }
    }

    @IsTest
    static void showsNothingToAUserWithoutPortwoodAccess() {
        User outsider = userWith(new List<String>());
        PW_Waiver_Template__c waiver2027 = template(1, 'Active');
        requirement(
            'General Waiver',
            'Waiver',
            new Map<SObjectField, Object>{ PW_Requirement__c.PW_Waiver_Template__c => waiver2027.Id }
        );
        Contact ana = peopleOwnedBy(1, outsider.Id)[0];
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .insertRows(new List<Map<SObjectField, Object>>{ waiver(new Fact(ana.Id, 'Valid', null), waiver2027.Id) });

        List<PW_ComplianceSummaryDto> summaries;
        System.runAs(outsider) {
            try {
                summaries = new PW_EligibilityComplianceService().getComplianceSummary(new List<Id>{ ana.Id });
                Assert.fail('A user without Portwood access must be refused');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.areEqual('PW_Error_Not_Authorized', error.getLabelKey(), 'Refused as not authorized');
            }
        }
        Assert.isNull(summaries, 'Nothing about Ana comes back');
    }

    @IsTest
    static void appliesTheRulesForTrainingChecksAndReminders() {
        User officer = userWith(new List<String>{ 'PW_Safety_Officer' });
        PW_Course__c forklift = (PW_Course__c) PW_TestDataFactoryTraining.course().insertOne();
        requirement(
            'Forklift Safety',
            'Training',
            new Map<SObjectField, Object>{ PW_Requirement__c.PW_Course__c => forklift.Id }
        );
        requirement('Background check', 'Background Check', new Map<SObjectField, Object>());
        requirement(
            'CPR card',
            'Certification',
            new Map<SObjectField, Object>{
                PW_Requirement__c.PW_Blocking__c => false,
                PW_Requirement__c.PW_Qualification_Name__c => 'CPR'
            }
        );
        requirement('Any waiver', 'Waiver', new Map<SObjectField, Object>());
        List<Contact> people = peopleOwnedBy(2, officer.Id);
        Map<SObjectField, Object> deeCourse = credential(new Fact(people[0].Id, 'Valid', null), 'Training', null);
        deeCourse.put(PW_Qualification__c.PW_Course__c, forklift.Id);
        Map<SObjectField, Object> eliCourse = credential(new Fact(people[1].Id, 'Pending', null), 'Training', null);
        eliCourse.put(PW_Qualification__c.PW_Course__c, forklift.Id);
        PW_TestDataFactoryCompliance.qualification()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    deeCourse,
                    eliCourse,
                    credential(new Fact(people[0].Id, 'Valid', null), 'Certification', 'CPR'),
                    credential(new Fact(people[0].Id, 'Expired', Date.today().addDays(-10)), 'Background Check', null)
                }
            );
        PW_TestDataFactoryProviderSlots.backgroundCheck().withContact(people[0].Id).withStatus('Clear').insertOne();
        PW_TestDataFactoryProviderSlots.backgroundCheck()
            .withContact(people[1].Id)
            .withStatus('In Progress')
            .insertOne();
        Id templateId = template(1, 'Active').Id;
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    waiver(new Fact(people[0].Id, 'Valid', null), templateId),
                    waiver(new Fact(people[1].Id, 'Pending', null), templateId)
                }
            );

        List<PW_ComplianceSummaryDto> summaries;
        System.runAs(officer) {
            summaries = new PW_EligibilityComplianceService()
                .getComplianceSummary(new List<Id>{ people[0].Id, people[1].Id, people[0].Id });
        }

        Assert.areEqual(2, summaries.size(), 'Each person once');
        Map<String, PW_RequirementStatusDto> deeItems = itemsByName(summaries[0]);
        Assert.areEqual('Green', summaries[0].badge, 'Dee meets everything');
        Assert.areEqual('Met', deeItems.get('Forklift Safety').state, 'The course credential counts');
        Assert.areEqual('Met', deeItems.get('Background check').state, 'A Clear check beats an expired credential');
        Assert.areEqual('Met', deeItems.get('Any waiver').state, 'A waiver rule with no template takes any waiver');
        Assert.isNull(summaries[0].nextExpiry, 'Nothing Dee holds runs out');

        Map<String, PW_RequirementStatusDto> eliItems = itemsByName(summaries[1]);
        Assert.areEqual('Red', summaries[1].badge, 'Eli waits on blocking items');
        Assert.areEqual('Pending', eliItems.get('Forklift Safety').state, 'The course credential waits for staff');
        Assert.isNull(eliItems.get('Forklift Safety').actionKey, 'Nothing for Eli to do while staff check');
        Assert.areEqual('Pending', eliItems.get('Background check').state, 'The check is in progress');
        Assert.areEqual('Pending', eliItems.get('Any waiver').state, 'The waiver waits for confirmation');
        Assert.areEqual('Missing', eliItems.get('CPR card').state, 'Eli has no CPR card');
        Assert.isFalse(eliItems.get('CPR card').blocking, 'The CPR card is a reminder only');
        Assert.areEqual('addCredential', eliItems.get('CPR card').actionKey, 'Eli can add the card');
    }

    @IsTest
    static void reminderOnlyGapsShowAmber() {
        User staff = userWith(new List<String>{ 'PW_Coordinator' });
        requirement(
            'CPR card',
            'Certification',
            new Map<SObjectField, Object>{ PW_Requirement__c.PW_Blocking__c => false }
        );
        requirement('Forklift', 'Training', new Map<SObjectField, Object>{ PW_Requirement__c.PW_Blocking__c => false });
        Contact fay = peopleOwnedBy(1, staff.Id)[0];
        PW_TestDataFactoryCompliance.qualification()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    credential(new Fact(fay.Id, 'Valid', Date.today().addDays(-1)), 'Training', 'Anything'),
                    credential(new Fact(fay.Id, 'Valid', Date.today().addDays(90)), 'Training', 'Anything else')
                }
            );

        List<PW_ComplianceSummaryDto> summaries;
        System.runAs(staff) {
            summaries = new PW_EligibilityComplianceService().getComplianceSummary(new List<Id>{ fay.Id });
        }

        Map<String, PW_RequirementStatusDto> items = itemsByName(summaries[0]);
        Assert.areEqual('Amber', summaries[0].badge, 'A reminder-only gap is a warning, not a stop');
        Assert.areEqual(
            'Met',
            items.get('Forklift').state,
            'A rule naming no course takes any current Training credential'
        );
        Assert.areEqual(
            Date.today().addDays(90),
            summaries[0].nextExpiry,
            'The current credential sets the next expiry'
        );
    }

    @IsTest
    static void summarizesTwoHundredPeopleWithinBudget() {
        User staff = userWith(new List<String>{ 'PW_Coordinator' });
        PW_Waiver_Template__c waiverTemplate = template(1, 'Active');
        requirement(
            'General Waiver',
            'Waiver',
            new Map<SObjectField, Object>{ PW_Requirement__c.PW_Waiver_Template__c => waiverTemplate.Id }
        );
        requirement(
            'CPR card',
            'Certification',
            new Map<SObjectField, Object>{ PW_Requirement__c.PW_Qualification_Name__c => 'CPR' }
        );
        requirement(
            'Forklift',
            'Training',
            new Map<SObjectField, Object>{ PW_Requirement__c.PW_Qualification_Name__c => 'Forklift' }
        );
        requirement('Background check', 'Background Check', new Map<SObjectField, Object>());
        List<Contact> people = peopleOwnedBy(200, staff.Id);
        List<Map<SObjectField, Object>> waivers = new List<Map<SObjectField, Object>>();
        List<Map<SObjectField, Object>> credentials = new List<Map<SObjectField, Object>>();
        List<Id> contactIds = new List<Id>();
        for (Integer i = 0; i < people.size(); i++) {
            Id contactId = people[i].Id;
            contactIds.add(contactId);
            waivers.add(
                waiver(
                    new Fact(contactId, Math.mod(i, 3) == 0 ? 'Expired' : 'Valid', Date.today().addDays(i)),
                    waiverTemplate.Id
                )
            );
            credentials.add(
                credential(new Fact(contactId, 'Valid', Date.today().addDays(400 - i)), 'Certification', 'CPR')
            );
            credentials.add(
                credential(new Fact(contactId, Math.mod(i, 2) == 0 ? 'Valid' : 'Pending', null), 'Training', 'Forklift')
            );
        }
        PW_TestDataFactoryCompliance.waiverAcceptance().insertRows(waivers);
        PW_TestDataFactoryCompliance.qualification().insertRows(credentials);

        List<PW_ComplianceSummaryDto> summaries;
        Integer queries;
        Integer cpu;
        System.runAs(staff) {
            Test.startTest();
            Integer cpuBefore = Limits.getCpuTime();
            summaries = new PW_EligibilityComplianceService().getComplianceSummary(contactIds);
            cpu = Limits.getCpuTime() - cpuBefore;
            queries = Limits.getQueries();
            Assert.areEqual(0, Limits.getDmlStatements(), 'A summary changes nothing');
            Test.stopTest();
        }

        Assert.areEqual(200, summaries.size(), 'One summary per person');
        for (PW_ComplianceSummaryDto summary : summaries) {
            Assert.isNotNull(summary.badge, 'Every person has a badge');
            Assert.areEqual(4, summary.items.size(), 'Every person has the 4 requirements');
        }
        Assert.isTrue(queries <= 6, 'The summary stays within 6 queries, used ' + queries);
        Assert.isTrue(cpu <= 1500, 'The summary stays within 1500 ms of CPU, used ' + cpu);
    }
}
