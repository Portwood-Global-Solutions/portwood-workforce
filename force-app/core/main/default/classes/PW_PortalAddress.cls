/**
 * The portal's web address, which sign-in links open (red team RT-08 and note R2).
 *
 * Portal Address in Portwood Settings wins when it is set, but only when it is an https address
 * on one of the domains that serve the Portwood portal site (its domains under Setup, Domains,
 * custom domains included). A value on any other host, such as a mistyped one, the org's
 * Salesforce Sites domain, or another site's domain, is refused before each use, so no sign-in
 * link (and the one-time value in it) goes to a host that does not serve the portal; sign-in
 * emails stop and the email job logs why. The settings screen must also refuse such a value when it is saved, with
 * `isOrgSiteAddress`. When Portal Address is blank, the address is the secure URL of the active
 * Portwood portal site. Never the org's internal domain, the site's Visualforce path, or anything
 * from the request.
 */
public inherited sharing class PW_PortalAddress {
    /** Label of the Experience Builder site that serves the portal. */
    public static final String SITE_LABEL = 'PW_Volunteer_Portal';

    private static final String SETTINGS_RECORD = 'Default';
    private static String cachedBaseUrl;
    private static Boolean baseUrlRead = false;
    // https, a host (no user name, no port), then an optional path; no query or fragment.
    private static final Pattern HTTPS_ADDRESS = Pattern.compile('https://([A-Za-z0-9.-]+)(/[^\\s#?]*)?');

    /**
     * The portal's address, from Portal Address when it is on a portal site domain, or from the
     * active portal site when Portal Address is blank. Read once a transaction.
     * @return the https address, or null when there is none (or Portal Address is not allowed)
     */
    public static String baseUrl() {
        // The settings and the site cannot change within a transaction, so the address (which
        // costs queries) is worked out once and kept for the rest of it.
        if (!baseUrlRead) {
            PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
            cachedBaseUrl = baseUrl(settings == null ? null : settings.PW_Portal_Url__c);
            baseUrlRead = true;
        }
        return cachedBaseUrl;
    }

    /**
     * Says whether an address may be used as Portal Address: https, on a domain that serves the
     * portal site, with no user name, port, query, or fragment.
     * @param address the address to check
     * @return true when the address may be used
     */
    public static Boolean isOrgSiteAddress(String address) {
        return isOnHosts(address, PW_IdentitySystem.siteHosts());
    }

    @TestVisible
    private static String baseUrl(String configured) {
        if (configured == null || String.isBlank(configured)) {
            return PW_IdentitySystem.portalSiteUrl(SITE_LABEL);
        }
        String address = configured.trim();
        return isOrgSiteAddress(address) ? address : null;
    }

    @TestVisible
    private static Boolean isOnHosts(String address, Set<String> hosts) {
        if (address == null) {
            return false;
        }
        Matcher parts = HTTPS_ADDRESS.matcher(address.trim());
        return parts.matches() && hosts.contains(parts.group(1).toLowerCase());
    }
}
