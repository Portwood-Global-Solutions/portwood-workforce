/**
 * Merge values that let someone act as the person: sign-in links and codes, invite, approve, and
 * verify links, the data request link, the manage link, one-click action keys, the confirm and
 * cancel links in reminders, and the reference form link. They are rendered only into the email
 * that goes out; a stored Message shows the `PW_Email_Hidden_Value` label instead. The names are the ones score/templates marks `secret: true` (SECRET_MERGE_NAMES
 * in the contracts generator); the template check keeps the two lists the same.
 *
 * A conversation template (the staff reply) is kept apart the same way: its record stores only
 * the words written, so the inbox reads as a conversation, and the full email travels in the job.
 */
public inherited sharing class PW_MessagingHiddenLinks {
    // Conversation templates store only the words written, so the inbox shows the conversation.
    private static final Set<String> CONVERSATION_TEMPLATES = new Set<String>{ 'PW_Staff_Reply' };
    private static final String WORDS = 'message';

    private static final Set<String> NAMES = new Set<String>{
        'loginLink',
        'loginDigits',
        'joinLink',
        'approveLink',
        'verifyLink',
        'myDataLink',
        'manageLink',
        'actionKey',
        'confirmLink',
        'cancelLink',
        'formLink',
        'inviteLink'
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
     * The merge values to store, with each hidden one replaced.
     * @param mergeValues the values
     * @param shownAs what a stored Message shows instead, in the person's language
     * @return the values to store; null when none is hidden
     */
    public static Map<String, String> storedValues(Map<String, String> mergeValues, String shownAs) {
        Map<String, String> stored = mergeValues == null ? new Map<String, String>() : mergeValues.clone();
        Boolean anyHidden = false;
        for (String name : stored.keySet()) {
            if (hides(name) && String.isNotBlank(stored.get(name))) {
                stored.put(name, shownAs);
                anyHidden = true;
            }
        }
        return anyHidden ? stored : null;
    }

    /**
     * Whether the email's full body travels only in the queued job: it has a hidden value, or it is
     * a conversation template. Such an email never waits; it goes out at once or fails.
     * @param templateKey the template
     * @param stored the values to store, or null when none is hidden
     * @return true when the full body is kept apart from the record
     */
    public static Boolean keepsApart(String templateKey, Map<String, String> stored) {
        return stored != null || isConversation(templateKey);
    }

    /**
     * Whether a template is a conversation (score/templates `conversation: true`): a direct answer
     * to someone who wrote, so it reaches them even with Email Opt Out, and its record stores only
     * the words.
     * @param templateKey the template
     * @return true for PW_Staff_Reply
     */
    public static Boolean isConversation(String templateKey) {
        return CONVERSATION_TEMPLATES.contains(templateKey);
    }

    /**
     * Who sent an email, for its Message: the staff user who wrote a conversation reply.
     * @param templateKey the template
     * @return the running user for a conversation template; null for any other
     */
    public static Id sentBy(String templateKey) {
        return isConversation(templateKey) ? UserInfo.getUserId() : null;
    }

    /**
     * What a conversation template stores as its body: only the words written (the `message`
     * merge value).
     * @param templateKey the template
     * @param mergeValues the values
     * @return the words for a conversation template; null for any other
     */
    public static String storedBody(String templateKey, Map<String, String> mergeValues) {
        if (!isConversation(templateKey)) {
            return null;
        }
        return mergeValues?.get(WORDS) ?? '';
    }
}
