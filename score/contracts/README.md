# Service contracts

Each file here describes one Portwood service: every operation it offers, who may call it, what goes in and comes out, which errors it can raise, which objects it touches, and how much of the governor budget it may spend. Builders code against these contracts; nobody codes against another builder's class.

`tools/generators/contracts` turns the contracts into code, and `tools/generators/contracts/validate.ts` checks them together with the task cards in `score/tasks`.

```bash
node tools/generators/contracts/index.ts          # write generated files
node tools/generators/contracts/index.ts --check  # fail if anything is out of date
node tools/generators/contracts/validate.ts       # check contracts and task cards
```

## Files

| File | What it holds |
| --- | --- |
| `_common.yaml` | Errors and types every contract may use (`DateRange`, `SubmitResult`, the common error keys) |
| `<service>.yaml` | One service. The file name is the service name in kebab case |

## A contract file

```yaml
service: Eligibility            # PascalCase; names every generated class
module: ELG                     # task card prefix for the cards that build it
folder: eligibility             # force-app/core/<folder>/ holds the hand-written classes
summary: Decides whether a person may take a shift, and says why not.
access: [Admin, Coordinator, ShiftLead]   # staff permission sets that get the Console resource (and the Aura controller)

parts:                          # optional; one task card builds each part (default: one part, Core)
  Checks: Whether a person may take a shift, and why not.
  Compliance: Each person's compliance summary.

objects:                        # alias -> API name; every other field refers to the alias
  Contact: Contact
  Shift: PW_Shift__c
  WaiverAcceptance: PW_Waiver_Acceptance__c
  AssignmentChanged: PW_Assignment_Changed__e

enums:
  EligibilityReasonCode: [CapacityFull, Overlap, MissingWaiver]

types:
  EligibilityResult:
    description: One person and one shift, with the reasons they cannot sign up.
    fields:
      contactId: Id
      shiftId: Id
      eligible: Boolean
      reasons: List<EligibilityReason>
      note: String?             # a trailing ? makes a field optional

errors:                         # label key -> plain-language default text (grade 6)
  PW_Error_Elg_Unknown_Shift: We could not find that shift.

operations:
  checkEligibility:
    part: Checks                # the part that builds it (default: the first part)
    summary: Check whether each person may take each shift, and why not.
    callers: [staff, system]
    exposure: [aura, invocable]
    invocable: PW_CheckEligibilityAction
    cacheable: true
    inputs:
      contactIds: List<Id>
      shiftIds: { type: List<Id>, maxItems: 50 }
    output: List<EligibilityResult>
    errors: [PW_Error_Validation, PW_Error_Elg_Unknown_Shift]
    reads: [Contact, Shift, WaiverAcceptance]
    writes: []
    publishes: []
    budget: { soql: 8, dml: 0, cpuMs: 1500 }

jobs:
  PW_WaiverExpiryJob: { schedule: "nightly 02:00", calls: expireWaivers, batchSize: 200 }
```

### Parts

A big service is split into parts so that each task card owns one class and stays near 400 changed lines. Every part gets its own interface `PW_I<Service><Part>Service`, its own stub, and its own implementation class `PW_<Service><Part>Service`. Callers reach a part through the generated `PW_<Service>Services` class, for example `PW_HoursServices.roster().applyRosterActions(actions)`. A service with no `parts:` has one part, `Core` (`PW_WaitlistServices.core()`). Part names are PascalCase and their accessor may not be an Apex reserved word.

### Renaming an object

Objects are named once, in the `objects:` map at the top of the file. If the data model renames `PW_Waiver_Acceptance__c` to `PW_Waiver_Signature__c`, change the value on that one line; every operation keeps using the alias. The validator warns when an API name is missing from `score/model`.

### Types

