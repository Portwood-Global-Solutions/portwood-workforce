/**
 * A limit the whole org shares, such as Sign-In Emails per Day, counted so that a request holds a
 * row everyone needs only for its last moment (red team RT-15).
 *
 * The count is spread over several rows: one per 10 of the limit, at least 1 and at most 16. Row 0
 * is the limit's own key, as a one-row count stores it, and row n is the key plus `#n`. Making a
 * `PW_SharedLimit` marks a savepoint. The caller then does its work and calls `count` as its last
 * step, which locks one row picked at random, reads the other rows without a lock, and checks the
 * limit against their sum. When the limit refuses, everything since the savepoint is undone, the
 * records saved and the jobs queued alike, so nothing past the limit is kept. A request waits only
 * for requests that picked the same row, and only for their last step.
 *
 * Requests counting at the same moment on other rows do not see each other's counts, so the total
 * can pass the limit by at most one request per row less one (rows - 1, times the cost). The row is
 * locked before the others are read, which is what keeps it to that. All rows count one window: a
 * row whose window ended starts again with the window of the rows still counting, so they end
 * together.
 *
 * In one transaction, each count after the first uses the row the transaction already holds and
 * the other rows as it first read them, so a transaction that counts many requests (tests, batch
 * jobs) locks one row and reads the others once. A guest request counts once.
 */
