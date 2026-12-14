# Sample data

`tools/sample-data` fills a scratch org or sandbox with realistic, plainly fake Portwood Workforce
data: chapters, programs, roles, shifts, volunteers with households and groups, applications,
waivers, events, hours, and milestones. Demo orgs, regression runs, and integration tests all start
from it. `PW_TestDataFactory` is `@IsTest`, so it can only make records inside Apex tests; this tool
is how a real org gets data.

It reads the plan the model generator writes (`score/model/generated/sample-data-plan.json`), so a
new object or field in the score shows up in the sample data with no change here.

## Quick start

You need the Salesforce CLI, Node 22.18 or later, an org with `force-app/core` deployed, and the
`PW_Admin` permission set group assigned to the user you load as. Assign the `PW_Demographics`
permission set as well if you want the demographic fields filled in.

```sh
npm run seed -- --target-org my-scratch                       # demo size
npm run seed -- --target-org my-scratch --size regression     # small and fast, for test runs
npm run seed:reset -- --target-org my-scratch                 # remove what the tool made, then load again
```

Without the root scripts, run the file directly: `node tools/sample-data/index.ts --target-org my-scratch`.

| Option                     | What it does                                                                                  |
| -------------------------- | --------------------------------------------------------------------------------------------- |
| `-o, --target-org <alias>` | The org to load. Scratch orgs and sandboxes only, unless you add `--allow-any-org`.           |
| `--size <size>`            | `demo` (default), `regression`, or `volume`.                                                  |
| `--seed <text>`            | Same seed, same data. Default `portwood`. A new seed gives new names, dates, and links.       |
| `--reset`                  | Remove every record this tool made in the org, then load fresh. Works without the manifest.   |
| `--remove`                 | Remove every record this tool made in the org, and load nothing. Works without the manifest.  |
| `--generate-only`          | Write the tree-import files and a plan, and load nothing. No org needed.                      |
| `--out <folder>`           | Where files go. Default: a new folder under `portwood-sample-data` in the system temp folder. |
| `--today <YYYY-MM-DD>`     | The day dates count from. Default: today.                                                     |
| `--time-zone <zone>`       | Time zone for shift and event hours. Default: the loading user's.                             |
| `--concurrency <n>`        | Requests at a time (default 6, up to 20).                                                     |
| `--no-verify`              | Skip the check after loading.                                                                 |
| `--plan <file>`            | Another sample-data plan.                                                                     |

A second load into an org that already has this tool's data stops and asks for `--reset` (exit code
2), so you never get two copies. The tool asks the org, not only its manifest, so this holds even on
another machine.

## Sizes

| Size         | Records | Use                                                                                                                                                                                                                                                            | Load time (measured)                                          |
| ------------ | ------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| `demo`       | 5,097   | A small nonprofit: 3 chapters, 6 programs, 10 roles, 8 shift patterns, 150 shifts over about 3 months, 150 volunteers (each in a household account, 9 of them families; 12 groups), 90 applications in every status, 110 waivers, 6 events with 240 registrations, hours, badges, and milestones | about 30 s to load, 16 s to check                             |
| `regression` | 1,114   | Every object, a few of each, for regression runs                                                                                                                                                                                                               | about 25 s to load, 16 s to check                             |
| `volume`     | 79,555  | Activity objects scaled up about 17 times, for volume tests; about 160 MB of the 200 MB scratch org data limit                                                                                                                                                 | about 2 minutes to load, 13 s to check, 4.5 minutes to remove |

The plan's counts are the demo size (with 150 contacts and 6 programs). Regression keeps a fifth of
each activity object and up to three of each reference object. Volume keeps reference objects (fewer
than 20 records) as they are and scales the rest to about 80,000 records in all. Objects the plan
marks `fixedCount` (the 32 intake form questions) keep the plan's count at every size. A join object
whose pair may not repeat (`unique`) is capped at the pairs there are; the run prints a note when that
happens (at volume, role requirements and role skills).

## What the data looks like

Each field follows its sample rule in the plan (a picklist pick with weights, a date range, a parent
record, and so on). The plan's rules that look past one field work like this:

