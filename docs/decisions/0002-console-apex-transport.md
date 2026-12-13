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

The `@AuraEnabled` controllers stay only where something calls them: LWC record pages, quick actions, and Flow screens call them through `@salesforce/apex`, as the LWC rule in CLAUDE.md says. An operation gets one when the score gives it the `lwc` or `flow` caller.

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

## Consequences (as built on `m0/console-transport`)

**Apex.** The generator now writes, in `force-app/core/contracts/classes`:

- **27 Console resources.** One `PW_Console<Service>Resource` per contract with staff operations, 150 operations in all.
  - Each is `@RestResource(urlMapping='/portwood/v1/console/<contract file name>/*')` and `global with sharing`.
  - Its one `@HttpPost` entry point hands the body to a small `Call` class per operation, which calls the same `PW_<Service>Services` accessor the Aura controllers use. The service runs in user mode as the signed-in user.
- **`PW_RestSupport`.** It serves both the Console resources and the portal's `PW_Guest*Resource` classes, and replaces the portal's `PW_GuestRestSupport`. It reads the body and runs the call. It answers JSON with `Cache-Control: no-store`, or a `{ labelKey, message }` error: 400 Validation and any other labeled error, 401 Not_Authorized, 404 Not_Found, 429 Rate_Limited, 500 Unexpected, 501 Not_Implemented. It never sends a stack trace. `PW_RestTestSupport` and `PW_RestSupportTest` replace the guest versions too.
- **No Aura controllers today.** No contract yet marks an operation with the `lwc` or `flow` caller, so the 27 `PW_<Service>Controller` classes are gone. They come back, holding only those operations, once the score names their callers. This is a change from part 5 of the generator change above: `exposure: [aura]` now means staff can call it, and the generator writes the Aura method only for the `lwc` and `flow` callers.

**Tests.** Each Console resource has a generated `PW_Console<Service>ResourceTest`. It sets test doubles for the service's parts through `PW_ServiceRegistry`, then checks:

- that every operation answers 200 with the serialized output and reaches its part;
- that every operation taking a list (at the top, or one level inside an input type) passes 200 items, or its `maxItems`, through unchanged (78 operations);
- that each labeled error, including the contract's own, maps to its status and keeps its label key;
- that only the permission set groups the contract's `access` names grant the class, that a user without them cannot call it, and that a user with one can. (Staff personas became permission set groups in the reconcile; a group grants what its `PW_Grants_*` sets grant.)

Apex tests cannot run a REST request as another user, so the permission test reads the class grants (`SetupEntityAccess`) rather than calling the resource as that user. On the scratch org `pwv-transport` all 797 Apex tests pass, and the 52 generated REST classes have 100% coverage.

**Permissions.** `score/permissions/contracts.yaml` grants each `PW_Console*Resource` to the sets the contract's `access` names. It grants the Aura controller to them only when one exists. `PW_Guest` gets only the guest resources, since `PW_RestSupport` needs no grant of its own. An Apex REST call also needs the "Apex REST Services" user permission. Standard User and System Administrator have it; Minimum Access - Salesforce does not. The fragment does not grant it: adding `userPermissions` to six sets lengthened their shared XML and added three `DetectCopyPasteForXml` findings. If staff can sit on a profile without it, the permission set model has to grant it (an open question for the conductor).

**TypeScript.**

- **Console transport.** `src/api/generated/restTransport.ts` sends each operation as `POST /services/apexrest/portwood/v1/console/...` through `createDataSDK().fetch`. The SDK resolves the URL against `SFDC_ENV.apiPath` and adds `X-CSRF-Token`.
  - It reads the body only when the answer is JSON.
  - It turns a labeled error body into `PwApiError` with that label key.
  - It turns a 401 or 403 with no label, such as an HTML refusal page, into `PW_Error_Not_Authorized`.
  - It turns anything else that is not data, a network failure included, into `PW_Error_Unexpected`.
  - Screens use `createConsoleClient(createRestTransport())`. The mocks keep `createMockTransport()`.
- **The Console holds only staff operations, and the portal only portal and public ones**, each in its own `operations.json` catalog.
- **Shared types.** The types both bundles need live once, as type-only TypeScript in `force-app/core/contracts/typescript/`. That covers every contract type and the transport and mock shapes. Each bundle re-exports them with `export type *`. The compiler erases them, so they never reach a built bundle or its source map, and `.forceignore` keeps them out of deploys.
- **Data as JSON.** Mock fixtures are JSON, loaded through each bundle's JSON source-map plugin.
- **Code Analyzer.** These changes took the 16 `DetectCopyPasteForTypescript` findings between the two bundles to zero, with no settings changed.

**Validator.** `npm run contracts:validate` adds these checks:

- Every `staff` operation has a Console route.
- `lwc` and `flow` need `aura` exposure.
- No contract file is named `console`.
- It warns when an LWC card uses an operation that lacks the `lwc` caller. Today 24 operations used by 14 LWC cards are in that state (26 warnings). The score needs `lwc` added to their callers.

**Graph Engine.** It now walks 51 entry points (27 Console resources and 24 portal resources), down from 174, because the per-operation Aura methods are gone.

**Live round trip.** On `pwv-transport`, the deployed Console called `createConsoleClient(createRestTransport()).chapters.listChapters(...)`. The call ran from a temporary probe that was never committed and was removed after the run; the committed bundle was then redeployed. The page sent `POST /services/apexrest/portwood/v1/console/chapters/listChapters` with `X-CSRF-Token`. The answer was `501 application/json {"labelKey":"PW_Error_Not_Implemented",...}`, from the generated stub, and the client raised `PwApiError` with that label key. See `0002/03-console-rest-roundtrip.png` and `0002/console-roundtrip.json`.

## Limits

- This probe used one org edition and one API version (67.0). If a later release gives UI bundles an Apex action API, revisit this decision.
- The Console and Lightning hosts differ, so the Console cannot use the Lightning host's session cookie through `fetch`. Every Console call goes to the bundle's own API path.
- No live Console call was made by a user without `PW_Admin`. The generated tests check that only the named sets grant each resource, and each operation's API regression script tests the refusal live.

## How to rerun

1. Deploy `force-app/core` and `force-app/portal` to a scratch org and assign the `PW_Admin` permission set group.
2. Open Portwood Console from the App Launcher.
3. In the browser console on the Console tab, repeat the requests in the Evidence section.
4. For the round trip through the generated client, call `createConsoleClient(createRestTransport())` from a screen (or a temporary probe) and watch the network panel: a stubbed operation answers `501` with a JSON `PW_Error_Not_Implemented` body.
