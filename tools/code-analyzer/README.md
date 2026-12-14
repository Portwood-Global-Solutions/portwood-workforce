# Code Analyzer at zero

`npm run scan` runs Salesforce Code Analyzer with `code-analyzer.yml` and fails on any violation, at any severity, or on any "Parsing error" (a file the scanner skipped is not a pass). No rule is switched off and suppression comments are ignored (`suppressions.disable_suppressions: true`).

## What a scan runs

`npm run scan` holds the code to the AppExchange security review bar (CLAUDE.md standing rule 9). It selects the Recommended, Security, and AppExchange rule sets plus every rule of PMD, CPD, Graph Engine (`sfge`), Flow, RetireJS, and `uibundle`; ESLint and regex rules come in through their Recommended, Security, and AppExchange tags. It needs Salesforce CLI with `@salesforce/plugin-code-analyzer` 5.17.0 (the first release with the `uibundle` engine; CI pins it), Java 11 or later, and Python 3.10 or later.

Build every UI bundle first (`npm run build` in the bundle): the `uibundle` engine checks the built bundle's source maps against its source, and the scan fails when a bundle has no build.

The portal links the Console's UI kit in as `node_modules/@portwood/kit`, so the `uibundle` engine treats those files as a dependency and does not compare them with their source. `kit-check.ts` does that instead: the scan fails when the portal's kit links point anywhere but the Console's `src/ui`, `src/wizard`, and `src/i18n`, or when a built bundle ships a kit file whose text is not the Console's file. `docs/build/portal-kit.md` says why.

A zero is only trusted when every engine really ran (`engine-checks.ts`). The scan also fails when an engine did not run (the Flow engine may sit idle only while the repo has no Flow files), when the log has a Warn or Error line for an engine, when Graph Engine prints no path summary or writes an ERROR line in its own log, or when Apex has an `@AuraEnabled`, `@InvocableMethod`, `@RemoteAction`, `@NamespaceAccessible`, or `global` method but Graph Engine found no entry point. The scan prints Graph Engine's counts (files compiled, paths, entry points).

Each run writes JSON, HTML, and CSV reports for both passes to `reports/code-analyzer/` (git ignores `/reports/code-analyzer/`); CI uploads that folder, and each release attaches it, as a security review submission would.

## Portwood's own rules

| Rule | Engine | What it stops |
| --- | --- | --- |
| `PW_TestRecordsComeFromTheFactory` | PMD XPath (`rules/pw-apex-rules.xml`) | `insert`/`upsert`, `Database.insert*`/`upsert`, `Test.loadData` in any `@IsTest` class other than the generated `PW_TestDataFactory` and `PW_TestDataFactoryEngine` |
| `PW_NoSuppressionMarkers` | regex | `NOPMD`, `code-analyzer-suppress`, `eslint-disable`, `@SuppressWarnings` |
| `PW_NoCalloutsOutsideEmailConnectors` | regex, second pass | `HttpRequest`, `HttpResponse`, `HttpCalloutMock`, `new Http(`, `callout:`, Named and External Credentials, remote sites, CSP trusted sites, anywhere except `force-app/email-connectors/` |
| `PW_UrgentMailOnlyFromIdentity` | regex, third pass | A call to `sendUrgent(` (urgent sign-in and email-change mail, which skips opt-outs and quiet hours) anywhere except `force-app/core/identity/` and Messaging's sends service and its two tests (`URGENT_SENDERS` in `lib.ts`) |

`npm run scan:test-rules` proves each rule fires on the bad samples in `fixtures/` and stays silent on the good ones.

## Field names and ProtectSensitiveData

PMD's `ProtectSensitiveData` flags any custom field that is not EncryptedText when its API name contains one of these words, as a case-insensitive substring (from the rule's source in the installed engine):

AADHAAR, AADHAR, ACCESS, AES128, AES192, AES256, API KEY, API-KEY, APIKEY, API_KEY, ASYMMETRICKEY, ASYMMETRIC_KEY, AUTH, AUTH-TOKEN, AUTHENTICATE, AUTHENTICATION, AUTHN, AUTHORIZATION, AUTHZ, BASIC, BEARER, CERT, CLIENT_SECRET, CODE, COOKIE, CRED, CREDENTIAL, CREDITCARD, CREDIT_CARD, CREDS, DRIVERLICENSE, DRIVERSLICENSE, DRIVERS_LICENSE, DRIVER_LICENSE, ENCRYPT, FALSE, GRANT_TYPE, HASH, HMAC, JWT, KEY, NATIONALID, NATIONALIDENTIFIER, NATIONAL_ID, NATIONAL_IDENTIFIER, OAUTH, PASS, PASSPORT, PASSWD, PASSWORD, PRIVATE, PUBLIC, REFRESH, REFRESHTOKEN, REFRESH_TOKEN, SALT, SECRET, SESSIONID, SESSION_ID, SIGN, SIGNATURE, SOCIALSECURITY, SOCIAL_SECURITY, SSN, SYMMETRICKEY, SYMMETRIC_KEY, TOKEN, TRUE.

Pick names that pass instead of suppressing: `PW_Booking__c` not `PW_Assignment__c`, `PW_Accepted_On__c` not `PW_Signed_On__c`, `PW_Zip__c` not `PW_Postal_Code__c`, `PW_Minimum_Score__c` not `PW_Passing_Score__c`, `PW_Show_On_Portal__c` not `PW_Public__c`.
