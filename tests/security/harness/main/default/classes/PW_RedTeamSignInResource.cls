/**
 * RED TEAM HARNESS ONLY. Never packaged; deploy it only to a throwaway scratch org (see
 * docs/security/m0-red-team.md).
 *
 * The real guest sign-in resources (PW_Guest*Resource) do not exist yet, so this thin wrapper
 * calls PW_MagicLinkService and PW_IdentityResolver the way CLAUDE.md says a guest endpoint
 * should: IP address from the platform (RestContext.request.remoteAddress), results returned
 * as-is (never thrown, so wrong-code counts are kept), every PW_Exception answered with one
 * generic body. Findings against this harness are findings against the services it calls.
 *
 * Why "without sharing": it runs as the site guest user, who has no object access; the
 * services it calls already choose system mode for the records they touch.
 *
 * POST /services/apexrest/pw/redteam/signin/request  {"email"}
 * POST /services/apexrest/pw/redteam/signin/code     {"email","code"}
 * POST /services/apexrest/pw/redteam/signin/link     {"link"}
 * POST /services/apexrest/pw/redteam/signin/whoami   {"token"}
 * POST /services/apexrest/pw/redteam/signin/log      {} publishes one error log event as the caller
 */
@RestResource(urlMapping='/pw/redteam/signin/*')
global without sharing class PW_RedTeamSignInResource {
    private static final String DEVICE = 'red team';

    /** One shape for every answer. */
    global class ResultDto {
        public Boolean ok = false;
        public String sessionValue;
        public Id contactId;
        public String error;
    }

    /**
     * Routes the call by the last path segment.
     * @return the result
     */
    @HttpPost
    global static ResultDto route() {
        RestRequest request = RestContext.request;
        Map<String, Object> body = request.requestBody == null ||
            request.requestBody.size() == 0
            ? new Map<String, Object>()
            : (Map<String, Object>) JSON.deserializeUntyped(request.requestBody.toString());
        ResultDto result = new ResultDto();
        try {
            result = run(request.requestURI.substringAfterLast('/'), body, request.remoteAddress);
        } catch (PW_Exception.RateLimitedException e) {
            RestContext.response.statusCode = 429;
            result.error = 'rate_limited';
        } catch (PW_Exception e) {
            RestContext.response.statusCode = 401;
            result.error = 'refused';
        }
        Integer status = RestContext.response.statusCode;
        if (!result.ok && (status == null || status == 200)) {
            RestContext.response.statusCode = 401;
        }
        return result;
    }

    private static ResultDto run(String action, Map<String, Object> body, String sourceIp) {
        switch on action {
            when 'request' {
                PW_MagicLinkService.requestLink((String) body.get('email'), sourceIp);
                return answer(true, null, null);
            }
            when 'code' {
                return session(
                    PW_MagicLinkService.exchangeCode((String) body.get('email'), (String) body.get('code'), DEVICE)
                );
            }
            when 'link' {
                return session(PW_MagicLinkService.exchangeLink((String) body.get('link'), DEVICE));
            }
            when 'whoami' {
                return answer(true, null, PW_IdentityResolver.resolve((String) body.get('token')).contactId);
            }
            when 'log' {
                return publishLog();
            }
            when else {
                return answer(false, null, null);
            }
        }
    }

    private static ResultDto session(PW_MagicLinkService.SessionResult session) {
        return answer(session.success, session.sessionValue, null);
    }

    private static ResultDto answer(Boolean ok, String sessionValue, Id contactId) {
        ResultDto result = new ResultDto();
        result.ok = ok;
        result.sessionValue = sessionValue;
        result.contactId = contactId;
        return result;
    }

    private static ResultDto publishLog() {
        Database.SaveResult saved = EventBus.publish(
            new PW_Error_Log_Event__e(
                PW_Source__c = 'PW_RedTeamSignInResource',
                PW_Message__c = 'guest publish check',
                PW_Severity__c = 'INFO'
            )
        );
        ResultDto result = answer(saved.isSuccess(), null, null);
        result.error = saved.isSuccess() ? null : String.valueOf(saved.getErrors());
        return result;
    }
}
