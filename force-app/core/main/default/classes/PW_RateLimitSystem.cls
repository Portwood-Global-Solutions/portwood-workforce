/**
 * Record access for `PW_RateLimiter`.
 *
 * Why system mode and without sharing: rate limits guard guest requests (sign-in, apply), and the
 * portal guest user holds no object permissions or sharing. Buckets hold only a digest, a window
 * start, and a count; nothing here returns data to a client.
 */
public without sharing class PW_RateLimitSystem {
    private static final Integer MAX_ROWS = 2000;

    /**
     * Reads and locks buckets by digest so parallel requests count one at a time.
     * @param digests bucket digests
     * @return the existing buckets
     */
    public static List<PW_Rate_Limit_Bucket__c> lockBuckets(Set<String> digests) {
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
     * Inserts new buckets and updates existing ones, matching on the digest.
     * @param buckets the buckets to save
     */
    public static void saveBuckets(List<PW_Rate_Limit_Bucket__c> buckets) {
        Database.upsert(buckets, PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c, true, AccessLevel.SYSTEM_MODE);
    }
}
