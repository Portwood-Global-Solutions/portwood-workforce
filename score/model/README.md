# Data model score

The files in this folder define every object, field, picklist, relationship, sharing setting, field
permission, and sample-data rule in Portwood Workforce. Nothing under
`force-app/core/main/default/{objects,permissionsets,permissionsetgroups,globalValueSets,customMetadata}`
or the `PW_TestDataFactory*` classes is written by hand: the model generator builds them from this score.

| File | Holds |
| --- | --- |
| `<area>.yaml` | One area (people, programs, scheduling, ...): its objects and fields |
| `permission-sets.yaml` | The Portwood personas (permission set groups and sets) and the alias each area file uses for them |
| `value-sets.yaml` | Global value sets: picklist values several fields share |
| `access-changes.yaml` | Every deliberate change to a persona's access, with its reason (checked by `npm run access:parity`) |
| `generated/` | Generator output kept next to the score: the sample-data plan and per-area permission fragments |

## Running the generator

The generator runs with every other generator from the repo root. Node 22.18 or later runs the
TypeScript directly.

```sh
npm ci                                          # once, at the repo root
npm run generate                                # every generator, model included
node tools/generators/model/index.ts --check    # exit 1 if a fresh run would change any file
npm run typecheck                               # includes tools/generators/model/tsconfig.json
```

The generator checks the whole score before it writes anything and lists every problem with its
file and path. Output is sorted and deterministic, every file carries a `GENERATED` comment naming
its source, and files the generator wrote before but no longer writes are removed.

| Output | Path |
| --- | --- |
| Objects, fields, platform events, custom metadata types, custom settings | `force-app/core/main/default/objects/**` |
| Custom metadata records | `force-app/core/main/default/customMetadata/**` |
| Permission sets, assembled from model access plus `score/permissions/*.yaml` | `force-app/core/main/default/permissionsets/**` |
| Permission set groups, one per staff persona | `force-app/core/main/default/permissionsetgroups/**` |
| The portal persona's group and the guest set | `force-app/portal/main/default/{permissionsetgroups,permissionsets}/**` |
| Global value sets | `force-app/core/main/default/globalValueSets/**` |
| Apex test data factory and its test | `force-app/core/main/default/classes/PW_TestDataFactory*` |
| TypeScript record types and picklist unions | `force-app/core/main/default/uiBundles/PW_Console/src/api/generated/records.ts` |
| React test fixtures | `force-app/core/main/default/uiBundles/PW_Console/src/test/fixtures/index.ts` |
| Sample-data plan for seeding orgs | `score/model/generated/sample-data-plan.json` |
| Permission fragments, one per area | `score/model/generated/permission-fragments/<area>.json` |

## Area file format

```yaml
area: scheduling                 # also names the factory class: PW_TestDataFactoryScheduling
label: Scheduling
description: One sentence about the area.
objects:
  PW_Shift__c:
    kind: object                 # object (default), standard, setting, metadata, or event
    label: Shift
    plural: Shifts
    description: What one record is.
    name: { type: Text, label: Shift Name }        # or { type: AutoNumber, label: ..., format: "SH-{000000}" }
    sharing: Private             # Private (default), Read, ReadWrite; master-detail children are always ControlledByParent
    access: { coordinator: CRED, shiftLead: RE, portal: R }
    sample: { count: 400, fixtures: 6 }            # rows in the sample-data plan, rows in the React fixtures
    nameSample: { kind: pattern, pattern: "Shift {n}" }
    factory:
      with: [PW_Capacity__c, PW_Status__c]         # adds withCapacity(...) and withStatus(...) to the builder
      helpers:                                     # extra builder methods
        - { name: withAge, param: Integer years, field: Birthdate, value: "Date.today().addYears(-years)", doc: One line. }
    fields:
      PW_Capacity__c:
        type: Number(4,0)
        label: Spots
        required: true
        default: 10
        help: Shown as the field's help text. Plain words.
        sample: { kind: number, min: 2, max: 20 }
        factory: "10"            # Apex expression used by the test data factory
```

