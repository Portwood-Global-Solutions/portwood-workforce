/**
 * The rate limits on portal sign-in, for `PW_MagicLinkService` (red team RT-01, RT-07, RT-10,
 * RT-11, RT-12). The numbers per address and per network are constants on `PW_MagicLinkService`;
 * the two limits shared by the whole org come from Portwood Settings:
 *
 * - Sign-In Emails per Day (default 1000) counts sign-in requests for known addresses. Past it, no
 *   new code or link is issued and no email job is queued until the day ends. Unknown addresses
 *   never count, so made-up addresses cannot use it up.
 * - Wrong Codes per 15 Minutes (default 50) counts code checks from everyone together; a right
 *   code is given back. Past it, every code check is refused until the window ends, while sign-in
 *   links keep working. This caps guessing spread over many addresses and networks.
 *
 * Each org-wide limit counts only a request that passed its own address and network limits, and
 * the request that first goes over one logs a single warning to the error log.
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

    private static final String SETTINGS_RECORD = 'Default';
    private static final String LOG_SOURCE = 'PW_SignInLimits';

    /**
     * Counts a sign-in request.
     * @param emailDigest the digest of the normalized address
     * @param sourceIp the request's IP address as the platform reports it, used only when
     *   `RestContext` has none
     * @param contactId the volunteer the address belongs to, or null for an unknown address
     * @return true when an email may be sent: the address is known and the org's daily emails are
     *   not used up
     * @throws PW_Exception.RateLimitedException when the address or network asked too often
     */
    public static Boolean countRequest(String emailDigest, String sourceIp, Id contactId) {
        List<PW_RateLimiter.Rule> rules = new List<PW_RateLimiter.Rule>{
            new PW_RateLimiter.Rule(
                'request:email:' + emailDigest,
                PW_MagicLinkService.EMAIL_REQUESTS_PER_WINDOW,
                PW_MagicLinkService.WINDOW_SECONDS
            ),
            new PW_RateLimiter.Rule(
                'request:email:day:' + emailDigest,
                PW_MagicLinkService.EMAIL_REQUESTS_PER_DAY,
                PW_MagicLinkService.DAY_SECONDS
            ),
            new PW_RateLimiter.Rule(
                'request:ip:' + PW_SourceNetwork.subject(sourceIp),
                PW_MagicLinkService.IP_REQUESTS_PER_WINDOW,
                PW_MagicLinkService.WINDOW_SECONDS
            )
        };
        PW_RateLimiter.Rule orgEmails = new PW_RateLimiter.Rule(
                ORG_EMAILS_KEY,
                dailyEmailCap(),
                PW_MagicLinkService.DAY_SECONDS
            )
            .afterOthers();
        if (contactId != null) {
            rules.add(orgEmails);
        }
        Map<String, Boolean> allowed = PW_RateLimiter.tryAcquire(rules);
        Boolean sends = allowed.remove(ORG_EMAILS_KEY) == true;
        warnOnceOver(orgEmails, 'Sign-In Emails per Day reached: no sign-in emails or codes until the day ends');
        refuseIfOver(allowed);
        return sends;
    }

    /**
     * Counts a code check, against the address, the network, and the whole org.
     * @param emailDigest the digest of the normalized address
     * @return the org-wide rule, to give back with `PW_RateLimiter.refund` when the code is right
     * @throws PW_Exception.RateLimitedException when the address or network checked too many
     *   codes, or the whole org sent too many wrong codes in this window
     */
    public static PW_RateLimiter.Rule countCodeCheck(String emailDigest) {
        PW_RateLimiter.Rule orgWrongCodes = new PW_RateLimiter.Rule(
                ORG_WRONG_CODES_KEY,
                orgWrongCodeCap(),
                PW_MagicLinkService.WINDOW_SECONDS
            )
            .afterOthers();
        Map<String, Boolean> allowed = PW_RateLimiter.tryAcquire(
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
                ),
                orgWrongCodes
            }
        );
        warnOnceOver(
            orgWrongCodes,
            'Wrong sign-in codes reached Wrong Codes per 15 Minutes: codes are off for everyone until the 15 minutes end; sign-in links still work'
        );
        refuseIfOver(allowed);
        return orgWrongCodes;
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

    // Logs once per window: only the request that first goes over an org-wide limit logs.
    private static void warnOnceOver(PW_RateLimiter.Rule rule, String message) {
        if (rule.count != null && rule.count == rule.max + rule.cost) {
            PW_ErrorLog.log(LOG_SOURCE, message, PW_ErrorLog.SEVERITY_WARNING);
        }
    }
}
