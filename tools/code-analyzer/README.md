# Code Analyzer at zero

`npm run scan` runs Salesforce Code Analyzer with `code-analyzer.yml` and fails on any violation, at any severity, or on any "Parsing error" (a file the scanner skipped is not a pass). No rule is switched off and suppression comments are ignored (`suppressions.disable_suppressions: true`).

## Portwood's own rules

| Rule | Engine | What it stops |
| --- | --- | --- |
| `PW_TestRecordsComeFromTheFactory` | PMD XPath (`rules/pw-apex-rules.xml`) | `insert`/`upsert`, `Database.insert*`/`upsert`, `Test.loadData` in any `@IsTest` class other than `PW_TestDataFactory` |
| `PW_NoSuppressionMarkers` | regex | `NOPMD`, `code-analyzer-suppress`, `eslint-disable`, `@SuppressWarnings` |
| `PW_NoCalloutsOutsideEmailConnectors` | regex, second pass | `HttpRequest`, `HttpResponse`, `HttpCalloutMock`, `new Http(`, `callout:`, Named and External Credentials, remote sites, CSP trusted sites, anywhere except `force-app/email-connectors/` |

`npm run scan:test-rules` proves each rule fires on the bad samples in `fixtures/` and stays silent on the good ones.

## Field names and ProtectSensitiveData

PMD's `ProtectSensitiveData` flags any custom field that is not EncryptedText when its API name contains one of these words, as a case-insensitive substring (from the rule's source in the installed engine):

AADHAAR, AADHAR, ACCESS, AES128, AES192, AES256, API KEY, API-KEY, APIKEY, API_KEY, ASYMMETRICKEY, ASYMMETRIC_KEY, AUTH, AUTH-TOKEN, AUTHENTICATE, AUTHENTICATION, AUTHN, AUTHORIZATION, AUTHZ, BASIC, BEARER, CERT, CLIENT_SECRET, CODE, COOKIE, CRED, CREDENTIAL, CREDITCARD, CREDIT_CARD, CREDS, DRIVERLICENSE, DRIVERSLICENSE, DRIVERS_LICENSE, DRIVER_LICENSE, ENCRYPT, FALSE, GRANT_TYPE, HASH, HMAC, JWT, KEY, NATIONALID, NATIONALIDENTIFIER, NATIONAL_ID, NATIONAL_IDENTIFIER, OAUTH, PASS, PASSPORT, PASSWD, PASSWORD, PRIVATE, PUBLIC, REFRESH, REFRESHTOKEN, REFRESH_TOKEN, SALT, SECRET, SESSIONID, SESSION_ID, SIGN, SIGNATURE, SOCIALSECURITY, SOCIAL_SECURITY, SSN, SYMMETRICKEY, SYMMETRIC_KEY, TOKEN, TRUE.

Pick names that pass instead of suppressing: `PW_Booking__c` not `PW_Assignment__c`, `PW_Accepted_On__c` not `PW_Signed_On__c`, `PW_Zip__c` not `PW_Postal_Code__c`, `PW_Minimum_Score__c` not `PW_Passing_Score__c`, `PW_Show_On_Portal__c` not `PW_Public__c`.