| Contract type | Apex | TypeScript |
| --- | --- | --- |
| `Id` | `Id` | `RecordId` (string) |
| `String` | `String` | `string` |
| `Boolean` | `Boolean` | `boolean` |
| `Integer`, `Long`, `Decimal`, `Double` | same | `number` |
| `Date` | `Date` | `IsoDate` (`2027-01-09`) |
| `Datetime` | `Datetime` | `IsoDateTime` (`2027-01-09T14:00:00.000Z`) |
| an enum name | `String` (validated by the service) | a union of the values |
| a type name | `PW_<Type>Dto` | `interface <Type>` |
| `List<T>` | `List<T>` | `T[]` |
| `Map<String,T>` | `Map<String, T>` | `Record<string, T>` |

- A field written as `name: Type` is required; `name: Type?` is optional. The long form is `name: { type: Type, optional: true, maxLength: 255, maxItems: 200, min: 0, max: 23, format: email, description: ... }`; `min` and `max` are for numbers. Quote a description that holds a comma (`description: "On or after earliestDate, at most 365 days out"`): inside `{ }` YAML ends a plain value at the first comma, and the loader refuses the stray key that the rest of the sentence would become (A30).
- Every list input holds at most 200 items unless `maxItems` says otherwise, and every service method must stay inside its budget at that size.
- Files travel as base64 strings with a file name (`fileName`, `fileBase64`); the service writes the ContentVersion.
- Field names never contain Token, Signature, Hash, PIN, Secret, or Password (the validator's guard for Code Analyzer's sensitive-data rule). Use `inkImage`, `textDigest`, `unlockCode`. The inputs `session`, `sessionKey`, and `identity` are taken by the generated portal entry points.
- A type has at most 15 fields and a service at most 19 staff operations and 19 portal operations (one REST resource each), so Code Analyzer's `TooManyFields` and `ExcessivePublicCount` stay at zero. Split a type before it grows past that.
- Type names are unique across every contract; any contract may use another contract's types.
- An enum that holds a model picklist's values is linked to it under `picklists:` (`IncidentKind: PW_Incident__c.PW_Incident_Type__c`), and lists exactly the picklist's values in the same order; `{ field: PW_X__c.PW_Y__c, subset: true }` allows only some of them (an input that accepts a few). The model's values win; change the picklist in `score/model` when a contract's word is clearly better for people. The validator refuses an enum that looks like a picklist (half or more of its values match one) but is not linked; write `EnumName: none` under `picklists:` when the likeness is a coincidence.
- Email templates are named by key (`templateKey: PW_Shift_Confirmation`) from `score/templates`; reports and dashboards by developer name from `score/reports`; settings and feature switches by the setting and feature keys in `score/model/README.md`.

### Words

Portwood Workforce keeps volunteer words where they describe people and the domain. The shift, assignment, hours, role, and eligibility contracts speak of a person or worker Contact instead, so a non-volunteer worker (for example paid staff) can be added later without renaming an operation or a type. Rosters already carry `workerType`.

### Callers

| Caller | Who | Generated entry point | What the service receives |
| --- | --- | --- | --- |
| `staff` | A licensed user in the Console | An operation on `PW_Console<Service>Resource` (core, Apex REST, `with sharing`) | The inputs; the service runs in user mode |
| `lwc` | An LWC on a record page or a quick action | `@AuraEnabled` method on `PW_<Service>Controller` (core, `with sharing`) | The inputs; the service runs in user mode |
| `flow` | A Flow screen component (an LWC inside a Flow) | `@AuraEnabled` method on `PW_<Service>Controller` | The inputs; the service runs in user mode |
| `guestToken` | A person (a volunteer today) signed in by magic link, or a large org mode portal user | `PW_Guest<Service>Resource` (portal, Apex REST) | `PW_Identity` (scope `self`) first, then the inputs |
| `leadToken` | A shift lead in the portal's lead tools | `PW_Guest<Service>Resource` | `PW_Identity` (scope `lead`) first |
| `kioskToken` | A registered kiosk device | `PW_Guest<Service>Resource` | `PW_Identity` (scope `kiosk`) first |
| `public` | Anyone, with no session (published opportunities, events, the apply form, sign-in, single-use links) | `PW_Guest<Service>Resource` | The inputs only |
| `system` | Another service, a job, a trigger, a Flow, or an outside system | none, or the invocable action or REST resource named in the contract | The inputs |

