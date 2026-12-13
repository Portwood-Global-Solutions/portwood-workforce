/**
 * Tests for PW_SampleDataPeople and its household helpers (card SET-009): each people kind gives
 * the value the plan asks for, and the same seed gives the same value; sample emails and phone
 * numbers can reach no one; households share a last name and an address; and every minor's guardian
 * is an adult in the same household.
 */
@IsTest(testFor='ApexClass:PW_SampleDataPeople, ApexClass:PW_SampleDataHouseholds, ApexClass:PW_SampleDataLinks')
private class PW_SampleDataPeopleTest {
    private static final Date TODAY = Date.newInstance(2027, 1, 15);
    private static final Pattern PHONE_NUMBER = Pattern.compile('\\(\\d{3}\\) 555-01\\d\\d');

    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    // People with households and guardians, and the Account object the households are made of.
    private static PW_SampleDataPlanReader.Plan usePlan() {
        Map<String, List<String>> words = PW_SampleDataPlanReader.read().words;
        String people =
            '{"apiName":"Contact","count":120,"dependsOn":[],"name":{"type":"Standard"},"fields":[' +
            '{"apiName":"FirstName","type":"Text","length":40,"rule":{"kind":"firstName"}},' +
            '{"apiName":"LastName","type":"Text","length":80,"rule":{"kind":"lastName"}},' +
            '{"apiName":"Email","type":"Email","rule":{"kind":"email"}},' +
            '{"apiName":"Phone","type":"Phone","rule":{"kind":"phone"}},' +
            '{"apiName":"Birthdate","type":"Date","rule":{"kind":"date","days":[-27000,-6600]}},' +
            '{"apiName":"MailingStreet","type":"TextArea","rule":{"kind":"street"}},' +
            '{"apiName":"MailingCity","type":"Text","length":40,"rule":{"kind":"city"}},' +
            '{"apiName":"MailingPostalCode","type":"Text","length":20,"rule":{"kind":"postalCode"}},' +
            '{"apiName":"AccountId","type":"Lookup","referenceTo":"Account","rule":{"kind":"household",' +
            '"share":0.2,"size":[2,4],"solo":true,"accountName":"{LastName} Household",' +
            '"accountFlag":"PW_Is_Household__c","managerFlag":"PW_Manages_Household__c"}},' +
            '{"apiName":"PW_Guardian__c","type":"Lookup","referenceTo":"Contact","rule":{"kind":"guardian",' +
            '"birthdate":"Birthdate","minorBelow":18}},' +
            '{"apiName":"PW_Manages_Household__c","type":"Checkbox","rule":{"kind":"bool","p":0.1}},' +
            '{"apiName":"PW_Seed_Ref__c","type":"Text","rule":{"kind":"sampleKey"}}]}';
        String accounts =
            '{"apiName":"Account","count":15,"dependsOn":["Contact"],"name":{"type":"Standard"},"fields":[' +
            '{"apiName":"Name","type":"Text","length":255,"rule":{"kind":"company"}},' +
            '{"apiName":"PW_Is_Household__c","type":"Checkbox","rule":{"kind":"bool","p":0.5}},' +
            '{"apiName":"PW_Seed_Ref__c","type":"Text","rule":{"kind":"sampleKey"}}]}';
        PW_SampleDataPlanReader.Plan plan = PW_SampleDataPlanReader.parse(
            '{"version":1,"words":{},"objects":[' + people + ',' + accounts + ']}'
        );
        plan.words = words;
        PW_SampleDataPlanReader.cached = plan;
        return plan;
    }

    private static PW_SampleDataRules rules(String seed, PW_SampleDataPlanReader.Plan plan) {
        PW_SampleDataRules result = new PW_SampleDataRules(seed, plan, new PW_SampleDataRules.State());
        result.today = TODAY;
        return result;
    }

    private static PW_SampleDataRules.Draft draft(PW_SampleDataRules rules, SObject record, Integer index) {
        PW_SampleDataRules.Draft result = new PW_SampleDataRules.Draft();
        result.rules = rules;
        result.planObject = new PW_SampleDataPlanReader.PlanObject();
        result.planObject.apiName = String.valueOf(record.getSObjectType());
        result.record = record;
        result.index = index;
        result.field = new PW_SampleDataPlanReader.PlanField();
        result.field.apiName = 'Description';
        result.field.type = 'Text';
        return result;
    }

    private static Object value(PW_SampleDataRules.Draft draft, String ruleJson) {
        draft.random = draft.rules.random('test', draft.index);
        return draft.rules.valueOf(draft, (Map<String, Object>) JSON.deserializeUntyped(ruleJson));
    }

    private static Integer ageOn(Date born) {
        Integer age = TODAY.year() - born.year();
        return Date.newInstance(TODAY.year(), born.month(), born.day()) > TODAY ? age - 1 : age;
    }

