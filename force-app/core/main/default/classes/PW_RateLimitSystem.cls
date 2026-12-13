/**
 * Record access for `PW_RateLimiter`.
 *
 * Why system mode and without sharing: rate limits guard guest requests (sign-in, apply), and the
 * portal guest user holds no object permissions or sharing. Buckets hold only a digest, a window
 * start, and a count; nothing here returns data to a client.
 */
public without sharing class PW_RateLimitSystem {
    private static final Integer MAX_ROWS = 2000;
    private static final String DUPLICATE = 'DUPLICATE_VALUE';

    /**
     * Reads and locks buckets by digest so parallel requests count one at a time. No digests, no
     * query.
     * @param digests bucket digests
     * @return the existing buckets
     */
    public static List<PW_Rate_Limit_Bucket__c> lockBuckets(Set<String> digests) {
        if (digests.isEmpty()) {
            return new List<PW_Rate_Limit_Bucket__c>();
        }
        return [
            SELECT Id, PW_Bucket_Digest__c, PW_Window_Start__c, PW_Count__c
            FROM PW_Rate_Limit_Bucket__c
            WHERE PW_Bucket_Digest__c IN :digests
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
            FOR UPDATE
        ];
    }

    /**
     * Reads buckets by digest without a lock, for a count that only needs to know them, such as
     * the other rows of a limit spread over several (`PW_SharedLimit`).
     * @param digests bucket digests
     * @return the existing buckets
     */
    public static List<PW_Rate_Limit_Bucket__c> readBuckets(Set<String> digests) {
        return [
            SELECT Id, PW_Bucket_Digest__c, PW_Window_Start__c, PW_Count__c
            FROM PW_Rate_Limit_Bucket__c
            WHERE PW_Bucket_Digest__c IN :digests
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Updates existing buckets and inserts new ones, in one write. A new bucket whose digest a
     * parallel request saved first is not saved; its digest is returned so the caller can lock that
     * bucket and count again (red team RT-09). Any other failure throws.
     * @param buckets the buckets to save
     * @return the digests of new buckets that already existed
     */
    public static Set<String> saveBuckets(List<PW_Rate_Limit_Bucket__c> buckets) {
        Set<String> duplicates = new Set<String>();
        if (buckets.isEmpty()) {
            return duplicates;
        }
        List<Database.UpsertResult> results = Database.upsert(buckets, false, AccessLevel.SYSTEM_MODE);
        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                continue;
            }
            if (!isDuplicate(results[i].getErrors())) {
                throw new PW_Exception('A rate limit bucket could not be saved: ' + results[i].getErrors());
            }
            duplicates.add(buckets[i].PW_Bucket_Digest__c);
        }
        return duplicates;
    }

    private static Boolean isDuplicate(List<Database.Error> errors) {
        for (Database.Error error : errors) {
            if (String.valueOf(error.getStatusCode()) == DUPLICATE) {
                return true;
            }
        }
        return false;
    }
}