Other object keys: `standardFields` (standard fields the score uses on Contact and Account, with
their sample and factory rules), `reparentable` (master-detail children that may move),
`visibility` (`Public` or `Protected` for metadata and settings), `settingType` (`Hierarchy`),
`publishBehavior` (`PublishAfterCommit` or `PublishImmediately` for events), and `records` (custom
metadata records: `developerName: { label, values }`).

### Field keys

| Key | Meaning |
| --- | --- |
| `type` | `Text(n)`, `TextArea`, `LongText(n)`, `Html(n)`, `Number(p,s)`, `Currency(p,s)`, `Percent(p,s)`, `Checkbox`, `Date`, `DateTime`, `Time`, `Email`, `Phone`, `Url`, `Picklist`, `MultiPicklist`, `Lookup(Object)`, `MasterDetail(Object)`, `Formula(Type)` with `formula`, `Rollup` with `rollup`, `Location` |
| `label`, `help`, `description` | Field label, inline help (required on every field), and admin description |
| `required`, `unique`, `externalId`, `default` | As in Salesforce. Long text cannot be required in metadata. |
| `values` | Picklist values, in order. A value can be `{ value, label }`. |
| `relationshipName`, `relationshipLabel` | Required on every custom lookup and master-detail |
| `sharing` | Master-detail only. `Read` writes `writeRequiresMasterRead`: anyone who can read the master and edit this object can save a child. `ReadWrite` (the default) needs edit access to the master. |
| `formula`, `blankAs` | Formula text and `zero` or `blank` |
| `rollup` | `{ op: count\|sum\|min\|max, child, field, where: { Field: [values] } }` |
| `history` | Track field history (20 per object at most; not on Contact or Account, because a package cannot turn history on for a standard object) |
| `sensitive` | `{ level, compliance }`: data classification. Levels: Public, Internal, Confidential, Restricted, MissionCritical. Compliance: CCPA, COPPA, GDPR, HIPAA, PCI, PersonalInfo, PII. |
| `access` | Per-field override by alias: `none`, `read`, or `edit`; `*` means every set |
| `staffOnly`, `staffOnlyEdit` | Hidden from, or read-only for, the portal permission set |
| `apexOnly` | No permission set gets the field; only system-mode Apex reads it (digests) |
| `systemManaged` | Read-only for everyone; set by Portwood code |
| `group` | Field group; only permission sets that list the group in `fieldGroups` see it (demographics) |
| `factory` | Apex expression the factory uses. `'{n}'` is a sequence number, `'{u}'` is unique across tests, `'{digest}'` is a random SHA-256 hex string. |
| `factoryCreate` | The factory makes a parent record for this lookup when the test does not give one |
| `sample` | Rule for the sample-data plan and React fixtures (kinds below) |

Sample kinds: `ageBelow`, `blank`, `bool`, `city`, `code`, `company`, `const`, `country`,
`currentUser`, `date`, `datetime`, `derived`, `difference`, `digest`, `email`, `firstName`,
`fullName`, `geo`, `ip`, `lastName`, `list`, `number`, `offset`, `paragraph`, `parent`, `pattern`,
`phone`, `pick`, `picks`, `postalCode`, `sentence`, `sequence`, `state`, `street`, `time`,
`timeZone`, `url`, `userAgent`, and the others listed in `tools/generators/model/validate.ts`.
Dates are relative to the fixture day (`FIXTURE_TODAY`), so fixtures never change between runs.

## Access letters

`C` create, `R` read, `E` edit, `D` delete, `V` view all, `M` modify all. Admin gets `CREDVM` on
every data object unless the object says otherwise. `none` (for example `admin: none`) gives a set no
access at all, for objects only system-mode Apex may touch, such as the setting that holds the
sign-in pepper.