    @IsTest
    static void peopleKindsGiveWhatThePlanAsks() {
        System.runAs(admin()) {
            PW_SampleDataPlanReader.Plan plan = usePlan();
            PW_SampleDataRules rules = rules('42', plan);
            PW_SampleDataRules.Draft person = draft(rules, new Contact(), 6);
            Set<String> firstNames = new Set<String>(rules.words('firstNames'));
            Set<String> lastNames = new Set<String>(rules.words('lastNames'));

            String first = (String) value(person, '{"kind":"firstName"}');
            String last = (String) value(person, '{"kind":"lastName"}');
            String full = (String) value(person, '{"kind":"fullName"}');
            String email = (String) value(person, '{"kind":"email"}');
            String phone = (String) value(person, '{"kind":"phone"}');
            List<String> companies = new List<String>();
            for (Integer index = 0; index < 21; index++) {
                companies.add((String) value(draft(rules, new Account(), index), '{"kind":"company"}'));
            }

            Assert.isTrue(firstNames.contains(first), 'firstName comes from the word list: ' + first);
            Assert.isTrue(lastNames.contains(last), 'lastName comes from the word list: ' + last);
            Assert.isTrue(
                firstNames.contains(full.substringBefore(' ')) && lastNames.contains(full.substringAfter(' ')),
                'fullName is a first and a last name: ' + full
            );
            Assert.isTrue(
                email.endsWith('.7@example.org') && email == email.toLowerCase(),
                'email is lower case, numbered, at example.org: ' + email
            );
            Assert.isTrue(PHONE_NUMBER.matcher(phone).matches(), 'phone is in the 555-01xx range: ' + phone);
            Assert.areEqual(rules.words('companies')[0], companies[0], 'companies come in turn');
            Assert.areEqual(21, new Set<String>(companies).size(), 'a company never repeats');
            Assert.areEqual(rules.words('companies')[0] + ' 2', companies[20], 'the second round is numbered');
            Assert.areEqual(
                first,
                value(draft(rules('42', plan), new Contact(), 6), '{"kind":"firstName"}'),
                'the same seed gives the same value'
            );
        }
    }

    @IsTest
    static void familyHouseholdNamesNeverRepeat() {
        System.runAs(admin()) {
            PW_SampleDataPlanReader.Plan plan = usePlan();
            plan.words.put('lastNames', new List<String>{ 'Lee' });
            PW_SampleDataRules rules = rules('42', plan);
            rules.usedValues('household:Account').add('Lee Household');
            PW_SampleDataRules.Draft manager = draft(rules, new Contact(LastName = 'Lee'), 0);
            manager.planObject = plan.objectNamed('Contact');
            PW_SampleDataHouseholdNames names = new PW_SampleDataHouseholdNames(manager);

            String name = names.familyName('{LastName} Household', 'Account');

            Assert.areEqual('Lee-Lee Household', name, 'after 20 tries two draws are joined');
            Assert.areEqual('Lee-Lee', manager.record.get('LastName'), 'the manager takes the joined name');
            Assert.areEqual('Description', manager.field.apiName, 'the draft gets its own field back');
        }
    }

