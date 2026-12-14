/**
 * The marker that a limit shared by the whole org reached a threshold in its current window, for
 * `PW_SharedLimit.firstToReach`: one row per threshold, taken once a window by the first counted
 * request that may have brought the total to the threshold, so its warning is logged once. Taking
 * it locks the row; reading it does not, so requests near a threshold do not wait for each other
 * on it (red team RT-16).
 */
public inherited sharing class PW_ThresholdMarker {
    /**
     * The digest of a threshold's marker row.
     * @param key the limit's key
     * @param threshold the total watched for
     * @return the digest
     */
    public static String digest(String key, Integer threshold) {
        return PW_Digest.sha256Hex('reached:' + threshold + ':' + key);
    }

    /**
     * Whether a request may have brought a total spread over several rows to a threshold: the total
     * before it was below the threshold by at most the number of rows, since requests counting at
     * the same moment on other rows do not see each other.
     * @param before the total this request saw, less its own count
     * @param threshold the total watched for
     * @param rows how many rows the total is spread over
     * @return true when the request is that near the threshold
     */
    public static Boolean isNear(Decimal before, Integer threshold, Integer rows) {
        return before < threshold && before >= threshold - rows;
    }

    /**
     * Reads a marker without a lock.
     * @param digest the marker's digest
     * @return the marker row, or null when there is none
     */
    public static PW_Rate_Limit_Bucket__c read(String digest) {
        List<PW_Rate_Limit_Bucket__c> found = PW_RateLimitSystem.readBuckets(new Set<String>{ digest });
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Whether a marker was taken in the window that started at windowStart: set no earlier than
     * the window started, compared to the second, as the platform stores times. With no window
     * start known it counts as taken, so nothing is logged twice.
     * @param marker the marker row, or null when there is none
     * @param windowStart when the limit's window started
     * @return true when taken in this window
     */
    public static Boolean isTaken(PW_Rate_Limit_Bucket__c marker, Datetime windowStart) {
        return windowStart == null ||
            (marker != null &&
            marker.PW_Count__c > 0 &&
            marker.PW_Window_Start__c != null &&
            marker.PW_Window_Start__c.getTime() / 1000 >=
            windowStart.getTime() / 1000);
    }

    /**
     * Locks a marker and takes it, unless a parallel request took it first.
     * @param digest the marker's digest
     * @param windowStart when the limit's window started
     * @return true when this request took it
     */
    public static Boolean take(String digest, Datetime windowStart) {
        List<PW_Rate_Limit_Bucket__c> locked = PW_RateLimitSystem.lockBuckets(new Set<String>{ digest });
        PW_Rate_Limit_Bucket__c marker = locked.isEmpty()
            ? new PW_Rate_Limit_Bucket__c(PW_Bucket_Digest__c = digest)
            : locked[0];
        if (isTaken(marker, windowStart)) {
            return false;
        }
        marker.PW_Window_Start__c = Datetime.now();
        marker.PW_Count__c = 1;
        // A duplicate means a parallel request made the marker, and so took it, first.
        return PW_RateLimitSystem.saveBuckets(new List<PW_Rate_Limit_Bucket__c>{ marker }).isEmpty();
    }
}