- `C`, `E`, and `V` need `R`; `D` needs `RE`; `M` needs `REDV`.
- A master-detail child needs `R` on its master, and `V` or `M` on the child needs the same on the master.
- Reading Contact needs reading Account.
- The portal set never gets `V` or `M`. The guest set gets no object or field access at all.
- Platform events take `C` and `R` (and `C` needs `R`). Custom metadata and settings take only `R`.

Field access follows from object access: `E` on the object means edit on its fields unless the field
is a formula, a roll-up, `systemManaged`, or limited by `access`, `staffOnly`, `staffOnlyEdit`, or
`apexOnly`. Required and master-detail fields never appear in permission sets, because Salesforce
grants them with the object.

### Permission fragments from other tracks

Tracks that add classes, pages, tabs, apps, custom permissions, or user permissions to a Portwood
permission set write `score/permissions/<module>.yaml`:

```yaml
grants:
  coordinator:
    classes: [PW_ShiftController]
    tabs: { PW_Console: Visible }
    customPermissions: [PW_Approve_Hours]
  guest:
    classes: [PW_GuestShiftResource]   # guest may list only classes and pages
```

The generator merges every fragment with the model's object and field access into each persona's
access, so no two tracks edit the same permission set file.

### Personas are permission set groups

A persona marked `group: true` in `permission-sets.yaml` (admin, coordinator, shift lead, event
staff, chapter coordinator, safety officer, portal) ships as a **permission set group** with that
persona's API name (`PW_Admin`, `PW_Coordinator`, ...). Assign the group, never its parts. The
generator splits all the personas' grants into small `PW_Grants_*` permission sets: each grant (one
object letter, one field read or edit, one class, app, or user permission) lives in exactly one
set, named for the personas that hold it (`PW_Grants_All_Staff`, `PW_Grants_Admin_Coord`, ...), and
each group lists the sets that add up to exactly its persona's access. So a shared grant is written
once, and the generator checks that every group's sets add up to its persona and no more.

`PW_Guest` and the `PW_Demographics` add-on stay plain permission sets. The portal group includes
`PW_Guest` (`includes: [guest]`), so a large org mode portal login can call the portal REST classes.

Tests assign groups through the factory: `PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator')`,
or `createUser(profile, new List<String>{ 'PW_Coordinator', 'PW_Demographics' })`, which takes group
or set names and recalculates each group (`Test.calculatePermissionSetGroup`) before assigning it.

To prove a change to how access is assembled gives every persona the same access, run
`npm run access:parity -- --base <ref>`. It compares each persona's effective access (a group's is
the union of its sets) at the ref with the working tree, and fails on any added or removed grant not
listed with its reason in `access-changes.yaml`. Grants on new fields and objects are reported
separately.

The contracts generator writes its own fragment, `score/permissions/contracts.yaml` (generated; do
not edit): each staff set a contract lists under `access` gets that contract's staff controller, and
the guest set gets every `PW_Guest*Resource` and `PW_RestSupport`. A set marked
`package: portal` in `permission-sets.yaml` (today `PW_Guest`) is written to
`force-app/portal/main/default/permissionsets/`, because it grants classes that ship in the portal
package.

## Global value sets

A picklist that several fields share (colors, visibility, hours status, language, worker type)
lives once in `value-sets.yaml` and each field names it with `valueSet: PW_Color` in place of
`values:`. A field's `default`, if it has one, must be the set's default. Contract enums linked to a
field (`picklists:` in `score/contracts`) are checked against the set's values.

## Setting keys and feature keys

Services, the Settings screen, and scenarios name a Portwood Setting by its **setting key**: the
field API name on `PW_Settings__mdt` without `PW_` and `__c`, in lower camel case.
`PW_Cancel_Cutoff_Hours__c` is `cancelCutoffHours`; `PW_Hours_Approval_Mode__c` is
`hoursApprovalMode`. `Setup.saveSettings` takes these keys (`SettingChange.settingKey`) and refuses
any other with `PW_Error_Set_Unknown_Setting`.

