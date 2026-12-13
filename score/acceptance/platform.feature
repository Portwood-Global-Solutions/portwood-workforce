@module:platform
Feature: Platform REST plumbing
  The generated REST resources take a JSON body, run one operation, and answer in plain JSON. Errors
  come back as a label key and a plain-language message with an HTTP status, never as HTML or a stack
  trace. Movement 0 example for the regression harness: these already work before any service is built.

  # ---------------------------------------------------------------------------
  # PLAT-000 Portal REST calls answer in plain JSON
  # ---------------------------------------------------------------------------

  @card:PLAT-000 @api @op:Chapters.listPublicChapters @public
  Scenario: An operation that is not built yet answers with its labeled error
    Given a scratch org with the Portwood Workforce and Portal packages deployed
    And an admin signed in through the API
    When the admin posts {} to "/services/apexrest/portwood/v1/chapters/listPublicChapters"
    Then the answer has status 501 and a JSON content type
    And the body is exactly a "labelKey" of "PW_Error_Not_Implemented" and that label's plain-language message
    And the answer holds no HTML and no stack trace

  @card:PLAT-000 @api @op:PortalIdentity.whoAmI @guest @negative @security
  Scenario: A portal call with no session is refused before the service runs
    Given an admin signed in through the API
    When the admin posts to "/services/apexrest/portwood/v1/portal-identity/whoAmI" with no session, then with a forged session
    Then each call is refused with "PW_Error_Not_Authorized" with status 401
    And the message is that label's plain-language message

  @card:PLAT-000 @api @op:PortalIdentity.whoAmI @negative
  Scenario: An unknown operation or a malformed body is refused in plain JSON
    Given an admin signed in through the API
    When the admin posts to an operation the portal-identity resource does not serve
    Then the call is refused with "PW_Error_Not_Found" with status 404
    When the admin posts a body with a field the operation does not take
    Then the call is refused with "PW_Error_Validation" with status 400

  @card:PLAT-000 @api @op:Chapters.listPublicChapters @negative @security
  Scenario: A call with no Salesforce session is refused
    Given no Salesforce session at all
    When anyone posts {} to "/services/apexrest/portwood/v1/chapters/listPublicChapters" on the org's API host
    Then the platform refuses it with status 401 and the error code "INVALID_SESSION_ID" in JSON
    And no Portwood code runs