    @IsTest
    static void byAgeFollowsTheContactsAge() {
        System.runAs(admin()) {
            PW_SampleDataPlanReader.Plan plan = usePlan();
            List<Contact> made = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        Contact.LastName => 'Young',
                        Contact.Birthdate => TODAY.addYears(-10)
                    },
                    new Map<SObjectField, Object>{
                        Contact.LastName => 'Grown',
                        Contact.Birthdate => TODAY.addYears(-40)
                    }
                }
            );
            Contact child = made[0];
            Contact grown = made[1];
            PW_SampleDataRules rules = rules('42', plan);
            rules.state.ids.put('Contact', new List<Id>{ child.Id, grown.Id });
            String rule =
                '{"kind":"byAge","contact":"PW_Contact__c","minorBelow":18,' +
                '"minor":{"kind":"const","value":"Guardian"},"adult":{"kind":"const","value":"Self"}}';

            Object forChild = value(draft(rules, new PW_Waiver_Acceptance__c(PW_Contact__c = child.Id), 0), rule);
            Object forAdult = value(draft(rules, new PW_Waiver_Acceptance__c(PW_Contact__c = grown.Id), 1), rule);
            Object forNobody = value(draft(rules, new PW_Waiver_Acceptance__c(), 2), rule);

            Assert.areEqual('Guardian', forChild, 'a minor takes the minor rule');
            Assert.areEqual('Self', forAdult, 'an adult takes the adult rule');
            Assert.areEqual('Self', forNobody, 'with no Contact, the adult rule applies');
        }
    }

    @IsTest
    static void twoHundredPeopleWithHouseholdsStayWithinTheirCpuBudget() {
        System.runAs(admin()) {
            PW_SampleDataPlanReader.Plan plan = usePlan();
            PW_SampleDataRules rules = rules('42', plan);
            rules.state.counts.put('Contact', 200);
            PW_SampleDataPlanReader.PlanObject people = plan.objectNamed('Contact');

            Integer cpuBefore = Limits.getCpuTime();
            List<SObject> made = new List<SObject>();
            for (Integer index = 0; index < 200; index++) {
                made.add(rules.make(people, index));
            }
            Integer cpu = Limits.getCpuTime() - cpuBefore;
            List<SObject> again = new List<SObject>();
            PW_SampleDataRules sameSeed = rules('42', plan);
            sameSeed.state.counts.put('Contact', 200);
            for (Integer index = 0; index < 5; index++) {
                again.add(sameSeed.make(people, index));
            }

            Assert.isTrue(cpu < 2000, 'making 200 people with households stays within 2000 ms of CPU: ' + cpu);
            for (Integer index = 0; index < 5; index++) {
                Assert.areEqual(
                    made[index].getPopulatedFieldsAsMap().toString(),
                    again[index].getPopulatedFieldsAsMap().toString(),
                    'the same seed gives the same person'
                );
            }
        }
    }

    // Checks one household: one last name and street, one manager, and every minor's guardian is an
    // adult in it. Returns how many minors it has.
    private static Integer checkHousehold(List<Contact> members, Map<Id, Contact> byId) {
        Integer managers = 0;
        Integer minors = 0;
        for (Contact member : members) {
            Assert.areEqual(members[0].LastName, member.LastName, 'a household shares one last name');
            Assert.areEqual(members[0].MailingStreet, member.MailingStreet, 'a household shares one street');
            managers += member.PW_Manages_Household__c ? 1 : 0;
            if (ageOn(member.Birthdate) >= 18) {
                Assert.isNull(member.PW_Guardian__c, 'an adult has no guardian');
                continue;
            }
            minors++;
            Contact guardian = byId.get(member.PW_Guardian__c);
            Assert.isNotNull(guardian, 'every sample minor has a guardian');
            Assert.isTrue(ageOn(guardian.Birthdate) >= 18, 'the guardian is an adult');
            Assert.areEqual(member.AccountId, guardian.AccountId, 'the guardian lives in the same household');
        }
        Assert.areEqual(1, managers, 'one person manages each household');
        return minors;
    }

    @IsTest
    static void householdsAndGuardiansHangTogether() {
        System.runAs(admin()) {
            usePlan();
            PW_SampleDataJob job = new PW_SampleDataJob(
                '42',
                new Map<String, Integer>{ 'Contact' => 200, 'Account' => 0 }
            );

            Boolean more = job.runStep();

            List<Contact> people = [
                SELECT
                    Id,
                    FirstName,
                    LastName,
                    Email,
                    Phone,
                    Birthdate,
                    MailingStreet,
                    MailingCity,
                    MailingPostalCode,
                    AccountId,
                    Account.Name,
                    Account.PW_Is_Household__c,
                    PW_Guardian__c,
                    PW_Manages_Household__c
                FROM Contact
                WHERE PW_Seed_Ref__c LIKE 'sd-%'
                WITH SYSTEM_MODE
            ];
            Map<Id, Contact> byId = new Map<Id, Contact>(people);
            Map<Id, List<Contact>> households = new Map<Id, List<Contact>>();
            for (Contact person : people) {
                Assert.isNotNull(person.AccountId, 'every sample person has a household Account');
                Assert.isTrue(person.Account.PW_Is_Household__c, 'the Account is flagged as a household');
                Assert.isTrue(person.Email.endsWith('@example.org'), 'every email is at example.org: ' + person.Email);
                Assert.isTrue(PHONE_NUMBER.matcher(person.Phone).matches(), 'every phone is 555-01xx: ' + person.Phone);
                Assert.isTrue(
                    person.MailingStreet != null && person.MailingCity != null && person.MailingPostalCode != null,
                    'every address has a street, a city, and a postal code'
                );
                if (!households.containsKey(person.AccountId)) {
                    households.put(person.AccountId, new List<Contact>());
                }
                households.get(person.AccountId).add(person);
            }
            Integer families = 0;
            Integer minors = 0;
            for (List<Contact> members : households.values()) {
                minors += checkHousehold(members, byId);
                families += members.size() > 1 ? 1 : 0;
            }

            Assert.isFalse(more, '200 people load in one step');
            Assert.areEqual(200, people.size(), 'every planned person is loaded');
            Assert.isTrue(families > 0 && minors > 0, 'some households are families with minors: ' + families);
            Assert.isTrue(
                households.size() > people.size() / 2,
                'everyone outside a family has a household of their own'
            );
        }
    }
}
