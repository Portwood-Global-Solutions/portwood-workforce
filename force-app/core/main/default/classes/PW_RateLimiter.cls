/**
 * Fixed-window rate limits for guest requests, such as sign-in requests per email address and per
 * IP address. Each subject (for example `email:someone@example.org`) is stored only as a SHA-256
 * digest in a `PW_Rate_Limit_Bucket__c` record, through `PW_RateLimitSystem`.
 */
public inherited sharing class PW_RateLimiter {
    /**
     * Counts one request for a subject and throws when it goes over the limit.
     * @param key the subject, for example `email:` plus a normalized address
     * @param max the most requests allowed in one window
     * @param windowSeconds the window length in seconds
     * @throws PW_Exception.RateLimitedException when this request is over the limit
     */
    public static void check(String key, Integer max, Integer windowSeconds) {
        if (!tryAcquire(new List<String>{ key }, max, windowSeconds).get(key)) {
            throw PW_Exception.rateLimited('Rate limit reached');
        }
    }

    /**
     * Counts one request for each subject and says which are still within the limit. A request
     * over the limit is still counted, so a caller that keeps trying stays blocked.
     * @param keys the subjects
     * @param max the most requests allowed in one window
     * @param windowSeconds the window length in seconds
     * @return for each subject, true when the request is allowed
     */
    public static Map<String, Boolean> tryAcquire(List<String> keys, Integer max, Integer windowSeconds) {
        if (keys == null || keys.isEmpty()) {
            throw new PW_Exception('tryAcquire needs at least one key');
        }
        Map<String, Integer> limitByKey = new Map<String, Integer>();
        for (String key : keys) {
            limitByKey.put(key, max);
        }
        return tryAcquire(limitByKey, windowSeconds);
    }

    /**
     * Counts one request for each subject, each with its own limit, in one query and one save.
     * @param limitByKey the most requests allowed per window, by subject
     * @param windowSeconds the window length in seconds
     * @return for each subject, true when the request is allowed
     */
    public static Map<String, Boolean> tryAcquire(Map<String, Integer> limitByKey, Integer windowSeconds) {
        Map<String, String> digestByKey = digestKeys(limitByKey, windowSeconds);
        Map<String, PW_Rate_Limit_Bucket__c> bucketByDigest = new Map<String, PW_Rate_Limit_Bucket__c>();
        for (PW_Rate_Limit_Bucket__c bucket : PW_RateLimitSystem.lockBuckets(new Set<String>(digestByKey.values()))) {
            bucketByDigest.put(bucket.PW_Bucket_Digest__c, bucket);
        }
        Datetime now = Datetime.now();
        Map<String, Boolean> allowed = new Map<String, Boolean>();
        for (String key : limitByKey.keySet()) {
            String digest = digestByKey.get(key);
            PW_Rate_Limit_Bucket__c bucket = bucketByDigest.get(digest);
            if (bucket == null) {
                bucket = new PW_Rate_Limit_Bucket__c(PW_Bucket_Digest__c = digest);
                bucketByDigest.put(digest, bucket);
            }
            countHit(bucket, windowSeconds, now);
            allowed.put(key, bucket.PW_Count__c <= limitByKey.get(key));
        }
        PW_RateLimitSystem.saveBuckets(bucketByDigest.values());
        return allowed;
    }

    private static Map<String, String> digestKeys(Map<String, Integer> limitByKey, Integer windowSeconds) {
        if (limitByKey == null || limitByKey.isEmpty() || !isPositive(windowSeconds)) {
            throw new PW_Exception('tryAcquire needs keys and a window of at least 1 second');
        }
        Map<String, String> digestByKey = new Map<String, String>();
        for (String key : limitByKey.keySet()) {
            if (String.isBlank(key) || !isPositive(limitByKey.get(key))) {
                throw new PW_Exception('Each rate limit needs a key and a max of at least 1');
            }
            digestByKey.put(key, PW_Digest.sha256Hex(key));
        }
        return digestByKey;
    }

    private static Boolean isPositive(Integer value) {
        return value != null && value > 0;
    }

    private static void countHit(PW_Rate_Limit_Bucket__c bucket, Integer windowSeconds, Datetime now) {
        Boolean windowOver =
            bucket.PW_Window_Start__c == null ||
            bucket.PW_Count__c == null ||
            bucket.PW_Window_Start__c.addSeconds(windowSeconds) <= now;
        if (windowOver) {
            bucket.PW_Window_Start__c = now;
            bucket.PW_Count__c = 0;
        }
        bucket.PW_Count__c += 1;
    }
}
