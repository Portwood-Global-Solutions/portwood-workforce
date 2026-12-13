/**
 * RED TEAM HARNESS ONLY. Never packaged; deploy it only to a throwaway scratch org (see
 * docs/security/m0-red-team.md). Reads no records.
 *
 * Echoes what the platform tells guest Apex about the caller, so the red team can check
 * whether a client can choose its own IP address (rate limits per IP) or the host that
 * sign-in links are built from (link poisoning).
 *
 * POST /services/apexrest/pw/redteam/probe
 */
@RestResource(urlMapping='/pw/redteam/probe')
global with sharing class PW_RedTeamProbeResource {
    private static final List<String> HEADERS = new List<String>{
        'X-Forwarded-For',
        'True-Client-IP',
        'X-Real-IP',
        'X-Salesforce-SIP',
        'X-Salesforce-Forwarded-To',
        'CF-Connecting-IP',
        'Forwarded',
        'Host',
        'X-Forwarded-Host',
        'Referer'
    };

    /** What the probe saw. */
    global class ProbeDto {
        public String remoteAddress;
        public String userType;
        public String siteBaseUrl;
        public String siteBaseSecureUrl;
        public String sitePathPrefix;
        public String requestUri;
        public Map<String, String> headers = new Map<String, String>();
        public List<String> headerNames = new List<String>();
    }

    /**
     * Echoes the caller as the platform reports it.
     * @return the probe result
     */
    @HttpPost
    global static ProbeDto probe() {
        ProbeDto dto = new ProbeDto();
        RestRequest request = RestContext.request;
        dto.userType = UserInfo.getUserType();
        dto.siteBaseUrl = Site.getBaseUrl();
        dto.siteBaseSecureUrl = Site.getBaseSecureUrl();
        dto.sitePathPrefix = Site.getPathPrefix();
        if (request != null) {
            dto.remoteAddress = request.remoteAddress;
            dto.requestUri = request.requestURI;
            dto.headerNames = new List<String>(request.headers.keySet());
            for (String name : HEADERS) {
                dto.headers.put(name, request.headers.get(name));
            }
        }
        return dto;
    }
}