Rules the validator enforces:

- `guestToken`, `leadToken`, and `kioskToken` may be mixed with each other but not with `staff`, `lwc`, `flow`, `system`, or `public`. A volunteer action and a staff action are two operations, even when they share code.
- Every `staff` operation has a Console route (`/portwood/v1/console/<contract file name>/<operation>`), so it needs `aura` exposure and no hand-built `rest:` class. No contract file may be named `console`.
- `lwc` and `flow` need `aura` exposure. They are the only callers that get an `@AuraEnabled` method: the generator writes no Aura controller that nothing calls. An LWC card that consumes an operation without the `lwc` caller gets a validator warning.
- `public` may be mixed only with `system`.
- The generated resource resolves the session through `PW_IdentityResolver.resolve(session)` and checks the identity's scopes before the service runs, so no operation can skip the check. Scopes: `guestToken` needs `self`, `leadToken` needs `lead`, `kioskToken` needs `kiosk` (the `PW_Identity.SCOPE_*` constants); an operation open to several callers accepts any of their scopes.
- Portal operations take at most 2 inputs (the identity takes a slot under Code Analyzer's limit of 3 parameters on the part interface); staff, public, and system operations take at most 3. Use a request type for more.
- No input is a Boolean (Code Analyzer's `AvoidBooleanMethodParameters`); use an enum or a field on a request type.

### Exposure

| Value | Meaning | Who writes it |
| --- | --- | --- |
| `aura` | Staff can call it. For `staff`: an operation on the generated `PW_Console<Service>Resource`. For `lwc` and `flow`: also an `@AuraEnabled` method on `PW_<Service>Controller` | Generated |
| `rest` | For `guestToken`, `leadToken`, `kioskToken`, and `public` callers: an operation on the generated `PW_Guest<Service>Resource`. With `rest: PW_<Name>Resource`: a hand-built REST class (the calendar feed, provider results) | Generated, or the task card that owns the class |
| `invocable` | `@InvocableMethod` class named by `invocable:`, a thin wrapper over the service for Flow | The task card that owns the class |
| `internal` | No entry point; other services and jobs call it through `PW_<Service>Services` | — |

The portal reaches Apex only through REST: Aura calls from a React Experience site answer with the app's HTML, not data. Each `PW_Guest<Service>Resource` is a `global without sharing` `@RestResource` at `/services/apexrest/portwood/v1/<contract file name>/*`. A call is `POST .../portwood/v1/hours/selfCheckIn` with the inputs as one JSON object, plus `"session"` (the portal session key) for signed-in operations. The answer is the JSON of the output, or `{"labelKey", "message"}` with status 401 (not authorized), 404 (unknown operation), 429 (rate limited), 501 (not built yet), 500 (unexpected, logged), or 400 (any other Portwood error, and bodies with unknown fields, bad Ids, or bad dates).

The Console reaches Apex the same way (decision 0002, `docs/decisions/0002-console-apex-transport.md`): it is a UI bundle on its own domain, where Aura calls are refused. Each `PW_Console<Service>Resource` is a `global with sharing` `@RestResource` at `/services/apexrest/portwood/v1/console/<contract file name>/*`. A call is `POST .../portwood/v1/console/hours/approveTimeEntries` with the inputs as one JSON object, sent through the Data SDK's `sdk.fetch`, which adds the `X-CSRF-Token` header. The service runs in user mode as the signed-in user, only the permission sets in `access` grant the class, and the answer has the same shape and statuses as the portal's. The staff sets also get the "Apex REST Services" user permission, which every Apex REST call needs.

`cacheable: true` marks a read-only staff operation as `@AuraEnabled(cacheable=true)` for LWC wire adapters; it takes effect on the Aura method only. It is not allowed on operations that write.

### Errors

Every operation lists the label keys it may raise. Common keys live in `_common.yaml`; a service's own keys use `PW_Error_<Module>_<Reason_Words>` (words joined by underscores, as in `PW_Error_Asg_Shift_Full`, matching the keys `PW_Exception` already uses). The English text here is the default the labels track copies into `score/labels`; services throw `PW_Exception` with the key. The Aura controllers turn it into an `AuraHandledException` with the plain-language message; the Console and portal resources answer with the key, the message, and an HTTP status. Anything that is not a `PW_Exception` is logged to `PW_ErrorLog` and becomes `PW_Error_Unexpected`.

A staff caller with none of the Portwood permission set groups the contract's `access:` names gets `PW_Error_Not_Authorized` from the controller before the service runs, so operations do not list it for that reason. Operations list it when the service itself refuses a record or a caller (a token outside its scope, a record in another chapter).

### Budget

`budget` is the most one call may spend at the largest allowed input: SOQL queries, DML statements, and CPU milliseconds (`rows` and `heapKb` are optional). The contract tests and the 200-record bulk tests on each task card hold the service to it.

### Providers (extension points)

A contract may declare `providers:`, an Apex interface that another class implements and a Portwood Settings field names (A22). Each one gives a `summary`, the `setting` field (`PW_..._c` on `PW_Settings__mdt`), the `error` label key to throw when there is no provider, and `methods`, each with a `summary`, `params` (name to `{ type, description }`, plain Apex types), and `returns` (`{ type, description }`). The generator writes the interface, the resolver `<Name>s.resolve()`, and its test. Example: `PW_DocumentProvider` in `recognition.yaml`, which `PW_DocumentProviders.resolve()` finds through `PW_Document_Provider__c`.

## What the generator writes

All of it carries a `GENERATED` header naming its source, and `--check` fails CI when it drifts.

| Output | Path |
| --- | --- |
| Part interfaces `PW_I<Service><Part>Service` (portal operations take `PW_Identity` first) | `force-app/core/contracts/classes/` |
| Part stubs `PW_<Service><Part>ServiceStub`: every method throws the labeled `PW_Error_Not_Implemented` | `force-app/core/contracts/classes/` |
| `PW_<Service>Services`: one accessor per part | `force-app/core/contracts/classes/` |
| DTO `PW_<Type>Dto` for every type, with public `@AuraEnabled` fields | `force-app/core/contracts/classes/` |
| Console REST resource `PW_Console<Service>Resource` and `PW_Console<Service>ResourceTest` (success, each labeled error's status, 200-item lists, and the permission sets that grant it) | `force-app/core/contracts/classes/` |
| Aura controller `PW_<Service>Controller`, only for operations with the `lwc` or `flow` caller | `force-app/core/contracts/classes/` |
| `PW_RestSupport` (serves every generated REST resource), `PW_RestTestSupport`, and their test | `force-app/core/contracts/classes/` |
| `PW_ServiceRegistry`, `PW_ContractSupport`, and their test | `force-app/core/contracts/classes/` |
| Provider interfaces (`providers:`), their resolver `<Name>s`, and its test | `force-app/core/contracts/classes/` |
| Contract tests `PW_<Service>ContractTest` | `force-app/core/contracts/classes/` |
| Portal REST resource `PW_Guest<Service>Resource` and `PW_Guest<Service>ResourceTest` | `force-app/portal/contracts/classes/` |
| Every contract type, and the transport and mock shapes, as type-only TypeScript both bundles re-export (never built into a bundle, never deployed) | `force-app/core/contracts/typescript/` |
| Console client, operation catalog (`operations.json`, with each Console REST path), REST transport and its test | `force-app/core/main/default/uiBundles/PW_Console/src/api/generated/` |
| Console mock transport, fixtures (`fixtures.json`), Vitest contract test | `force-app/core/main/default/uiBundles/PW_Console/src/api/mocks/` |
| Portal client, catalog with REST paths, fetch transport, and mocks that refuse signed-in calls without a session (portal and public operations only) | `force-app/portal/main/default/uiBundles/PW_Portal/src/api/generated/` and `.../mocks/` |
| Task board | `docs/build/task-board.md` |

Every entry point hands its inputs to a small inner `Call` class, and `PW_ContractSupport.run` (Aura) or `PW_RestSupport.serve` (Console and portal REST) does the error handling in one place, so the entry points have no branches. Data the bundles read (the operation catalog and the mock fixtures) is JSON, loaded through the bundle's JSON-sourcemap Vite plugin, and each bundle's runtime code holds only its own operations, so the two bundles share no copied code. DTOs use public fields rather than properties, so Boolean fields do not become Boolean setter parameters.

### How a builder plugs in

1. Write `PW_<Service><Part>Service` in `force-app/core/<folder>/classes/`, `public with sharing`, with a public no-argument constructor that touches no data, implementing `PW_I<Service><Part>Service`.
2. `PW_ServiceRegistry` finds it by name at run time. Until it exists, the registry hands out the stub, so every generated controller and resource already compiles, deploys, and answers with a labeled "not built yet" error.
3. Portal operations arrive with a resolved `PW_Identity`. Do their reads and writes in `PW_<Service>System` (`without sharing`, system mode, every query filtered to the identity's Contact or the group, household, or led shifts it may act for), never in the user-mode service class.
4. Before an answer shows a lookup's parent fields (a person's, program's, or event's name through `PW_Contact__r.Name` and the like), pass every parent Id to `PW_ReadableRecords.readable(ids)` once and fill those fields only for the Ids it returns; leave the rest blank and keep the row. A user-mode query answers a parent's fields even when the caller cannot open the parent (RT-45). Master-detail parents, objects whose org-wide default is Read, and User lookups need no check. Prove it with the test in `docs/security/templates/rt-lookup-parent-fields.md`. The check costs 1 SOQL query per parent object type, so an operation that shows a lookup's name adds 1 SOQL per object type to its budget, and the Id rows it reads count toward a rows budget (A55). It cannot be folded into the main query: a subquery rooted at Contact drops the rows whose person the user cannot open, and those rows must come back with a blank name. Never use `UserRecordAccess` for a readability check: its `HasReadAccess` is true for a record a restriction rule hides (PLC-006, A52).
5. Call another service through its parts: `PW_EligibilityServices.checks().checkEligibility(contactIds, shiftIds)`.
6. Tests can swap any part with `PW_ServiceRegistry.setOverride('PW_<Service><Part>Service', double)`. A double implements the whole interface, so the card that adds an operation to a contract also adds it to every test double of that interface. `npm run contracts:gaps` reads no test class, and a double that lacks an operation stops a fresh build (A54).
7. Never edit generated files. Change the contract, run the generator, and commit both.

### How a screen plugs in

```ts
import { createConsoleClient } from '@/api/generated';
import { createMockTransport } from '@/api/mocks';

const api = createConsoleClient(createMockTransport());
const results = await api.eligibility.checkEligibility({ contactIds, shiftIds });
```

Screens build against `createMockTransport()` in Movement 1 (override any handler, make an operation fail with a label key, or take a typed sample with `sample('ShiftView', { name: 'Food bank' })`), and switch to the live transport in Movement 2 without changing a call: `createConsoleClient(createRestTransport())` posts to `/services/apexrest/portwood/v1/console/...` through the Data SDK's `sdk.fetch` (which adds the CSRF token) and turns failures, and any answer that is not JSON, into `PwApiError` with a label key. The portal's live transport is generated: `createPortalClient(createFetchTransport({ session, csrfToken }))` posts to `${SFDC_ENV.apiPath}/services/apexrest/portwood/v1/...` with a plain same-origin `fetch`, adds `X-CSRF-Token` for logged-in site users, and turns failures into `PwApiError` with the label key.
