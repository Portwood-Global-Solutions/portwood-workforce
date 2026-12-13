/**
 * Tests for PW_SampleDataRules (card SET-008): each of the 17 basic rule kinds gives the value the
 * plan asks for, the same seed gives the same value, and other kinds go to the class that handles
 * them. Public so the rules can find EchoKinds by name.
 */
@IsTest(
    testFor='ApexClass:PW_SampleDataRules, ApexClass:PW_SampleDataRandom, ApexClass:PW_SampleDataChoices, ApexClass:PW_SampleDataTimes, ApexClass:PW_SampleDataRecords'
)
public class PW_SampleDataRulesTest {
    private static final Date TODAY = Date.newInstance(2027, 1, 15);

    /** Stands in for a SET-009 kind class: gives back the rule's `echo`. */
    public class EchoKinds implements PW_SampleDataRules.KindSet {
        /**
         * Gives back the rule's echo value.
         * @param draft the record being made
         * @param rule the rule
         * @return the rule's echo value
         */
        public Object value(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
            return rule.get('echo');
        }
    }

    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    private static PW_SampleDataRules rules(String seed) {
        PW_SampleDataRules result = new PW_SampleDataRules(
            seed,
            new PW_SampleDataPlanReader.Plan(),
            new PW_SampleDataRules.State()
        );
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
        result.random = rules.random('test', index);
        return result;
    }

    private static Object value(PW_SampleDataRules rules, PW_SampleDataRules.Draft draft, String ruleJson) {
        PW_SampleDataPlanReader.PlanField field = new PW_SampleDataPlanReader.PlanField();
        field.apiName = 'Description';
        field.type = 'Text';
        field.referenceTo = 'Account';
        field.values = new List<String>{ 'A', 'B', 'C' };
        draft.rules = rules;
        draft.field = field;
        draft.random = rules.random('test', draft.index);
        return rules.valueOf(draft, (Map<String, Object>) JSON.deserializeUntyped(ruleJson));
    }

    private static PW_SampleDataPlanReader.PlanObject planObject(String objectJson) {
        String plan = '{"version":1,"words":{},"objects":[' + objectJson + ']}';
        return PW_SampleDataPlanReader.parse(plan).objects[0];
    }

    @IsTest
    static void randomStreamsMatchTheSampleDataTool() {
        System.runAs(admin()) {
            PW_SampleDataRandom random = new PW_SampleDataRandom('42|PW_Shift__c.PW_Start__c|0');
            Double first = random.next();
            Double second = random.next();
            Integer third = random.between(1, 100);

            Assert.isTrue(
                Math.abs(first - 0.23730283812619746) < 0.000000001,
                'the first number matches the tool: ' + first
            );
            Assert.isTrue(
                Math.abs(second - 0.7132493034005165) < 0.000000001,
                'the second number matches the tool: ' + second
            );
            Assert.areEqual(9, third, 'a whole number matches the tool');
            Assert.areEqual(
                'B',
                new PW_SampleDataRandom('x').weighted(new List<Object>{ 'A', 'B' }, new List<Object>{ 0, 1 }),
                'a zero weight is never picked'
            );
        }
    }

    @IsTest
    static void everyRandomCallMatchesTheSampleDataTool() {
        System.runAs(admin()) {
            // Known values from tools/generators/model/random.ts for the seed text demo|Contact.Email|7.
            PW_SampleDataRandom random = new PW_SampleDataRandom('demo|Contact.Email|7');
            Double first = random.next();
            Integer whole = random.between(0, 99);
            Double half = 0.5;
            Boolean coin = random.chance(half);
            Object picked = random.pick(new List<Object>{ 'a', 'b', 'c', 'd' });
            Object weighted = random.weighted(new List<Object>{ 'x', 'y', 'z' }, new List<Object>{ 1, 2, 3 });

            Assert.isTrue(Math.abs(first - 0.9317112481221557) < 0.000000001, 'next matches the tool: ' + first);
            Assert.areEqual(67, whole, 'between matches the tool');
            Assert.isFalse(coin, 'chance matches the tool');
            Assert.areEqual('a', picked, 'pick matches the tool');
            Assert.areEqual('x', weighted, 'weighted matches the tool');
        }
    }

