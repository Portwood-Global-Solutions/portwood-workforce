/**
 * SPIKE ONLY (Movement 0 React guest spike, see docs/decisions/0001-portal-framework.md).
 * Remove before the portal ships.
 *
 * Large org mode sign-in for the React portal. A React UI bundle has no built-in Experience
 * Cloud login page, so the bundle posts the username and password here and this endpoint
 * calls Site.login, which returns the URL that starts the site session.
 *
 * Runs "with sharing": it reads no records. The start URL is never taken from the client
 * (no open redirect); the volunteer always lands on the site home.
 *
 * POST /services/apexrest/pw/spike/login {"username","password"}
 */
@RestResource(urlMapping='/pw/spike/login')
global with sharing class PW_GuestSpikeLoginController {
    private static final Integer MAX_USERNAME_LENGTH = 80;
    private static final Integer MAX_SECRET_LENGTH = 128;

    /** The result. The shape is the same for every failure, so nothing leaks. */
    global class LoginResultDto {
        public Boolean ok = false;
        public String redirectUrl;
    }

    /**
     * Starts a site session for a portal user.
     * @param username the portal user's username
     * @param password the portal user's password
     * @return ok and the URL that starts the session, or ok false (status 400 or 401)
     */
    @HttpPost
    global static LoginResultDto login(String username, String password) {
        if (!isValid(username, MAX_USERNAME_LENGTH) || !isValid(password, MAX_SECRET_LENGTH)) {
            setStatus(400);
            return new LoginResultDto();
        }
        return toResult(startSession(username.trim(), password));
    }

    @TestVisible
    private static LoginResultDto toResult(PageReference started) {
        LoginResultDto result = new LoginResultDto();
        if (started == null) {
            setStatus(401);
            return result;
        }
        result.ok = true;
        result.redirectUrl = started.getUrl();
        return result;
    }

    private static PageReference startSession(String username, String password) {
        try {
            return Site.login(username, password, Site.getPathPrefix());
        } catch (Exception e) {
            return null;
        }
    }

    private static Boolean isValid(String value, Integer maxLength) {
        return String.isNotBlank(value) && value.length() <= maxLength;
    }

    private static void setStatus(Integer statusCode) {
        if (RestContext.response != null) {
            RestContext.response.statusCode = statusCode;
        }
    }
}