| Rule or flag            | What the tool does                                                                                                                                                                                                                                                                                       |
| ----------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `sampleKey`             | Sets `PW_Seed_Ref__c` on every record it makes, story-made household accounts included: `sd-`, 12 hex digits from the seed and object, and the record's number (`sd-37c7cac9a32b-12`). The same seed gives the same keys; another seed gives others. The loader upserts on it and removes by it. |
| `household`             | Puts about `share` of the people in household accounts of `size` people. The account is named from `accountName` (`{LastName} Household`, never twice) and gets `accountFlag`; the first member manages it (`managerFlag`), the second is a partner half the time, the rest are minors. With `solo: true`, everyone else gets a household account of their own, named from their own name (two Lee Households are fine) and managed by them, as Portwood does for every volunteer with no Account (A15). Every other account has `accountFlag` off, and nobody else has `managerFlag` on. |
| `guardian`              | Only a minor (younger than `minorBelow` by `birthdate`) has one: the household manager for a household minor, else an adult made earlier. A minor made before any adult is made an adult instead.                                                                                            |
| `byAge`                 | Follows the `minor` rule when the Contact in the `contact` field is a minor, else the `adult` rule (a waiver is accepted by the Guardian or Self; a group member is a Minor, or a Leader or Member).                                                                                            |
| `copy`                  | Takes `field` from the record the `from` lookup points at (a minor's waiver names the minor's guardian).                                                                                                                                                                                                 |
| object `unique`         | The listed lookups never repeat together (one Volunteer Skill per person and skill). When the rules pick a pair already used, the tool moves to the next free pair.                                                                                                                                      |
| object `fixedCount`     | The count is the same at every size.                                                                                                                                                                                                                                                                     |
| field `unique`          | Values never repeat: the rule is tried again, then a number is added.                                                                                                                                                                                                                                   |
| field `writable: false` | Never written, whatever the rule says: no Portwood permission set can edit the field, so Portwood code fills it.                                                                                                                                                                                         |

On top of the rules the tool:

- makes the first records of each object take every picklist value in turn, so every status shows up
  (applications in every status, every waiver status, and so on);
- has the first waiver be a minor's, accepted by their guardian, and types the name of whoever
  accepted;
- gives every person a different full name, so the org's duplicate rules have nothing to flag (at
  volume size, when every first name is taken with a last name, the last name gets a second part);
- puts each household in one town;
- gives every Corporate Partner account 3 to 5 adult employees, taken from people who live alone (not
  in a family household): their Account becomes the partner, their own household of one goes away,
  and the partner's Partner Contact is one of them. An account that cannot get 3 is not a partner
  (the run says so);
- gives every Company Team group a partner Account, and has it led by, and made of, that partner's
  employees;
- gives every group an adult Leader (a minor picked as Leader hands it to their guardian) and a Group
  Member row for them with Member Type Leader; no other member of a group is a Leader, as saveGroup
  does;
- keeps statuses in line with dates: past shifts are Completed or Cancelled, assignments on past
  shifts are Completed, No Show, Checked In, or Cancelled (with hours only when Completed), future
  ones are Requested, Confirmed, Waitlisted, or Cancelled, and event registrations follow the same
  rule.

All of it is plainly fake: names come from a built-in list, emails end in `@example.org`, phone
numbers are in the 555-0100 to 555-0199 range set aside for fiction, towns and streets are made up
("Maple Hollow", "123 Sample St"), postal codes are below 00501 (not in use), and IP addresses are
from the documentation ranges. Nothing is fetched from anywhere.

Fields the plan marks `derived` or `writable: false` (rollups, scores, giving totals, digests only
Apex writes) are left empty; Portwood jobs fill them. Any other field the loading user cannot set is
left out and listed at the start of the run. Sample digests (waiver text) are 64 hex digits that start
with `5a3b1eda7a5eed00`, so the tool can find them again; they match no real key.

Portal sessions, login challenges, and rate limit buckets get no sample records. Only Portwood Apex
makes them: no permission set can create them, and their digests are Apex-only (red team RT-04), so a
seeded one could never work. The Apex test fixtures still make them.

## How it loads

1. **Look for earlier data.** The tool asks the org for records it made (see Removing the data). If
   there are any, a plain load stops and asks for `--reset`.
2. **Generate.** The records are built in memory from the plan, the size, the seed, the day, and the
   time zone. Links between records are reference Ids (`ContactRef12`) at this point. The same seed,
   size, `--today`, and time zone always give the same files.
3. **Write files.** One sObject Tree file per group of records and a `plan.json`, in the output
   folder. The plan works with `sf data import tree --plan plan.json` on its own, except that fields
   that take the loading user (owners, reviewers) are filled only when the tool knows the user.
4. **Check the org.** The tool describes every object as the loading user (25 objects a request) and
   stops before loading anything if an object is missing, a required field would be empty, or the user
   cannot set `PW_Seed_Ref__c` (assign `PW_Admin`). Values
   the org would refuse (a field the user cannot set, a picklist value the org does not have) are
   left out and listed.
5. **Turn Portwood triggers off.** It sets `PW_Trigger_Setting__c.PW_Skip_All__c` for the loading
   user, and puts the setting back the way it was when the load ends, even if the load fails. If the
   run is killed, the next run puts it back.