    @IsTest
    static void valueKindsGiveWhatThePlanAsks() {
        System.runAs(admin()) {
            PW_SampleDataRules rules = rules('42');
            PW_SampleDataRules.Draft draft = draft(rules, new Account(), 4);

            Assert.isNull(value(rules, draft, '{"kind":"blank"}'), 'blank leaves the field empty');
            Assert.isNull(
                value(rules, draft, '{"kind":"const","value":"x","blank":1}'),
                'a blank chance of 1 always leaves it empty'
            );
            Assert.areEqual(true, value(rules, draft, '{"kind":"bool","p":1}'), 'bool with p 1 is true');
            Assert.areEqual(false, value(rules, draft, '{"kind":"bool","p":0}'), 'bool with p 0 is false');
            Assert.areEqual('Open', value(rules, draft, '{"kind":"const","value":"Open"}'), 'const gives its value');
            Assert.areEqual(
                UserInfo.getUserId(),
                value(rules, draft, '{"kind":"currentUser"}'),
                'currentUser is the running user'
            );
            Assert.areEqual(
                'Slug-5',
                value(rules, draft, '{"kind":"pattern","pattern":"Slug-{n}"}'),
                'pattern counts from 1'
            );
            Assert.areEqual(
                'y',
                value(rules, draft, '{"kind":"list","unique":true,"values":["x","y","z"]}'),
                'a unique list takes each value in turn'
            );
            Assert.isTrue(
                new Set<String>{ 'x', 'y' }
                    .contains((String) value(rules, draft, '{"kind":"list","values":["x","y"]}')),
                'a list picks one of its values'
            );
            Assert.areEqual(
                5.25,
                value(rules, draft, '{"kind":"number","min":5.25,"max":5.25,"scale":2}'),
                'number stays in its range and scale'
            );
            Assert.areEqual('B', value(rules, draft, '{"kind":"pick","weights":[0,1,0]}'), 'pick follows the weights');
            Assert.areEqual('C', value(rules, draft, '{"kind":"pick","values":["C"]}'), 'pick may list its own values');
            String picks = (String) value(rules, draft, '{"kind":"picks","max":3}');
            Assert.isTrue(
                picks.length() > 0 && picks.split(';').size() <= 3,
                'picks chooses one to max values: ' + picks
            );
            Assert.areEqual(
                'sd-b88484266214-5',
                rules.valueOf(draft(rules, new PW_Tag__c(), 4), new Map<String, Object>{ 'kind' => 'sampleKey' }),
                'sampleKey matches the tool'
            );
            Assert.areNotEqual(
                value(rules('7'), draft, '{"kind":"sampleKey"}'),
                value(rules, draft, '{"kind":"sampleKey"}'),
                'another seed gives other keys'
            );
            Assert.areEqual(
                value(rules('42'), draft, '{"kind":"picks","max":3}'),
                picks,
                'the same seed gives the same value'
            );
        }
    }

    @IsTest
    static void timeKindsCountFromTodayAndOtherFields() {
        System.runAs(admin()) {
            PW_SampleDataRules rules = rules('42');
            Datetime noon = Datetime.newInstance(TODAY, Time.newInstance(12, 0, 0, 0));
            PW_SampleDataRules.Draft contact = draft(
                rules,
                new Contact(Birthdate = TODAY, PW_Last_Nudged_On__c = noon),
                0
            );
            PW_SampleDataRules.Draft availability = draft(
                rules,
                new PW_Availability__c(PW_Start_Time__c = Time.newInstance(9, 0, 0, 0)),
                0
            );

            Assert.areEqual(
                TODAY.addDays(3),
                value(rules, contact, '{"kind":"date","days":[3,3]}'),
                'date counts days from today'
            );
            Datetime starts = (Datetime) value(rules, contact, '{"kind":"datetime","days":[1,1],"hours":[10,10]}');
            Assert.areEqual(TODAY.addDays(1), starts.date(), 'datetime counts days from today');
            Assert.areEqual(10, starts.hour(), 'datetime keeps to its hours');
            Time opens = (Time) value(rules, contact, '{"kind":"time","hours":[9,9]}');
            Assert.isTrue(
                opens.hour() == 9 && (opens.minute() == 0 || opens.minute() == 30),
                'time keeps to its hours, on the hour or half hour'
            );
            Assert.areEqual(
                TODAY.addDays(2),
                value(rules, contact, '{"kind":"offset","from":"Birthdate","days":[2,2]}'),
                'a date offset adds days'
            );
            Assert.areEqual(
                noon.addHours(3),
                value(rules, contact, '{"kind":"offset","from":"PW_Last_Nudged_On__c","hours":[3,3]}'),
                'a date-time offset adds hours'
            );
            Assert.areEqual(
                Time.newInstance(11, 30, 0, 0),
                value(rules, availability, '{"kind":"offset","from":"PW_Start_Time__c","minutes":[150,150]}'),
                'a time offset adds minutes'
            );
            Assert.isNull(
                value(rules, contact, '{"kind":"offset","from":"EmailBouncedDate"}'),
                'an offset from an empty field is empty'
            );
            Assert.isNull(
                value(rules, contact, '{"kind":"date","days":[1,1],"blank":1}'),
                'a time rule can be blank too'
            );
        }
    }

