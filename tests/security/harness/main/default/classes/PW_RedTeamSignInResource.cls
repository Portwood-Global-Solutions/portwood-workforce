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
 * POST /services/apexrest/pw/redteam/signin/log      {"tag"} logs one error through PW_ErrorLog as the caller
 * POST /services/apexrest/pw/redteam/signin/page     {} the page a sign-in link opens, as guest Apex builds it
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
        public String signInPage;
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
                return logError((String) body.get('tag'));
            }
            when 'page' {
                return signInPage();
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

    /**
     * The page an emailed sign-in link opens (red team RT-08): PW_MagicLinkService.signInUrl as
     * built in guest Apex, without the fragment.
     * @return ok with signInPage set, or not ok when guest Apex could not build a link
     */
    private static ResultDto signInPage() {
        String link = PW_MagicLinkService.signInUrl('page');
        ResultDto result = answer(link != null, null, null);
        if (link != null) {
            result.signInPage = link.substringBefore('#');
        }
        return result;
    }

    /**
     * Logs one error the way every guest endpoint does (PW_GuestRestSupport calls PW_ErrorLog).
     * The script then looks for the PW_Error_Log__c row with the tag. Since RT-05 the guest still
     * may not publish the event itself (PW_Guest grants no object access), so a raw publish is not
     * the check; the log row is.
     * @param tag a value unique to this run, put in the message
     * @return ok when PW_ErrorLog dropped nothing
     */
    private static ResultDto logError(String tag) {
        Integer droppedBefore = PW_ErrorLog.droppedCount();
        PW_ErrorLog.log(
            'PW_RedTeamSignInResource',
            'guest log check ' + String.valueOf(tag).left(40),
            PW_ErrorLog.SEVERITY_INFO
        );
        Boolean kept = PW_ErrorLog.droppedCount() == droppedBefore;
        ResultDto result = answer(kept, null, null);
        result.error = kept ? null : 'dropped';
        return result;
    }
}