6. **Load.** Each request sends up to 200 records of one object to the sObject Collections API
   through `sf api request rest`: an upsert on `PW_Seed_Ref__c` for the objects that have it (so a
   request retried after a dropped connection updates what it already made instead of making it
   twice), and an insert for any object that does not (none in today's plan). A request is
   all-or-nothing. Requests run in parallel as soon as every
   record they point at has an Id; parents always go first, and records that point at their own
   object (a minor and their guardian) go in waves. The request carries
   `Sforce-Duplicate-Rule-Header: allowSave=true`, so a duplicate rule set to Alert lets the record
   save, as it would in the app; a rule set to Block still blocks.

   Background Checks and Expense Claims are the exception (SET-017). Their guard triggers
   (`PW_BackgroundCheckGuard`, `PW_ExpenseClaimGuard`) refuse any status but the first from outside
   Portwood code, and no trigger setting turns them off. So their requests go, in the same body, to
   `POST /services/apexrest/portwood/seed/guarded?keyField=PW_Seed_Ref__c`: the scratch-only Apex class
   `PW_SeedGuardedRecords` in `force-app/scratch-only` (a package directory with no package, so it is
   never packaged). It turns `PW_ProviderSlotsGuard` on around the save, upserts in system mode, and
   answers in the sObject Collections shape. It answers 403 to a user without Modify All Data and 400
   for any other object. When the data has such records and the class is not in the org, the seed
   stops before it loads anything and says to deploy `force-app/scratch-only`. (The packaged Apex
   loader, SET-016, turns the guard on itself.)
7. **Record what was made.** After every request the new record Ids go into a manifest.
8. **Late links.** A corporate partner's Partner Contact works there, so the Account and the Contact
   point at each other. The partner goes in first without it, and one sObject Collections update per
   200 fills it in once the people are in. (The tree files from `--generate-only` leave it out.)
9. **Add up hours.** The Contact hours roll-up (`Hours.recalculateTotals`, through
   `PW_HoursServices.entry()`) runs over the loaded people, 200 a run of anonymous Apex, and then the
   group roll-up (`Groups.recalculateGroupHours`, GRP-012) over the loaded groups, so people and groups
   show Hours This Year without waiting for the nightly jobs. A roll-up whose class
   (`PW_HoursEntryService`, `PW_GroupsRollupService`) is not in the org yet is reported and skipped;
   the load still finishes.
10. **Verify.** Every object is queried back: each record must be in the org with the sample key the
   generator gave it, and each lookup must hold the Id of the record the generator meant. The run
   prints a table of expected and found records, links, and keys, and exits 1 on any difference.

## Removing the data

`--reset` and `--remove` find the tool's records by asking the org, so they work on any machine and
after the manifest is lost. Each object is found by the first of these it has:

1. its sample key: `WHERE PW_Seed_Ref__c != null`. The field is admin-only and blank on real records,
   so every record with it is the tool's (74 objects);
2. a digest field the tool always fills, starting with the sample digest mark (no object in today's
   plan needs this);
3. a required lookup to an object with a sample key (`WHERE PW_Contact__r.PW_Seed_Ref__c != null`);
4. otherwise only the manifest (no object in today's plan).

The queries go 25 to a request (REST composite batch) and read every page. The manifest's Ids are
added to what the org returns, and the tool stops if it could not look in some object. Then it
deletes, children before parents, 200 Ids a request (REST sObject Collections delete through
`sf api request rest`), with Portwood triggers off. People go before their household accounts,
because deleting an account deletes its contacts. After deleting, the tool asks the org again and
fails unless nothing with a sample key is left.

One thing to know: Salesforce deletes a master-detail child with its parent, so a record someone added
under a sample record (an assignment on a sample shift, say) goes when that sample record goes, and a
lookup to a sample record is cleared. Records already gone (deleted by hand, or with a parent) count
as removed. Contacts and accounts go one request at a time, because parallel deletes of them lock the
same rows; a request that hits a row lock is retried, and anything left gets a final pass one request
at a time. Records that cannot be deleted are listed, so you can fix the cause and run `--remove`
again.

The manifest lives in `~/.portwood/sample-data/manifests/<org Id>.json` (set `PW_SAMPLE_DATA_HOME`
to move it). It is saved after every request and remembers the trigger setting the tool changed, so
a run that stops halfway can put it back. Losing it costs nothing: the sample key finds the records.

## Exit codes

`0` loaded (or removed) and checked; `1` the load, removal, or check failed; `2` the options were wrong
or the org already has this tool's data.

## Measured times

Scratch org (Enterprise, from `config/project-scratch-def.json`), `force-app/core` objects and
permission set groups deployed, loading as the admin with `PW_Admin` and `PW_Demographics`.

| Run                              | Records | Generate    | Load                        | Check | Remove        |
| -------------------------------- | ------- | ----------- | --------------------------- | ----- | ------------- |
| `--size demo`                    | 5,043   | 0.1 s       | 30 to 34 s (93 requests)    | 16 s  | 47 to 55 s    |
| `--size regression`              | 1,096   | under 0.1 s | 25 to 28 s (83 requests)    | 16 s  | 37 s          |
| `--size volume --concurrency 10` | 79,916  | 0.7 s       | 110 to 118 s (464 requests) | 13 s  | about 4.5 min |

Finding the tool's records in the org takes about 8 s at regression size (four batch requests). The
demo and volume rows were measured before loads moved to sObject Collections upserts.
