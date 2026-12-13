/**
 * The rate limits on portal sign-in, for `PW_MagicLinkService` (red team RT-01, RT-07, RT-10,
 * RT-11, RT-12, RT-13, RT-14, RT-15, RT-16, RT-17). The numbers per address and per network are constants on
 * `PW_MagicLinkService`; the two limits shared by the whole org come from Portwood Settings:
 *
 * - Sign-In Emails per Day (default 1000) counts the emails sign-in requests send. Once 80% is
 *   used, only each address's first email of the day goes out, so repeated requests for a few
 *   addresses cannot use up everyone's emails (red team note R3); past all of it, nothing goes
 *   out until the day ends. A request for an unknown address counts nothing, so made-up addresses
 *   cannot use it up, but it is answered against the count and saves a row the same way, so both
 *   do the same database work (RT-13). A request refused by the cap is not counted.
 * - Wrong Codes per 15 Minutes (default 50) counts wrong codes from everyone together. Once it is
 *   used, every code check is refused until the window ends, before its code is looked at, while
 *   sign-in links keep working. This caps guessing spread over many addresses and networks. A
 *   check is counted as a wrong code before its code is compared, and the count is taken back
 *   when the code is right, so every code compared is counted, even as the limit fills (RT-17).
 *
 * A request's own limits (its address and network) are counted first, and a request they refuse
 * never reaches the org's limits (RT-14). The org's limits are counted by `PW_SharedLimit` on one
 * of several rows, so sign-in requests do not wait for each other on one row (RT-15): the emails
 * as the request's last step, and a wrong code just before the code is compared, after an unlocked
 * check that turns a flood away once the limit is used up. Past a limit, what the request did
 * since its own limits is undone. Requests
 * counting at the same moment do not see each other, so a limit can be passed by at most one
 * request per row less one: 15 for the default emails, 4 for the default wrong codes. An address's
 * requests per day count only requests its 15-minute and network limits allowed, so a refused
 * request does not use up its first email of the day (R3). Each step (80% of the emails, all of
 * them, the wrong-code limit) logs one warning to the error log per window.
 *
 * What the limits allow a guesser (IDN-009, red team note R8): a code is 8 digits, 100,000,000
 * values, and a code of any other form counts as a wrong one. One address has at most 30 codes
 * compared a day (`CODE_CHECKS_PER_DAY`), a 1 in 3,333,333 chance; the most the default settings
 * could ever allow (10 emails an hour, 5 wrong tries each, 1,200 a day) is still 1 in 83,333. The
 * whole org compares at most 54 wrong codes a window (50 plus the 4 above), 5,184 a day: about one
 * right guess in 53 years with every guess spent, against one every 193 days with 6 digits.
 */