A **feature key** names one part of Portwood that can be switched off: the `PW_<Feature>_Enabled__c`
checkbox fields, without `PW_` and `_Enabled__c`, in lower camel case: `chapters`, `events`,
`screening`, `training`, `stipends`, `kiosk`, `leaderboard`, `waitlist`, `autoFill`. `FeatureToggle.featureKey` takes these
keys. An operation of a part that is off raises `PW_Error_Feature_Off`.

Rules that an organization may want to tune are settings with a sensible default and help text, never
constants in Apex: cancel and swap cutoffs, daily hours, waitlist and coverage behavior, reliability
tiers, quiz tries, link lifetimes, spam and rate limits, and how long records are kept.

## The test data factory

```apex
Contact teen = PW_TestDataFactory.contact().withAge(15).insertOne();
List<PW_Shift__c> shifts = PW_TestDataFactoryScheduling.shift().withCapacity(5).insertMany(200);
PW_Assignment__c booked = PW_TestDataFactoryScheduling.assignment()
    .withContact(teen.Id)
    .put('PW_Worker_Type__c', 'Staff')
    .insertOne();
List<Contact> people = PW_TestDataFactory.createContacts(5);
User lead = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Shift_Lead' });
```

Builders fill every required field, make any missing master or required parent, and save in system
mode, so a test can then run as any user. `withX(value)` methods exist for parents and the fields in
`factory.with`; `put('Field__c', value)` sets anything else. `buildOne()` and `buildMany(n)` return records without
saving. `insertRows(rows)` saves one record per map of field values. The entry class also has the
shortcuts the platform track uses: `createContacts`, `createAccounts`, `createPortalSessions`,
`createLoginChallenges`, `createRateLimitBuckets`, `createTriggerSetting`, and `createUser`.

The factory is `@IsTest`, so it cannot seed a real org. Demo and regression orgs are seeded from
`generated/sample-data-plan.json` instead.

## Naming rules

- Every custom object, field, event, metadata type, and permission set starts with `PW_`.
- Code Analyzer's ProtectSensitiveData rule flags any custom field whose API name contains, anywhere,
  ACCESS, AUTH, BASIC, BEARER, CERT, CODE, COOKIE, CRED, ENCRYPT, FALSE, HASH, HMAC, JWT, KEY, LOGIN,
  PASS, PRIVATE, PUBLIC, REFRESH, SALT, SECRET, SESSION_ID, SIGN, TOKEN, TRUE, and privacy words such
  as SSN or PASSPORT. The generator refuses those names. **Only the API name changes**: the label,
  help text, and every screen keep the familiar word.
- Names and text avoid the words the implicit-bias rule flags.
- Shift, Assignment, Time Entry, Role, and Eligibility stay worker-neutral. `PW_Worker_Type__c`
  (Volunteer, Staff) on Role, Assignment, and Time Entry, and `PW_Applies_To__c` on Eligibility
  Check, are the hooks for paid staff later.

## Renames

Every name that differs from the names used in planning, with the label it keeps.

