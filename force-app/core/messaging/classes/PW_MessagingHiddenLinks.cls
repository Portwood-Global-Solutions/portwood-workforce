/**
 * Merge values that let someone act as the person: sign-in links and codes, invite, approve, and
 * verify links, the data request link, the manage link, and one-click action keys. They are
 * rendered only into the email that goes out; a stored Message shows `[link hidden]` instead.
 * Until the score marks merge fields as hidden, they are known by name.
 */
public inherited sharing class PW_MessagingHiddenLinks {
    /** What a stored Message shows in place of a hidden merge value. */
    public static final String HIDDEN = '[link hidden]';

    private static final Set<String> NAMES = new Set<String>{
        'loginLink',
        'loginDigits',
        'joinLink',
        'approveLink',
        'verifyLink',
        'myDataLink',
        'manageLink',
        'actionKey'
    };

    /**
     * Whether a merge value is never stored.
     * @param name the merge field name
     * @return true for a sign-in, invite, approve, verify, data, or manage link, a sign-in code, or
     *     a one-click action key
     */
    public static Boolean hides(String name) {
        return NAMES.contains(name);
    }

    /**
     * The merge values to store, with each hidden one shown as `[link hidden]`.
     * @param mergeValues the values
     * @return the values to store; null when none is hidden
     */
    public static Map<String, String> storedValues(Map<String, String> mergeValues) {
        Map<String, String> stored = mergeValues == null ? new Map<String, String>() : mergeValues.clone();
        Boolean anyHidden = false;
        for (String name : stored.keySet()) {
            if (hides(name) && String.isNotBlank(stored.get(name))) {
                stored.put(name, HIDDEN);
                anyHidden = true;
            }
        }
        return anyHidden ? stored : null;
    }
}