public inherited sharing class PW_SharedLimit {
    /** The most rows one limit is spread over. */
    public static final Integer MAX_ROWS = 16;
    private static final Integer LIMIT_PER_ROW = 10;
    // The rows this transaction holds, by limit key: the row it counts on and the others as read.
    private static final Map<String, Rows> HELD_BY_KEY = new Map<String, Rows>();
    private static final Map<String, List<String>> DIGESTS_BY_KEY = new Map<String, List<String>>();

    /** The rule counted. After `count`, its `count` is the total this request saw. */
    public PW_RateLimiter.Rule rule { get; private set; }
    /** How many rows the count is spread over. */
    public Integer rows { get; private set; }
    private final Savepoint start;
    private Rows used;
    private Boolean allowed;

    /**
     * Starts a count: marks the savepoint that `count` goes back to when the limit refuses.
     * @param rule the limit, for example the org's emails per day
     */
    public PW_SharedLimit(PW_RateLimiter.Rule rule) {
        if (rule == null) {
            throw new PW_Exception('A shared limit needs a rule');
        }
        this.rule = rule;
        this.rows = rowsFor(rule.max);
        this.start = Database.setSavepoint();
    }

    /**
     * How many rows a limit is spread over: one per 10 of it, at least 1 and at most 16, so a race
     * passes it by less than a tenth.
     * @param max the limit
     * @return the number of rows
     */
    public static Integer rowsFor(Integer max) {
        return Math.max(1, Math.min(MAX_ROWS, max / LIMIT_PER_ROW));
    }

    /**
     * Whether the limit would allow one more request now, read without a lock and without counting,
     * so a caller can refuse a request before doing any of its work.
     * @return true when the total is below the limit
     */
    public Boolean isOpen() {
        Rows held = HELD_BY_KEY.get(rule.key);
        List<PW_Rate_Limit_Bucket__c> read = held != null
            ? held.byDigest.values()
            : PW_RateLimitSystem.readBuckets(new Set<String>(digests(rule.key)));
        return rule.allows(liveTotal(read, null, Datetime.now()));
    }

    /**
     * Counts the request; call it as the request's last step. When the limit refuses, undoes
     * everything since this count was started.
     * @return true when the request is within the limit
     */
    public Boolean count() {
        allowed = HELD_BY_KEY.containsKey(rule.key) ? countHeld() : lockAndCount();
        if (!allowed) {
            Database.rollback(start);
        }
        return allowed;
    }

    /**
     * True for the first request in the window that may have brought the total to a threshold, for
     * example to log a warning once. Whenever the total reaches the threshold, a request counted when
     * the total before it was less than the threshold by at most the number of rows has reached it.
     * Every allowed request in that band reads and saves a marker row, whether it counted or not, so
     * a request that counts nothing does the same work as one that does (red team RT-13); the first
     * counted one takes the marker. Requests outside the band do neither.
     * @param threshold the total to watch for
     * @return true for the first counted request to reach it in this window
     */
    public Boolean firstToReach(Integer threshold) {
        if (allowed != true) {
            return false;
        }
        Decimal before = rule.count - (rule.counted ? rule.cost : 0);
        if (before >= threshold || before < threshold - rows) {
            return false;
        }
        Long secondsLeft =
            (used.mine.PW_Window_Start__c.getTime() - Datetime.now().getTime()) / 1000 + rule.windowSeconds;
        PW_RateLimiter.Rule marker = new PW_RateLimiter.Rule(
            'reached:' + threshold + ':' + rule.key,
            1,
            (Integer) Math.max(1, secondsLeft)
        );
        if (!rule.counted) {
            marker.countNothing();
        }
        return PW_RateLimiter.tryAcquire(new List<PW_RateLimiter.Rule>{ marker }).get(marker.key) && rule.counted;
    }

    /**
     * The digests of every row a limit may be spread over, row 0 first.
     * @param key the limit's key
     * @return the digests
     */
    @TestVisible
    private static List<String> digests(String key) {
        List<String> found = DIGESTS_BY_KEY.get(key);
        if (found == null) {
            found = new List<String>{ PW_Digest.sha256Hex(key) };
            for (Integer row = 1; row < MAX_ROWS; row++) {
                found.add(PW_Digest.sha256Hex(key + '#' + row));
            }
            DIGESTS_BY_KEY.put(key, found);
        }
        return found;
    }

    private Boolean countHeld() {
        Rows held = HELD_BY_KEY.get(rule.key);
        if (!countOn(held)) {
            return false;
        }
        // The row exists and this transaction holds it, so it saves without a duplicate.
        PW_RateLimitSystem.saveBuckets(new List<PW_Rate_Limit_Bucket__c>{ held.mine });
        return true;
    }

    private Boolean lockAndCount() {
        String digest = digests(rule.key)[(Math.random() * rows).intValue()];
        Boolean saved = countLocked(digest, PW_RateLimitSystem.lockBuckets(new Set<String>{ digest }));
        if (saved == null) {
            // A parallel request made this row first: lock the row it saved and count again.
            saved = countLocked(digest, PW_RateLimitSystem.lockBuckets(new Set<String>{ digest }));
        }
        return saved == true;
    }

    /**
     * Counts on a row just locked, after reading the other rows, and saves it.
     * @param digest the row's digest
     * @param locked the row, read with a lock; empty when it does not exist yet
     * @return true when allowed and saved, false when refused, and null when a parallel request
     *   made the row first
     */
    @TestVisible
    private Boolean countLocked(String digest, List<PW_Rate_Limit_Bucket__c> locked) {
        Rows read = new Rows(digest, locked, PW_RateLimitSystem.readBuckets(new Set<String>(digests(rule.key))));
        if (!countOn(read)) {
            return false;
        }
        if (!PW_RateLimitSystem.saveBuckets(new List<PW_Rate_Limit_Bucket__c>{ read.mine }).isEmpty()) {
            return null;
        }
        HELD_BY_KEY.put(rule.key, read);
        return true;
    }

    private Boolean countOn(Rows read) {
        used = read;
        Datetime now = Datetime.now();
        Datetime windowStart = now;
        for (PW_Rate_Limit_Bucket__c other : read.byDigest.values()) {
            if (other !== read.mine && isLive(other, now) && other.PW_Window_Start__c < windowStart) {
                windowStart = other.PW_Window_Start__c;
            }
        }
        return rule.countOn(read.mine, liveTotal(read.byDigest.values(), read.mine, now), windowStart);
    }

    private Decimal liveTotal(List<PW_Rate_Limit_Bucket__c> buckets, PW_Rate_Limit_Bucket__c except, Datetime now) {
        Decimal total = 0;
        for (PW_Rate_Limit_Bucket__c bucket : buckets) {
            total += bucket !== except && isLive(bucket, now) ? bucket.PW_Count__c : 0;
        }
        return total;
    }

    private Boolean isLive(PW_Rate_Limit_Bucket__c bucket, Datetime now) {
        return bucket.PW_Window_Start__c != null &&
            bucket.PW_Count__c != null &&
            bucket.PW_Window_Start__c.addSeconds(rule.windowSeconds) > now;
    }

    /**
     * One read of a limit's rows: the row this request counts on, locked, and every row by digest.
     */
    private class Rows {
        private final PW_Rate_Limit_Bucket__c mine;
        private final Map<String, PW_Rate_Limit_Bucket__c> byDigest = new Map<String, PW_Rate_Limit_Bucket__c>();

        private Rows(String digest, List<PW_Rate_Limit_Bucket__c> locked, List<PW_Rate_Limit_Bucket__c> read) {
            for (PW_Rate_Limit_Bucket__c bucket : read) {
                byDigest.put(bucket.PW_Bucket_Digest__c, bucket);
            }
            mine = locked.isEmpty() ? new PW_Rate_Limit_Bucket__c(PW_Bucket_Digest__c = digest) : locked[0];
            byDigest.put(digest, mine);
        }
    }
}
