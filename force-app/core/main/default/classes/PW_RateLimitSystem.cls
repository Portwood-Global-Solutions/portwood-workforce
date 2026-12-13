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
     * Updates existing buckets and inserts new ones. A new bucket whose digest a parallel request
     * saved first is not saved; its digest is returned so the caller can lock that bucket and
     * count again (red team RT-09). Any other failure throws.
     * @param buckets the buckets to save
     * @return the digests of new buckets that already existed
     */
    public static Set<String> saveBuckets(List<PW_Rate_Limit_Bucket__c> buckets) {
        List<PW_Rate_Limit_Bucket__c> inserts = new List<PW_Rate_Limit_Bucket__c>();
        List<PW_Rate_Limit_Bucket__c> updates = new List<PW_Rate_Limit_Bucket__c>();
        for (PW_Rate_Limit_Bucket__c bucket : buckets) {
            if (bucket.Id == null) {
                inserts.add(bucket);
            } else {
                updates.add(bucket);
            }
        }
        if (!updates.isEmpty()) {
            Database.update(updates, AccessLevel.SYSTEM_MODE);
        }
        Set<String> duplicates = new Set<String>();
        if (inserts.isEmpty()) {
            return duplicates;
        }
        List<Database.SaveResult> results = Database.insert(inserts, false, AccessLevel.SYSTEM_MODE);
        for (Integer i = 0; i < results.size(); i++) {
            if (results[i].isSuccess()) {
                continue;
            }
            if (!isDuplicate(results[i])) {
                throw new PW_Exception('A rate limit bucket could not be saved: ' + results[i].getErrors());
            }
            duplicates.add(inserts[i].PW_Bucket_Digest__c);
        }
        return duplicates;
    }

    private static Boolean isDuplicate(Database.SaveResult result) {
        for (Database.Error error : result.getErrors()) {
            if (String.valueOf(error.getStatusCode()) == DUPLICATE) {
                return true;
            }
        }
        return false;
    }
}
