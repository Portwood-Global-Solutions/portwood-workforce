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
 *
 * A row shared by everyone (an `afterOthers` rule, such as the org's daily emails) is locked only
 * once every other rule in the call allowed the request and was saved, so a request its own
 * limits refuse never waits for that row or makes others wait (red team RT-14), even while it
 * races others to make its own rows. A shared row this transaction already holds is read with
 * the first query, since locking it again cannot wait: a caller that counts many requests in one
 * transaction locks it once.
 */
public inherited sharing class PW_RateLimiter {
    // The order rules are counted in: plain rules, then `ifOthersAllow`, then `afterOthers`.
    private static final Integer PLAIN = 0;
    private static final Integer IF_OTHERS_ALLOW = 1;
    private static final Integer SHARED = 2;
    // The shared rows this transaction has locked or made. Nobody else can lock them until it ends.
    private static final Set<String> HELD_SHARED_DIGESTS = new Set<String>();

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
     * hour and 30 a day). The request's own rules are read in one query and saved in one save
     * per kind of save; the `afterOthers` rules, when the others allow the request, in one more
     * of each.
     * @param rules the rules; each key may appear once
     * @return for each rule's key, true when the request is allowed
     */
    public static Map<String, Boolean> tryAcquire(List<Rule> rules) {
        Tally tally = new Tally(rules);
        // The own rows are saved before a shared row is locked: a request that raced another to
        // make one of them counts again on the row the other saved, so it reaches the shared row
        // only if that count allows it.
        Set<String> failed = tally.lockCountAndSave(tally.own(), tally.readFirst());
        if (failed.isEmpty() && tally.allowedBefore(SHARED)) {
            failed = tally.lockCountAndSave(tally.shared(), tally.unreadShared());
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
     * One call's count: the rules by the digest of their keys and by tier, and which requests
     * were allowed.
     */
    @TestVisible
    private class Tally {
        private final Map<String, Rule> ruleByDigest = new Map<String, Rule>();
        private final Map<String, Boolean> allowedByDigest = new Map<String, Boolean>();
        private final Map<String, PW_Rate_Limit_Bucket__c> lockedByDigest = new Map<String, PW_Rate_Limit_Bucket__c>();
        // The digests in each tier, and those of the tiers before each.
        private final List<Set<String>> tiers = new List<Set<String>>{
            new Set<String>(),
            new Set<String>(),
            new Set<String>()
        };
        private final List<Set<String>> before = new List<Set<String>>{
            new Set<String>(),
            new Set<String>(),
            new Set<String>()
        };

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
                tiers[rule.tier].add(digest);
            }
            before[IF_OTHERS_ALLOW].addAll(tiers[PLAIN]);
            before[SHARED].addAll(tiers[PLAIN]);
            before[SHARED].addAll(tiers[IF_OTHERS_ALLOW]);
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
         * The digests of the request's own rules: all but the `afterOthers` ones.
         * @return the digests
         */
        @TestVisible
        Set<String> own() {
            Set<String> found = digests().clone();
            found.removeAll(tiers[SHARED]);
            return found;
        }

        /**
         * The digests of the `afterOthers` rules.
         * @return the digests
         */
        Set<String> shared() {
            return tiers[SHARED];
        }

        /**
         * The rows read in the first query: the own rows, and the shared rows this transaction
         * already holds, since locking those again cannot wait.
         * @return the digests
         */
        Set<String> readFirst() {
            Set<String> first = digests().clone();
            first.removeAll(unreadShared());
            return first;
        }

        /**
         * The shared rows this transaction does not hold yet.
         * @return the digests
         */
        Set<String> unreadShared() {
            Set<String> unheld = tiers[SHARED].clone();
            unheld.removeAll(HELD_SHARED_DIGESTS);
            return unheld;
        }

        /**
         * Locks rows, counts a hit on each bucket, and saves them. A bucket a parallel request
         * saved first is locked and counted again.
         * @param digests the digests to count
         * @param toLock the digests whose rows are not read yet
         * @return the digests that still could not be counted
         */
        @TestVisible
        Set<String> lockCountAndSave(Set<String> digests, Set<String> toLock) {
            Set<String> failed = countAndSave(digests, PW_RateLimitSystem.lockBuckets(toLock));
            if (!failed.isEmpty()) {
                // A parallel request saved these buckets first. Lock what it saved and count again.
                // A later-tier rule counted on the first try stays counted if this count then
                // refuses the request: a race can only count more, never let more through.
                failed = countAndSave(failed, PW_RateLimitSystem.lockBuckets(failed));
            }
            return failed;
        }

        /**
         * Counts a hit on each bucket, one tier of rules at a time, and saves them. A tier is
         * counted only when every rule of the tiers before it allowed the request.
         * @param digests the digests to count now
         * @param locked buckets just read with a row lock
         * @return the digests whose new bucket could not be saved because a parallel request saved one
         */
        @TestVisible
        Set<String> countAndSave(Set<String> digests, List<PW_Rate_Limit_Bucket__c> locked) {
            for (PW_Rate_Limit_Bucket__c bucket : locked) {
                lockedByDigest.put(bucket.PW_Bucket_Digest__c, bucket);
            }
            List<PW_Rate_Limit_Bucket__c> buckets = countTier(PLAIN, digests);
            if (allowedBefore(IF_OTHERS_ALLOW)) {
                buckets.addAll(countTier(IF_OTHERS_ALLOW, digests));
            }
            Set<String> reachedShared = new Set<String>();
            if (allowedBefore(SHARED)) {
                reachedShared = inTier(digests, SHARED);
                buckets.addAll(countTier(SHARED, digests));
            }
            Set<String> failed = PW_RateLimitSystem.saveBuckets(buckets);
            reachedShared.removeAll(failed);
            HELD_SHARED_DIGESTS.addAll(reachedShared);
            return failed;
        }

        /**
         * True when every rule of an earlier tier was reached and allowed the request.
         * @param tier PLAIN, IF_OTHERS_ALLOW, or SHARED
         * @return whether the tier is reached
         */
        Boolean allowedBefore(Integer tier) {
            Map<String, Boolean> answers = allowedByDigest.clone();
            answers.keySet().retainAll(before[tier]);
            return answers.size() == before[tier].size() && !answers.values().contains(false);
        }

        private List<PW_Rate_Limit_Bucket__c> countTier(Integer tier, Set<String> digests) {
            List<PW_Rate_Limit_Bucket__c> buckets = new List<PW_Rate_Limit_Bucket__c>();
            for (String digest : inTier(digests, tier)) {
                buckets.add(count(digest, lockedByDigest.get(digest)));
            }
            return buckets;
        }

        private Set<String> inTier(Set<String> digests, Integer tier) {
            Set<String> found = digests.clone();
            found.retainAll(tiers[tier]);
            return found;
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
         * refused, never let through, and a rule that was not reached answers false.
         * @param failed the digests that could not be counted
         * @return true for each key whose request is allowed
         */
        @TestVisible
        Map<String, Boolean> allowedByKey(Set<String> failed) {
            Map<String, Boolean> allowed = new Map<String, Boolean>();
            for (String digest : ruleByDigest.keySet()) {
                allowed.put(
                    ruleByDigest.get(digest).key,
                    !failed.contains(digest) && allowedByDigest.get(digest) == true
                );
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
        // When this rule is counted: PLAIN, IF_OTHERS_ALLOW, or SHARED.
        private Integer tier = PLAIN;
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
         * its own limits must not use up. Its row is locked only then, so a refused request never
         * waits for it or makes others wait (red team RT-14). When another rule refuses, this one
         * is not reached: it counts nothing and answers false.
         * @return this rule
         */
        public Rule afterOthers() {
            this.countsAfterOthers = true;
            this.tier = SHARED;
            return this;
        }

        /**
         * Counts a request only when every plain rule in the same call (one with neither this
         * option nor `afterOthers`) allows it, such as an address's requests per day, which a
         * request its network refused must not use up. Its row is read with the plain rules'.
         * When a plain rule refuses, this one is not reached: it counts nothing and answers false.
         * @return this rule
         */
        public Rule ifOthersAllow() {
            this.tier = Math.max(tier, IF_OTHERS_ALLOW);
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