| Planned name | API name | Label | Why |
| --- | --- | --- | --- |
| Waiver Signature object | `PW_Waiver_Acceptance__c` | Waiver Signature | SIGN (lookups to it would be flagged) |
| Waiver Signature: Signed By | `PW_Accepted_By__c` | Signed By | SIGN |
| Waiver Signature: Signed On | `PW_Accepted_On__c` | Signed On | SIGN |
| Waiver Signature: typed name (`PW_Signed_Name__c`) | `PW_Typed_Name__c` | Signed Name | SIGN |
| Waiver Signature: signature image | `PW_Ink_Image_File_Id__c` | Signature Image File ID | SIGN |
| Waiver Signature: text hash | `PW_Text_Digest__c` | Text Hash | HASH |
| Waiver Template: series code | `PW_Series__c` | Series Code | CODE |
| Waiver accepted event | `PW_Waiver_Accepted__e` | Waiver Signed | matches the object |
| Credential object | `PW_Qualification__c` | Credential | CRED |
| Credential and Requirement: certification name | `PW_Qualification_Name__c` | Credential Name | CERT |
| Credential type, requirement type | `PW_Qualification_Type__c`, `PW_Requirement_Type__c` | Type | CRED, CERT |
| Lookups to Assignment | `PW_Booking__c`, `PW_Offered_Booking__c` | Assignment, Offered Assignment | SIGN in "Assignment" |
| Shift and Registration check-in code | `PW_Check_In_Ref__c` | Check-In Code, QR Code | CODE |
| Location postal code | `PW_Zip__c` | Postal Code | CODE |
| Course passing score | `PW_Minimum_Score__c` | Passing Score | PASS |
| Milestone certificate email | `PW_Email_Award__c` | Email Certificate | CERT |
| Volunteer Milestone certificate file | `PW_Award_File_Id__c` | Certificate File ID | CERT |
| Intake Form public URL slug | `PW_Url_Slug__c` | Public URL Slug | PUBLIC |
| Message thread key | `PW_Thread_Ref__c` | Thread Key | KEY |
| Metric Snapshot key | `PW_Unique_Ref__c` | Snapshot Key | KEY |
| Kiosk device token | `PW_Device_Digest__c` | Device Token Digest | TOKEN |
| Kiosk PIN | `PW_Unlock_Digest__c` | Kiosk PIN Digest | CODE |
| Background check authorization date and form | `PW_Consent_Given_On__c`, `PW_Consent_Waiver__c` | Authorized On, Authorization Form | AUTH |
| Settings: max code tries | `PW_Max_Wrong_Tries__c` | Max Code Tries | CODE |
| Portal Session `PW_Session_Key_Digest__c` | `PW_Session_Digest__c` | Session Key Digest | KEY |
| Login Challenge `PW_Code_Digest__c` | `PW_Otp_Digest__c` | Code Digest | CODE |
| Rate Limit Bucket `PW_Key_Digest__c` | `PW_Bucket_Digest__c` | Key Digest | KEY |
| Trigger Setting `PW_Bypass_All__c` | `PW_Skip_All__c` | Bypass All Triggers | PASS |
| Trigger Setting `PW_Bypassed_Objects__c` (long text) | `PW_Skipped_Objects__c` (TextArea, 255) | Bypassed Objects | PASS; hierarchy settings cannot hold long text |
| `PW_Error_Log__e` | `PW_Error_Log_Event__e` | Portwood Error Log Event | clashed with `PW_Error_Log__c` |
| Dates a program is closed | `PW_Closed_Date__c` | Closed Date | the planned word trips the implicit-bias rule |
| Group Member role | `PW_Member_Type__c` | Member Type | avoids confusion with `PW_Role__c` |
| Form Question type and label | `PW_Answer_Type__c`, `PW_Question_Text__c` | Answer Type, Question | `Type` and `Label` read as reserved words in Apex and formulas |
| Equipment Checkout | `PW_Equipment_Loan__c` | Equipment Loan | plainer word |
| Import Record | `PW_Import_Row__c` | Import Row | plainer word |
| Eligibility Rule metadata | `PW_Eligibility_Check__mdt` | Eligibility Check | each record names an Apex check class |

## Decisions

- **Sharing**: Private by default. Reference data everyone reads (chapters, programs, locations,
  closed dates, skills, tags, intake forms, waiver templates, requirements, screening plans, courses,
  milestones, badges, equipment, impact metrics, metric snapshots, stipend rules) is Public Read Only.
  Master-detail children are Controlled by Parent. External sharing is Private.
