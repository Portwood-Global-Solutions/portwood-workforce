# 0002: How the Console reaches Apex

- **Status**: Proposed (Gate 0, Movement 0). The conductor accepts it, along with the generator change below.
- **Date**: 2026-12-13
- **Scope**: the React Console (`PW_Console`, a `CustomApplication` UI bundle in `force-app/core`) and the contracts generator

## Question

Can the React Console call an `@AuraEnabled` Apex method, either through `@salesforce/platform-sdk` or through the UI bundle SDK?

- If it can, the Console's transport uses that call.
- If it cannot, staff operations go through Apex REST, called with `sdk.fetch` and the CSRF token.

## Decision

**It cannot. Staff operations go through Apex REST.** The Console calls `POST /services/apexrest/portwood/v1/console/<module>/<operation>` through the Data SDK's `sdk.fetch`. On this surface, `sdk.fetch` gets the CSRF token from `/services/data/v67.0/ui-api/session/csrf` and sends it as `X-CSRF-Token`. It also fetches a new token and retries once if the server rejects the old one.

The `@AuraEnabled` controllers stay. LWC record pages, quick actions, and Flow screens call them through `@salesforce/apex`, as the LWC rule in CLAUDE.md says.

## Evidence (scratch org `pwv-gate0`, Enterprise edition, API 67.0)

1. **The Console was opened the way an admin opens it.** It was launched from the App Launcher; nothing was opened by URL.
   - The App Launcher opened `/app/c__PW_Console`, which the platform serves from the org's `*.my.salesforce.app` host. That is a different origin from the Lightning host, `*.lightning.force.com`.
   - Home rendered, and so did the first step of the demo wizard ("Which program is this for?"). See `0002/01-console-home.png` and `0002/02-demo-wizard.png`.
2. **The Console page has no Aura framework.**
   - `window.$A` is undefined.
   - `SFDC_ENV` carries `namespace`, `appName`, `basePath`, `apiPath` (`/`), `orgUrl`, `bundleId`, and `enableErrorTracking`. None of these is an Aura token or an Aura context.
3. **The SDKs offer no Apex call.**
   - `@salesforce/platform-sdk` 12.18 gives the data surface only two members: `graphql` and `fetch`.
   - Neither SDK has `@salesforce/apex`, an Apex action, or anything else that names `AuraEnabled`.
   - The SDK's own docs (`docs/data/04-surfaces-and-guards.md`) name Apex REST through `sdk.fetch` as the route to custom Apex.
4. **The Aura endpoint refuses the Console.** The probe posted a standard `ApexActionController` request for `PW_ChaptersController.listChapters`:

   | Where the request went | Result |
   | --- | --- |
   | The bundle's own host (`/aura`) | 403 with an HTML error page |
   | The bundle's API path | 403 with an HTML error page |
   | The org's Lightning host | Blocked by the browser (cross-origin, no CORS) |

5. **Apex REST works, and CSRF protects it.** Every request below was sent from the Console page:

   | Request | Result |
   | --- | --- |
   | `GET /services/data/v67.0/ui-api/session/csrf` | 200, returned a token |
   | `POST /services/apexrest/portwood/v1/chapters/listPublicChapters` with `X-CSRF-Token` | Reached Apex. It returned the generated stub's `501 PW_Error_Not_Implemented` body, which shows the call passed authentication and routing. |
   | The same POST without the token | 401 `UNAUTHORIZED_EXCEPTION` |
   | GraphQL with the token | 200 |

   The raw results are in `0002/probe-results.json`. Host names are replaced with `<mydomain>`.

## Generator change needed (contracts track)

The contracts generator now emits one transport for staff, the `@AuraEnabled` `PW_<Module>Controller`. The Console needs a second transport for the same operations. The change has five parts.

1. **A staff REST resource per module.** For every operation with the `staff` caller and `aura` exposure, also emit `PW_Console<Module>Resource` in `force-app/core/contracts/classes`:
   - `@RestResource(urlMapping='/portwood/v1/console/<module>/*')`, `global with sharing`.
   - It dispatches on the last path segment, as `PW_Guest*Resource` does.
   - It calls the same `PW_<Module>Service` in user mode.
   - Its error translation matches the controller's, with no stack traces.
   - It is not `without sharing`. These are logged-in staff calls, so CLAUDE.md's guest exception does not apply.
2. **Permissions.** The permission fragment (`score/permissions/contracts.yaml`) grants each `PW_Console*Resource` to the same sets that the contract's `access` grants the controller.
3. **TypeScript.** Emit a `restTransport.ts` beside `client.ts` in the Console bundle.
   - It implements `PwTransport.invoke(operationKey, input)` by posting JSON to `/services/apexrest/portwood/v1/console/<module>/<operation>` through `sdk.fetch`, which adds the CSRF token.
   - The URL is resolved against `SFDC_ENV.apiPath`.
   - It turns a non-2xx `{ message, labelKey }` body into the client's error type.
   - The mocks keep `mockTransport.ts`.
4. **Tests.** The generated Apex tests for each resource need the same `@IsTest(testFor=...)` modifier the controller tests carry. A rule in `rules.ts` should check that every `aura` operation with the `staff` caller has a Console route.
5. **No contract YAML changes.** `exposure: [aura]` keeps meaning "staff can call it", and the generator emits both the Aura and the REST transports from it.

The change roughly doubles the staff entry points that Graph Engine walks. The scan now analyzes 174 entry points with no problems; recheck its run time after the change.

## Limits

- This probe used one org edition and one API version (67.0). If a later release gives UI bundles an Apex action API, revisit this decision.
- The Console and Lightning hosts differ, so the Console cannot use the Lightning host's session cookie through `fetch`. Every Console call goes to the bundle's own API path.
- The probe did not test a Console call made by a user without `PW_Admin`. The permission work in the generator change covers that case, and each operation's API regression script tests it.

## How to rerun

1. Deploy `force-app/core` and `force-app/portal` to a scratch org and assign `PW_Admin`.
2. Open Portwood Console from the App Launcher.
3. In the browser console on the Console tab, repeat the requests in the Evidence section.