    @IsTest
    static void recordKindsPointAtRecordsMadeEarlier() {
        System.runAs(admin()) {
            List<Account> accounts = PW_TestDataFactory.createAccounts(3);
            PW_SampleDataRules rules = rules('42');
            rules.state.ids.put('Account', new List<Id>{ accounts[0].Id, accounts[1].Id, accounts[2].Id });
            PW_SampleDataRules.Draft fifth = draft(rules, new Contact(AccountId = accounts[1].Id), 4);
            PW_SampleDataPlanReader.PlanField master = new PW_SampleDataPlanReader.PlanField();
            master.apiName = 'AccountId';
            master.type = 'MasterDetail';
            fifth.planObject.fields.add(master);

            Assert.areEqual(
                accounts[1].Id,
                value(rules, fifth, '{"kind":"parent","strategy":"spread"}'),
                'spread takes each parent in turn'
            );
            Assert.isTrue(
                rules.state.ids.get('Account').contains((Id) value(rules, fifth, '{"kind":"parent"}')),
                'parent picks a record made earlier'
            );
            Assert.areEqual(
                accounts[1].Name,
                value(rules, fifth, '{"kind":"copy","from":"AccountId","field":"Name"}'),
                'copy reads the parent field'
            );
            Assert.areEqual(
                1,
                value(rules, fifth, '{"kind":"sequence"}'),
                'sequence starts at 1 under a master record'
            );
            Assert.areEqual(
                2,
                value(rules, fifth, '{"kind":"sequence"}'),
                'sequence counts on under the same master record'
            );
            fifth.record.put('AccountId', accounts[2].Id);
            Assert.areEqual(
                1,
                value(rules, fifth, '{"kind":"sequence"}'),
                'sequence starts again under another master record'
            );
            Assert.isNull(value(rules('42'), fifth, '{"kind":"parent"}'), 'no parent is set before any is made');
            fifth.record.put('AccountId', null);
            Assert.isNull(
                value(rules, fifth, '{"kind":"copy","from":"AccountId","field":"Name"}'),
                'copy with no parent is empty'
            );
        }
    }

