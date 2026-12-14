/**
 * The one way Portwood email leaves the org (MSG-014, A40). Every sender builds its
 * `Messaging.SingleEmailMessage`s and calls `send`; no other Portwood class calls
 * `Messaging.sendEmail` or `Messaging.reserveSingleEmailCapacity`, which a regression script checks.
 *
 * `send` answers one `Result` per message, in order: sent, or the error Salesforce gave. A call
 * Salesforce refuses as a whole (for example, email deliverability is off) still throws
 * `System.EmailException`, so each sender keeps its own handling.
 *
 * A scratch org can keep the email instead of sending it, so regression scripts read the sign-in
 * email and never use the org's few emails a day. That happens only when all three hold:
 * - the org is a scratch org: its Organization row has IsSandbox true and a TrialExpirationDate.
 *   A sandbox has no expiration date and a production org (trial or not) is not a sandbox, so they
 *   always send. Salesforce sets both fields; no user, setting, or record can change them.
 * - a class named PW_ScratchMailbox exists and implements `Mailbox`. It ships only in
 *   force-app/scratch-only, which is never packaged.
 * - that class says it is on (its switch is off by default).
 * The class is looked up once per transaction and the org read at most once, only when the class
 * exists and says it is on, so an installed org spends no query on this.
 */
public inherited sharing class PW_EmailOutlet {
    /** The class a scratch org may hold to keep email instead of sending it. */
    @TestVisible
    private static final String MAILBOX_CLASS = 'PW_ScratchMailbox';
    /** The reason given when Salesforce refused a message without saying why. */
    @TestVisible
    private static final String NOT_SENT = 'Salesforce did not send this email.';

    // The org check, read once a transaction. Tests set it to answer each case.
    @TestVisible
    private static Boolean scratchOrg;
    // The mailbox found for this transaction. Tests set it to a double.
    @TestVisible
    private static Mailbox mailbox;
    private static Boolean mailboxLookedUp = false;

    /**
     * Where a scratch org keeps email instead of sending it. Only force-app/scratch-only implements it.
     */
    public interface Mailbox {
        /**
         * Whether the mailbox keeps email now.
         * @return true when it is switched on
         */
        Boolean isOn();

        /**
         * Keeps the messages instead of sending them.
         * @param messages the email, as Portwood built it
         */
        void keep(List<Messaging.SingleEmailMessage> messages);
    }

    /**
     * What became of one message.
     */
    public inherited sharing class Result {
        /** True when Salesforce accepted the message, or the scratch mailbox kept it. */
        public Boolean sent { get; private set; }
        /** The reason it was not sent; null when it was. */
        public String error { get; private set; }

        /**
         * Builds a result.
         * @param error the reason the message did not go out, or null when it did
         */
        public Result(String error) {
            this.sent = error == null;
            this.error = error;
        }
    }

    /**
     * Sends the messages, or hands them to the scratch mailbox when it may keep them.
     * @param messages the email to send; may be empty
     * @return one result per message, in order
     */
    public static List<Result> send(List<Messaging.SingleEmailMessage> messages) {
        List<Result> results = new List<Result>();
        if (messages == null || messages.isEmpty()) {
            return results;
        }
        Mailbox keeper = activeMailbox();
        if (keeper != null) {
            keeper.keep(messages);
            for (Integer index = 0; index < messages.size(); index++) {
                results.add(new Result(null));
            }
            return results;
        }
        for (Messaging.SendEmailResult outcome : Messaging.sendEmail(messages, false)) {
            results.add(new Result(outcome.isSuccess() ? null : errorOf(outcome.getErrors())));
        }
        return results;
    }

    /**
     * Sends one message and answers why it did not go out, if it did not; a refusal of the whole
     * call is answered too, not thrown.
     * @param message the email
     * @return null when it was sent or kept, else the reason
     */
    public static String sendOne(Messaging.SingleEmailMessage message) {
        try {
            return send(new List<Messaging.SingleEmailMessage>{ message })[0].error;
        } catch (System.EmailException refused) {
            return refused.getMessage();
        }
    }

    /**
     * Reserves room in the org's daily email allowance, as `Messaging.reserveSingleEmailCapacity`
     * does. Email the scratch mailbox keeps uses none, so nothing is reserved then.
     * @param count how many emails are about to be sent
     * @throws System.HandledException when the allowance would run out
     */
    public static void reserve(Integer count) {
        if (activeMailbox() == null) {
            Messaging.reserveSingleEmailCapacity(count);
        }
    }

    /**
     * Whether email is kept in the scratch mailbox instead of sent, in this transaction.
     * @return true only in a scratch org whose mailbox is on
     */
    public static Boolean keepsMail() {
        return activeMailbox() != null;
    }

    // All three must hold. The cheap checks go first, so an org without the class (every packaged
    // install) or with the switch off spends no query; the org check still decides before anything is
    // kept.
    private static Mailbox activeMailbox() {
        if (mailbox == null && !mailboxLookedUp) {
            mailboxLookedUp = true;
            mailbox = findMailbox();
        }
        return mailbox != null && mailbox.isOn() == true && isScratchOrg() ? mailbox : null;
    }

    private static Mailbox findMailbox() {
        Type found = Type.forName(MAILBOX_CLASS);
        if (found == null) {
            return null;
        }
        Object candidate = found.newInstance();
        return candidate instanceof Mailbox ? (Mailbox) candidate : null;
    }

    /**
     * Whether this org is a scratch org, from fields only Salesforce sets.
     * @return true for a scratch org; false for production, trials, and sandboxes
     */
    @TestVisible
    private static Boolean isScratchOrg() {
        if (scratchOrg == null) {
            Organization org = [SELECT IsSandbox, TrialExpirationDate FROM Organization WITH SYSTEM_MODE LIMIT 1];
            scratchOrg = isScratch(org.IsSandbox, org.TrialExpirationDate);
        }
        return scratchOrg;
    }

    /**
     * The scratch-org rule on its own, so a test can answer each kind of org.
     * @param isSandbox Organization.IsSandbox
     * @param trialExpiration Organization.TrialExpirationDate
     * @return true only for a sandbox-type org that expires: a scratch org
     */
    @TestVisible
    private static Boolean isScratch(Boolean isSandbox, Datetime trialExpiration) {
        return isSandbox == true && trialExpiration != null;
    }

    // A failed message always answers some reason, so a sender never reads it as sent.
    @TestVisible
    private static String errorOf(List<Messaging.SendEmailError> errors) {
        String reason = errors == null || errors.isEmpty() ? null : errors[0].getMessage();
        return String.isBlank(reason) ? NOT_SENT : reason;
    }
}
