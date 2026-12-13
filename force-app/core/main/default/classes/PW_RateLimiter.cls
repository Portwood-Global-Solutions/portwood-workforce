/**
 * Fixed-window rate limits for guest requests, such as sign-in requests per email address and per
 * IP address (`PW_SourceNetwork` turns a request into its network). Each subject (for example
 * `email:someone@example.org`) is stored only as a SHA-256 digest in a `PW_Rate_Limit_Bucket__c`
 * record, through `PW_RateLimitSystem`.
 *
 * Buckets are read with a row lock, so parallel requests for one subject count one at a time. When
 * two requests both find no bucket and both make one, the second save fails as a duplicate; that
 * request then locks the bucket the first one saved and counts again (red team RT-09). A subject
 * that still cannot be counted is refused, never let through.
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
        require(keys != null && !keys.isEmpty(), 'tryAcquire needs at least one key');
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
        require(limitByKey != null && !limitByKey.isEmpty(), 'tryAcquire needs at least one key');
        List<Rule> rules = new List<Rule>();
        for (String key : limitByKey.keySet()) {
            rules.add(new Rule(key, limitByKey.get(key), windowSeconds));
        }
        return tryAcquire(rules);
    }

    /**
     * Counts requests against each rule, each with its own limit and window (for example 10 an
     * hour and 30 a day), in one query and one save per kind of save.
     * @param rules the rules; each key may appear once
     * @return for each rule's key, true when the request is allowed
     */
    public static Map<String, Boolean> tryAcquire(List<Rule> rules) {
        Tally tally = new Tally(rules);
        Set<String> digests = tally.digests();
        Set<String> failed = tally.countAndSave(digests, PW_RateLimitSystem.lockBuckets(digests));
        if (!failed.isEmpty()) {
            // A parallel request saved these buckets first. Lock what it saved and count again.
            failed = tally.countAndSave(failed, PW_RateLimitSystem.lockBuckets(failed));
        }
        return tally.allowedByKey(failed);
    }

    /**
     * Takes back what a rule counted earlier in this transaction, for example a code check that
     * turned out right when only wrong ones should count. Does nothing when the rule counted
     * nothing or its window has started again since.
     * @param rule a rule passed to `tryAcquire` in this transaction
     */
    public static void refund(Rule rule) {
        if (rule.counted != true) {
            return;
        }
        List<PW_Rate_Limit_Bucket__c> buckets = PW_RateLimitSystem.lockBuckets(
            new Set<String>{ PW_Digest.sha256Hex(rule.key) }
        );
        if (buckets.isEmpty() || buckets[0].PW_Window_Start__c != rule.countedWindowStart) {
            return;
        }
        buckets[0].PW_Count__c = Math.max(0, buckets[0].PW_Count__c - rule.cost);
        PW_RateLimitSystem.saveBuckets(buckets);
        rule.counted = false;
    }

    private static void require(Boolean valid, String message) {
        if (!valid) {
            throw new PW_Exception(message);
        }
    }

    /**
     * One call's count: the rules by the digest of their keys, and which requests were allowed.
     */
    @TestVisible
    private class Tally {
        private final Map<String, Rule> ruleByDigest = new Map<String, Rule>();
        private final Map<String, Boolean> allowedByDigest = new Map<String, Boolean>();

        /**
         * Digests the rules' keys.
         * @param rules the rules; each key may appear once
         */
        @TestVisible
        Tally(List<Rule> rules) {
            require(rules != null && !rules.isEmpty(), 'tryAcquire needs at least one rule');
            for (Rule rule : rules) {
                String digest = PW_Digest.sha256Hex(rule.key);
                require(!ruleByDigest.containsKey(digest), 'Each rate limit key may appear once');
                ruleByDigest.put(digest, rule);
            }
        }

        /**
         * The digests of every rule's key.
         * @return the digests
         */
        @TestVisible
        Set<String> digests() {
            return ruleByDigest.keySet();
        }

        /**
         * Counts a hit on each bucket, given the buckets already locked, and saves them.
         * @param digests the digests to count now
         * @param locked the existing buckets, read with a row lock
         * @return the digests whose new bucket could not be saved because a parallel request saved one
         */
        @TestVisible
        Set<String> countAndSave(Set<String> digests, List<PW_Rate_Limit_Bucket__c> locked) {
            Map<String, PW_Rate_Limit_Bucket__c> bucketByDigest = new Map<String, PW_Rate_Limit_Bucket__c>();
            for (PW_Rate_Limit_Bucket__c bucket : locked) {
                bucketByDigest.put(bucket.PW_Bucket_Digest__c, bucket);
            }
            List<String> later = new List<String>();
            List<PW_Rate_Limit_Bucket__c> buckets = new List<PW_Rate_Limit_Bucket__c>();
            for (String digest : digests) {
                if (ruleByDigest.get(digest).countsAfterOthers) {
                    later.add(digest);
                } else {
                    buckets.add(count(digest, bucketByDigest.get(digest)));
                }
            }
            // On the first pass only the other rules have answers yet. On a retry, an after-others
            // rule that was over its own limit also counts here, which keeps it refused.
            Boolean othersAllowed = !allowedByDigest.values().contains(false);
            for (String digest : later) {
                // Counted only when the request passed every other rule, so a refused request
                // never uses up a limit shared with everyone.
                allowedByDigest.put(digest, false);
                if (othersAllowed) {
                    buckets.add(count(digest, bucketByDigest.get(digest)));
                }
            }
            return PW_RateLimitSystem.saveBuckets(buckets);
        }

        // Every rule that is reached saves its row, even one that adds nothing, so requests that
        // count nothing do the same database work as requests that do (red team RT-13).
        private PW_Rate_Limit_Bucket__c count(String digest, PW_Rate_Limit_Bucket__c locked) {
            PW_Rate_Limit_Bucket__c bucket = locked == null
                ? new PW_Rate_Limit_Bucket__c(PW_Bucket_Digest__c = digest)
                : locked;
            allowedByDigest.put(digest, ruleByDigest.get(digest).countHit(bucket, Datetime.now()));
            return bucket;
        }

        /**
         * Which requests are allowed, by rule key. A request whose bucket could not be saved is
         * refused, never let through.
         * @param failed the digests that could not be counted
         * @return true for each key whose request is allowed
         */
        @TestVisible
        Map<String, Boolean> allowedByKey(Set<String> failed) {
            Map<String, Boolean> allowed = new Map<String, Boolean>();
            for (String digest : ruleByDigest.keySet()) {
                allowed.put(ruleByDigest.get(digest).key, !failed.contains(digest) && allowedByDigest.get(digest));
            }
            return allowed;
        }
    }

    /**
     * One limit: a subject, the most requests allowed in a window, the window, and how many
     * requests this call counts (1 unless `withCost` says otherwise).
     */
    public inherited sharing class Rule {
        /** The subject, for example `request:ip:` plus an address. */
        public String key { get; private set; }
        /** The most requests allowed in one window. */
        public Integer max { get; private set; }
        /** The window length in seconds. */
        public Integer windowSeconds { get; private set; }
        /** How many requests this call counts; usually 1. */
        public Integer cost { get; private set; }
        /** True when this rule counts only requests every other rule in the call allowed. */
        public Boolean countsAfterOthers { get; private set; }
        /** The subject's count after `tryAcquire` reached this rule; null when it never did. */
        public Decimal count { get; private set; }
        /** True when `tryAcquire` added this rule's cost to the subject's count. */
        public Boolean counted { get; private set; }
        private Datetime countedWindowStart;
        private Boolean countsOnlyAllowed = false;
        private Boolean countsNothing = false;
        private Rule firstOf;
        private Integer reserved = 0;

        /**
         * Builds a rule that counts one request.
         * @param key the subject
         * @param max the most requests allowed in one window, at least 1
         * @param windowSeconds the window length in seconds, at least 1
         */
        public Rule(String key, Integer max, Integer windowSeconds) {
            require(
                String.isNotBlank(key) && isPositive(max) && isPositive(windowSeconds),
                'Each rate limit needs a key, a max, and a window of at least 1'
            );
            this.key = key;
            this.max = max;
            this.windowSeconds = windowSeconds;
            this.cost = 1;
            this.countsAfterOthers = false;
        }

        /**
         * Counts a request only when every other rule in the same call allows it, for a limit
         * shared by everyone (such as wrong codes across the whole org) that a caller refused by
         * its own limits must not use up. When another rule refuses, this one counts nothing and
         * also answers false.
         * @return this rule
         */
        public Rule afterOthers() {
            this.countsAfterOthers = true;
            return this;
        }

        /**
         * Counts a request only when it is within the limit. By default a refused request is
         * counted too, so a caller who keeps trying stays blocked; a limit shared by everyone,
         * such as the org's daily emails, must not be used up by requests it refused.
         * @return this rule
         */
        public Rule onlyAllowed() {
            this.countsOnlyAllowed = true;
            return this;
        }

        /**
         * Answers as if counting, but adds nothing. The subject's row is still locked and saved,
         * so a request that must not count (such as one for an address that belongs to no one)
         * does the same database work as one that does (red team RT-13).
         * @return this rule
         */
        public Rule countNothing() {
            this.countsNothing = true;
            return this;
        }

        /**
         * Keeps part of the limit for requests that are the first in another rule's window, such
         * as each address's first email of the day: any other request is allowed only up to
         * `max - reserved`. The other rule must be in the same call and counted before this one,
         * so this rule must be `afterOthers` and the other must not.
         * @param first the rule whose first request in a window may use the kept part
         * @param reservedRequests how much of the limit to keep, from 0 to max - 1
         * @return this rule
         */
        public Rule keepForFirst(Rule first, Integer reservedRequests) {
            require(
                first != null && reservedRequests != null && reservedRequests >= 0 && reservedRequests < max,
                'A rate limit can keep from 0 to max - 1 for first requests'
            );
            this.firstOf = first;
            this.reserved = reservedRequests;
            return this;
        }

        /**
         * Counts several requests at once, such as a batch of emails.
         * @param requests how many requests to count, at least 1
         * @return this rule
         */
        public Rule withCost(Integer requests) {
            require(isPositive(requests), 'A rate limit cost must be at least 1');
            this.cost = requests;
            return this;
        }

        /**
         * Counts this rule's requests on a bucket, starting a new window when the last one ended.
         * @param bucket the bucket
         * @param now the time of the request
         * @return true when the request is within the limit
         */
        private Boolean countHit(PW_Rate_Limit_Bucket__c bucket, Datetime now) {
            Boolean windowOver =
                bucket.PW_Window_Start__c == null ||
                bucket.PW_Count__c == null ||
                bucket.PW_Window_Start__c.addSeconds(windowSeconds) <= now;
            if (windowOver) {
                bucket.PW_Window_Start__c = now;
                bucket.PW_Count__c = 0;
            }
            Boolean allowed = bucket.PW_Count__c + cost <= limitNow();
            counted = !countsNothing && (allowed || !countsOnlyAllowed);
            if (counted) {
                bucket.PW_Count__c += cost;
            }
            count = bucket.PW_Count__c;
            countedWindowStart = bucket.PW_Window_Start__c;
            return allowed;
        }

        // The limit for this request: all of max for the first request in the kept-for rule's
        // window, max less the kept part for any other.
        private Decimal limitNow() {
            return firstOf == null || firstOf.count == firstOf.cost ? max : max - reserved;
        }

        private Boolean isPositive(Integer value) {
            return value != null && value > 0;
        }
    }
}
