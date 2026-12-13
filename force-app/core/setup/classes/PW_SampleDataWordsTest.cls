/**
 * Tests for PW_SampleDataWords (card SET-009): sentence, paragraph, code, and digest give the values
 * the plan asks for, codes never repeat within a field, and the same seed gives the same value.
 */
@IsTest(testFor='ApexClass:PW_SampleDataWords')
private class PW_SampleDataWordsTest {
    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    private static PW_SampleDataRules rules(String seed) {
        PW_SampleDataPlanReader.Plan plan = new PW_SampleDataPlanReader.Plan();
        plan.words = PW_SampleDataPlanReader.read().words;
        return new PW_SampleDataRules(seed, plan, new PW_SampleDataRules.State());
    }

    private static Object value(PW_SampleDataRules rules, Integer index, Map<String, Object> rule) {
        PW_SampleDataRules.Draft draft = new PW_SampleDataRules.Draft();
        draft.rules = rules;
        draft.planObject = new PW_SampleDataPlanReader.PlanObject();
        draft.planObject.apiName = 'PW_Shift__c';
        draft.record = new PW_Shift__c();
        draft.index = index;
        draft.field = new PW_SampleDataPlanReader.PlanField();
        draft.field.apiName = 'PW_Check_In_Ref__c';
        draft.random = rules.random('PW_Shift__c.PW_Check_In_Ref__c', index);
        return rules.valueOf(draft, rule);
    }

    @IsTest
    static void wordKindsGiveWhatThePlanAsks() {
        System.runAs(admin()) {
            PW_SampleDataRules rules = rules('42');
            Set<String> sentences = new Set<String>(rules.words('sentences'));

            String sentence = (String) value(rules, 0, new Map<String, Object>{ 'kind' => 'sentence' });
            String paragraph = (String) value(rules, 0, new Map<String, Object>{ 'kind' => 'paragraph' });
            String digest = (String) value(rules, 4, new Map<String, Object>{ 'kind' => 'digest' });
            Integer sentencesIn = 0;
            for (String each : sentences) {
                sentencesIn += paragraph.countMatches(each);
            }

            Assert.isTrue(sentences.contains(sentence), 'sentence comes from the list');
            Assert.areEqual(3, sentencesIn, 'a paragraph is three sentences: ' + paragraph);
            Assert.areEqual(64, digest.length(), 'a digest is 64 characters');
            Assert.isTrue(digest.startsWith(PW_SampleDataWords.DIGEST_MARK), 'a digest starts with the sample mark');
            Assert.isTrue(Pattern.matches('[0-9a-f]{64}', digest), 'a digest is hex: ' + digest);
            Assert.areEqual(
                digest,
                value(rules('42'), 4, new Map<String, Object>{ 'kind' => 'digest' }),
                'the same seed gives the same digest'
            );
            Assert.areNotEqual(
                digest,
                value(rules('42'), 5, new Map<String, Object>{ 'kind' => 'digest' }),
                'another record gives another digest'
            );
        }
    }

    @IsTest
    static void codesUseTheAlphabetAndNeverRepeat() {
        System.runAs(admin()) {
            PW_SampleDataRules rules = rules('42');
            String alphabet = rules.words('codeAlphabet')[0];
            Set<String> codes = new Set<String>();
            Integer attempts = 300;

            for (Integer index = 0; index < attempts; index++) {
                codes.add((String) value(rules, index, new Map<String, Object>{ 'kind' => 'code', 'length' => 2 }));
            }
            String eight = (String) value(rules('42'), 0, new Map<String, Object>{ 'kind' => 'code' });

            Assert.areEqual(attempts, codes.size(), 'a code never repeats within its field');
            for (String code : codes) {
                Assert.isTrue(code.length() == 2 && alphabet.containsAny(code), 'a code has its length: ' + code);
                for (Integer at = 0; at < code.length(); at++) {
                    Assert.isTrue(alphabet.contains(code.substring(at, at + 1)), 'a code uses the alphabet: ' + code);
                }
            }
            Assert.areEqual(8, eight.length(), 'a code is 8 characters unless the rule says otherwise');
            Assert.areEqual(
                eight,
                value(rules('42'), 0, new Map<String, Object>{ 'kind' => 'code' }),
                'the same seed gives the same code'
            );
        }
    }
}
