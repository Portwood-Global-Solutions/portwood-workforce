/**
 * The word rule kinds of the sample-data plan (card SET-009): sentence, paragraph, code, and digest,
 * as tools/sample-data/generate.ts makes them. A code never repeats within its field, and a digest
 * starts with the mark the sample-data tool uses to find what it loaded.
 */
public with sharing class PW_SampleDataWords implements PW_SampleDataRules.KindSet {
    /** The start of every sample digest (SAMPLE_DIGEST_MARK in tools/sample-data/generate.ts). */
    public static final String DIGEST_MARK = '5a3b1eda7a5eed00';
    private static final Integer MOST_TRIES = 1000;

    /**
     * The value of a word rule.
     * @param draft the record being made
     * @param rule the rule
     * @return the value
     */
    public Object value(PW_SampleDataRules.Draft draft, Map<String, Object> rule) {
        String kind = (String) rule.get('kind');
        Object result;
        switch on kind {
            when 'sentence' {
                result = sentence(draft);
            }
            when 'paragraph' {
                result = sentence(draft) + ' ' + sentence(draft) + ' ' + sentence(draft);
            }
            when 'code' {
                result = code(draft, PW_SampleDataRules.num(rule, 'length', 8).intValue());
            }
            when else {
                result = digest(draft);
            }
        }
        return result;
    }

    private static String sentence(PW_SampleDataRules.Draft draft) {
        return (String) draft.random.pick(draft.rules.words('sentences'));
    }

    // Letters and digits from the plan's code alphabet, drawn again until the code is new.
    private static String code(PW_SampleDataRules.Draft draft, Integer length) {
        String alphabet = draft.rules.words('codeAlphabet')[0];
        Set<String> used = draft.rules.usedValues('code:' + key(draft));
        for (Integer attempt = 0; attempt < MOST_TRIES; attempt++) {
            String code = '';
            for (Integer position = 0; position < length; position++) {
                Integer at = draft.random.between(0, alphabet.length() - 1);
                code += alphabet.substring(at, at + 1);
            }
            if (used.add(code)) {
                return code;
            }
        }
        throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'No new sample code is left for ' + key(draft));
    }

    // The mark, then the SHA-256 of the seed, field, and record number, 64 hex digits in all.
    private static String digest(PW_SampleDataRules.Draft draft) {
        String text = draft.rules.seed + '|' + key(draft) + '|' + draft.index;
        Blob hash = Crypto.generateDigest('SHA-256', Blob.valueOf(text));
        return (DIGEST_MARK + EncodingUtil.convertToHex(hash)).left(64);
    }

    private static String key(PW_SampleDataRules.Draft draft) {
        return draft.planObject.apiName + '.' + draft.field.apiName;
    }
}