- **Chapter sharing**: staff change records in their own chapter, and chapter coordinators see only
  their own chapter's programs, shifts, and volunteers, through sharing, never through field rules.
  Programs are Private (their roles, shifts, events, assignments, and registrations are Controlled by
  Parent, so they follow), and so are Time Entries, Applications, Placements, and Team Day Requests.
  Each of these objects declares two Apex sharing reasons: `PW_Chapter_Member__c` ("Chapter Member")
  and `PW_All_Staff__c` ("All Staff").
  - Every chapter has one public group (`PW_Chapter__c.PW_Sharing_Group_Id__c`). Its members are the
    chapter's Chapter Coordinator and its staff, listed in Chapter Staff (`PW_Chapter_Staff__c`: one
    record per chapter and user). `Chapters.shareChapterRecords` shares each record whose Chapter
    field names the chapter with that group (Read/Edit, reason `PW_Chapter_Member__c`) and removes the
    share when the record leaves the chapter.
  - Records with no chapter, and every record while Chapters is off, are shared Read/Edit with the
    packaged public group `PW_All_Staff` (reason `PW_All_Staff__c`). Its members are the users who
    hold a staff permission set group (admin, coordinator, shift lead, event staff, safety officer),
    never Chapter Coordinators.
  - `Chapters.recalculateSharing` keeps both kinds of group in step, and the nightly
    `PW_ChapterSharingJob` repairs any drift.
  - A share gives Read/Edit on the record and what it controls; each persona's object access still
    decides what they can do, so a shift lead stays read-only on Program and Role. A share never gives
    more than that access: shift leads have no access to Placements and event staff none to Team Day
    Requests (A42), so neither share shows them these rows, not even a Placement whose Staff
    Supervisor they are (there is no own row). Every other staff persona that can read one of these
    Private objects already has View All on it, which Chapter Coordinators do not have
    (`tools/generators/model/staff-reach.test.ts` checks this, and `PW_StaffReachTest` proves it in an
    org); admins change everything through Modify All.
  - Role Requirement's Requirement field uses read-only master sharing (`sharing: Read`), so anyone
    who can read a Public Read Only requirement and edit the role can link them; the requirement
    itself stays editable only by its owner and admins. Chapter Staff's Chapter field does the same,
    so coordinators add staff to any chapter they can see.
- **Contact and sharing (A15)**: Contact is a standard object, so it has no custom sharing reasons and
  its org-wide default belongs to the org. Salesforce makes a Contact with no Account private: only its
  owner and users with View All on Contact (or View All Data) see it. A15 checked this in a scratch org:
  with Contact sharing Private, a Manual ContactShare on such a Contact is saved but gives no access, to a
  user or a group; with Contact sharing Controlled by Parent, ContactShare and
  `AccountShare.ContactAccessLevel` cannot be written, and Contact access follows `AccountAccessLevel`.
  So every volunteer gets an Account (`People.assignHouseholds`: one household Account per person, never
  one shared Account; Person Account orgs get business household Accounts too, and NPSP household orgs
  are skipped), and
  `Chapters.shareChapterRecords` shares each volunteer with `PW_All_Staff` and with their chapter's
  group: a Manual ContactShare (Read/Edit), or under Controlled by Parent a Manual AccountShare on their
  household Account. Portwood never grants View All on Contact in its own sets: it would open every
  Contact in the org, not only volunteers. The optional `PW_Contact_View_All` set does, for an admin who
  assigns it knowingly.
- **Demographics**: the self-reported demographic fields on Contact are in the `demographics` field
  group, so only `PW_Demographics` (assigned on top of another Portwood set) can see them.
- **History on Contact**: a package cannot turn on history for Contact, so no Contact field tracks
  history in metadata. Admins can turn it on after install for Volunteer Status, Guardian, Chapter,
  and Is Lead.
- **Platform events, eligibility checks, and the job catalog** are first drafts for the tracks that
  build them; they change through this score.