    @IsTest
    static void makesTheSameRecordForTheSameSeed() {
        System.runAs(admin()) {
            String fields =
                '[{"apiName":"LastName","type":"Text","length":5,"rule":{"kind":"const","value":"Sample"}},' +
                '{"apiName":"PW_Seed_Ref__c","type":"Text","rule":{"kind":"sampleKey"}},' +
                '{"apiName":"Birthdate","type":"Date","rule":{"kind":"date","days":[-9000,-7000]}},' +
                '{"apiName":"LeadSource","type":"Picklist","values":["Web","Other"],"rule":{"kind":"pick","weights":[1,1]}},' +
                '{"apiName":"DoNotCall","type":"Checkbox","rule":{"kind":"const","value":"true"}},' +
                '{"apiName":"Description","type":"LongText","writable":false,"rule":{"kind":"const","value":"never"}}]';
            PW_SampleDataPlanReader.PlanObject contact = planObject(
                '{"apiName":"Contact","count":3,"dependsOn":[],"name":{"type":"Standard"},"fields":' + fields + '}'
            );
            PW_SampleDataPlanReader.PlanObject tag = planObject(
                '{"apiName":"PW_Tag__c","count":4,"dependsOn":[],"name":{"type":"Text","rule":{"kind":"list","values":["X","Y"]}},"fields":[]}'
            );

            Contact first = (Contact) rules('42').make(contact, 0);
            Contact again = (Contact) rules('42').make(contact, 0);
            Contact second = (Contact) rules('42').make(contact, 1);

            Assert.areEqual(
                first.getPopulatedFieldsAsMap(),
                again.getPopulatedFieldsAsMap(),
                'the same seed makes the same record'
            );
            Assert.areEqual('Sampl', first.LastName, 'text is cut to the field length');
            Assert.areEqual('Web', first.LeadSource, 'the first record takes the first picklist value');
            Assert.areEqual('Other', second.LeadSource, 'the next record takes the next value');
            Assert.isTrue(first.DoNotCall, 'a checkbox takes true or false');
            Assert.isNull(first.Description, 'a field no permission set can edit is never written');
            Assert.areEqual(
                'Y 2',
                rules('42').make(tag, 3).get('Name'),
                'a listed name gets a round number once the list runs out'
            );
        }
    }

    @IsTest
    static void joinObjectPairsNeverRepeat() {
        System.runAs(admin()) {
            List<Account> accounts = PW_TestDataFactory.createAccounts(2);
            List<Contact> contacts = PW_TestDataFactory.createContacts(1);
            String fields =
                '[{"apiName":"AccountId","type":"Lookup","referenceTo":"Account","rule":{"kind":"parent"}},' +
                '{"apiName":"ReportsToId","type":"Lookup","referenceTo":"Contact","rule":{"kind":"parent"}}]';
            PW_SampleDataPlanReader.PlanObject pairs = planObject(
                '{"apiName":"Contact","count":3,"unique":["AccountId","ReportsToId"],"dependsOn":[],"name":{"type":"Standard"},"fields":' +
                    fields +
                    '}'
            );
            PW_SampleDataRules rules = rules('42');
            rules.state.ids.put('Account', new List<Id>{ accounts[0].Id, accounts[1].Id });
            rules.state.ids.put('Contact', new List<Id>{ contacts[0].Id });

            SObject first = rules.make(pairs, 0);
            SObject second = rules.make(pairs, 1);
            SObject third = rules.make(pairs, 2);

            Assert.areNotEqual(
                first.get('AccountId'),
                second.get('AccountId'),
                'the second record gets the other pair'
            );
            Assert.isNull(third, 'no record is made once every pair is used');
        }
    }

    @IsTest
    static void otherKindsGoToTheClassThatHandlesThem() {
        System.runAs(admin()) {
            PW_SampleDataRules rules = rules('42');
            PW_SampleDataRules.Draft draft = draft(rules, new Account(), 0);
            String missing;
            try {
                value(rules, draft, '{"kind":"teleport"}');
            } catch (PW_Exception error) {
                missing = error.getMessage();
            }
            String noField;
            List<Account> accounts = PW_TestDataFactory.createAccounts(1);
            rules.state.ids.put('Account', new List<Id>{ accounts[0].Id });
            try {
                new PW_SampleDataRecords()
                    .copyValue(
                        draft(rules, new Contact(AccountId = accounts[0].Id), 0),
                        'AccountId',
                        'PW_No_Such_Field__c'
                    );
            } catch (PW_Exception error) {
                noField = error.getMessage();
            }
            PW_SampleDataRules.KIND_SETS.put('teleport', 'PW_SampleDataRulesTest.EchoKinds');

            Assert.isTrue(missing.contains('teleport'), 'a kind with no class is refused by name: ' + missing);
            Assert.isTrue(
                noField.contains('PW_No_Such_Field__c'),
                'a copy of a missing field is refused by name: ' + noField
            );
            Assert.areEqual(
                'hello',
                value(rules('42'), draft, '{"kind":"teleport","echo":"hello"}'),
                'the class named for a kind gives its value'
            );
            Assert.isTrue(rules.words('towns').isEmpty(), 'a word list the plan lacks is empty');
            Assert.isTrue(rules.usedValues('x').add('a'), 'used values start empty');
        }
    }
}