public inherited sharing class PW_SignInLimits {
    /** Wrong codes allowed across the whole org per window when Portwood Settings has none. */
    public static final Integer DEFAULT_ORG_WRONG_CODES = 50;
    /** Sign-in emails allowed per day for the whole org when Portwood Settings has none. */
    public static final Integer DEFAULT_DAILY_EMAILS = 1000;
    /** Rate-limit subject for code checks across the whole org. */
    public static final String ORG_WRONG_CODES_KEY = 'verify:all:wrong';
    /** Rate-limit subject for sign-in emails issued across the whole org in a day. */
    public static final String ORG_EMAILS_KEY = 'request:all:day';
    /** Share of Sign-In Emails per Day kept for each address's first email of the day, in percent. */
    public static final Integer FIRST_EMAILS_PERCENT = 20;

    private static final String SETTINGS_RECORD = 'Default';
    private static final String LOG_SOURCE = 'PW_SignInLimits';

    /**
     * Counts a sign-in request against its address and network, and starts counting the org's
     * daily emails, which `countOrgEmail` finishes as the request's last step.
     * @param emailDigest the digest of the normalized address
     * @param sourceIp the request's IP address as the platform reports it, used only when
     *   `RestContext` has none
     * @param contactId the volunteer the address belongs to, or null for an unknown address
     *   (which counts nothing against the org's emails)
     * @return the org's daily emails, to pass to `countOrgEmail`
     * @throws PW_Exception.RateLimitedException when the address or network asked too often
     */
    public static PW_SharedLimit countRequest(String emailDigest, String sourceIp, Id contactId) {
        // Counted only when the address's 15-minute limit and the network allow the request, so a
        // request a flooded network refused does not use up the address's first email (note R3).
        PW_RateLimiter.Rule addressDay = new PW_RateLimiter.Rule(
                'request:email:day:' + emailDigest,
                PW_MagicLinkService.EMAIL_REQUESTS_PER_DAY,
                PW_MagicLinkService.DAY_SECONDS
            )
            .ifOthersAllow();
        refuseIfOver(
            PW_RateLimiter.tryAcquire(
                new List<PW_RateLimiter.Rule>{
                    new PW_RateLimiter.Rule(
                        'request:email:' + emailDigest,
                        PW_MagicLinkService.EMAIL_REQUESTS_PER_WINDOW,
                        PW_MagicLinkService.WINDOW_SECONDS
                    ),
                    new PW_RateLimiter.Rule(
                        'request:ip:' + PW_SourceNetwork.subject(sourceIp),
                        PW_MagicLinkService.IP_REQUESTS_PER_WINDOW,
                        PW_MagicLinkService.WINDOW_SECONDS
                    ),
                    addressDay
                }
            )
        );
        Integer cap = dailyEmailCap();
        PW_RateLimiter.Rule orgEmails = new PW_RateLimiter.Rule(ORG_EMAILS_KEY, cap, PW_MagicLinkService.DAY_SECONDS)
            .onlyAllowed()
            .keepForFirst(addressDay, cap * FIRST_EMAILS_PERCENT / 100);
        if (contactId == null) {
            orgEmails.countNothing();
        }
        return new PW_SharedLimit(orgEmails);
    }

    /**
     * Counts a sign-in email against the org's daily emails. Call it as the request's last step:
     * past the cap, everything the request did since `countRequest` is undone, its challenge and
     * its queued email alike, so the codes and links already sent stay open.
     * @param orgEmails what `countRequest` returned
     * @return true when the email is within the org's daily emails, answered the same way for an
     *   unknown address
     */
    public static Boolean countOrgEmail(PW_SharedLimit orgEmails) {
        Integer cap = orgEmails.rule.max;
        Integer kept = cap * FIRST_EMAILS_PERCENT / 100;
        Boolean withinCap = orgEmails.watch(cap - kept).watch(cap).count();
        if (kept > 0) {
            warnOnReaching(
                orgEmails,
                cap - kept,
                'Sign-In Emails per Day is 80% used: until the day ends, only each address\'s first sign-in email of the day goes out'
            );
        }
        warnOnReaching(orgEmails, cap, 'Sign-In Emails per Day used up: no sign-in emails or codes until the day ends');
        return withinCap;
    }

    /**
     * Counts a code check against the address and the network, and refuses it before its code is
     * looked at once the whole org's wrong codes are used up.
     * @param emailDigest the digest of the normalized address
     * @return the org's wrong codes, to pass to `countWrongCode` before the code is compared
     * @throws PW_Exception.RateLimitedException when the address or network checked too many
     *   codes, or the whole org sent too many wrong codes in this window
     */
    public static PW_SharedLimit countCodeCheck(String emailDigest) {
        refuseIfOver(
            PW_RateLimiter.tryAcquire(
                new List<PW_RateLimiter.Rule>{
                    new PW_RateLimiter.Rule(
                        'verify:email:' + emailDigest,
                        PW_MagicLinkService.CODE_CHECKS_PER_WINDOW,
                        PW_MagicLinkService.WINDOW_SECONDS
                    ),
                    new PW_RateLimiter.Rule(
                        'verify:email:day:' + emailDigest,
                        PW_MagicLinkService.CODE_CHECKS_PER_DAY,
                        PW_MagicLinkService.DAY_SECONDS
                    ),
                    new PW_RateLimiter.Rule(
                        'verify:ip:' + PW_SourceNetwork.subject(null),
                        PW_MagicLinkService.CODE_CHECKS_PER_IP_PER_WINDOW,
                        PW_MagicLinkService.WINDOW_SECONDS
                    )
                }
            )
        );
        PW_SharedLimit orgWrongCodes = new PW_SharedLimit(
            new PW_RateLimiter.Rule(ORG_WRONG_CODES_KEY, orgWrongCodeCap(), PW_MagicLinkService.WINDOW_SECONDS)
                .onlyAllowed()
        );
        if (!orgWrongCodes.isOpen()) {
            throw PW_Exception.rateLimited('Sign-in rate limit reached');
        }
        return orgWrongCodes;
    }

    /**
     * Counts a code check against the whole org's wrong codes as if its code were wrong. Call it
     * just before the code is compared, then `codeWasRight` or `codeWasWrong`, so no code is
     * compared without being counted (red team RT-17). Past the limit, the check is undone and
     * refused, and its code is never compared.
     * @param orgWrongCodes what `countCodeCheck` returned
     * @throws PW_Exception.RateLimitedException when the whole org sent too many wrong codes in
     *   this window
     */
    public static void countWrongCode(PW_SharedLimit orgWrongCodes) {
        if (!orgWrongCodes.watch(orgWrongCodes.rule.max).count()) {
            throw PW_Exception.rateLimited('Sign-in rate limit reached');
        }
    }

    /**
     * Takes back the wrong code `countWrongCode` counted, once the code turned out right. Call it
     * before the check saves anything else: it undoes everything since `countCodeCheck`.
     * @param orgWrongCodes what `countCodeCheck` returned
     */
    public static void codeWasRight(PW_SharedLimit orgWrongCodes) {
        orgWrongCodes.takeBack();
    }

    /**
     * Keeps the wrong code `countWrongCode` counted, and logs a warning once per window when it
     * used up the org's wrong codes.
     * @param orgWrongCodes what `countCodeCheck` returned
     */
    public static void codeWasWrong(PW_SharedLimit orgWrongCodes) {
        warnOnReaching(
            orgWrongCodes,
            orgWrongCodes.rule.max,
            'Wrong sign-in codes reached Wrong Codes per 15 Minutes: codes are off for everyone until the 15 minutes end; sign-in links still work'
        );
    }

    /**
     * The most sign-in emails the whole org sends in a day: Sign-In Emails per Day in Portwood
     * Settings, or 1000.
     * @return the daily cap
     */
    public static Integer dailyEmailCap() {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        return positiveOr(settings?.PW_Daily_Link_Emails__c, DEFAULT_DAILY_EMAILS);
    }

    /**
     * The most wrong codes the whole org takes in 15 minutes: Wrong Codes per 15 Minutes in
     * Portwood Settings, or 50.
     * @return the cap
     */
    public static Integer orgWrongCodeCap() {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        return positiveOr(settings?.PW_Org_Wrong_Tries__c, DEFAULT_ORG_WRONG_CODES);
    }

    private static Integer positiveOr(Decimal configured, Integer fallback) {
        return configured == null || configured < 1 ? fallback : configured.intValue();
    }

    private static void refuseIfOver(Map<String, Boolean> allowed) {
        if (allowed.values().contains(false)) {
            throw PW_Exception.rateLimited('Sign-in rate limit reached');
        }
    }

    // Logs once per window, by the first request that may have brought the count to the threshold.
    private static void warnOnReaching(PW_SharedLimit orgLimit, Integer threshold, String message) {
        if (orgLimit.firstToReach(threshold)) {
            PW_ErrorLog.log(LOG_SOURCE, message, PW_ErrorLog.SEVERITY_WARNING);
        }
    }
}
