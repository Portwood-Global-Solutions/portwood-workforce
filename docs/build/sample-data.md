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
| `--reset`                  | Remove every record this tool made in the org, then load fresh.                               |
| `--remove`                 | Remove every record this tool made in the org, and load nothing.                              |
| `--generate-only`          | Write the tree-import files and a plan, and load nothing. No org needed.                      |
| `--out <folder>`           | Where files go. Default: a new folder under `portwood-sample-data` in the system temp folder. |
| `--today <YYYY-MM-DD>`     | The day dates count from. Default: today.                                                     |
| `--time-zone <zone>`       | Time zone for shift and event hours. Default: the loading user's.                             |
| `--concurrency <n>`        | Requests at a time (default 6, up to 20).                                                     |
| `--no-verify`              | Skip the check after loading.                                                                 |
| `--plan <file>`            | Another sample-data plan.                                                                     |

A second load into an org that already has this tool's data stops and asks for `--reset`, so you
never get two copies.

## Sizes

| Size         | Records | Use                                                                                                                                                                                                                                                            | Load time (measured)                                          |
| ------------ | ------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------- |
| `demo`       | 5,043   | A small nonprofit: 3 chapters, 6 programs, 10 roles, 8 shift patterns, 150 shifts over about 3 months, 150 volunteers (15 households, 12 groups), 90 applications in every status, 110 waivers, 6 events with 240 registrations, hours, badges, and milestones | about 30 s to load, 16 s to check                             |
| `regression` | 1,073   | Every object, a few of each, for regression runs                                                                                                                                                                                                               | about 25 s to load, 16 s to check                             |
| `volume`     | 79,916  | Activity objects scaled up about 17 times, for volume tests; about 160 MB of the 200 MB scratch org data limit                                                                                                                                                 | about 2 minutes to load, 13 s to check, 4.5 minutes to remove |

The plan's counts are the demo size (with 150 contacts and 6 programs). Regression keeps a fifth of
each activity object and up to three of each reference object. Volume keeps reference objects (fewer
than 20 records) as they are and scales the rest to about 80,000 records in all.

## What the data looks like

Each field follows its sample rule in the plan (a picklist pick with weights, a date range, a parent
record, and so on). On top of that the tool:

- makes the first records of each object take every picklist value in turn, so every status shows up
  (applications in every status, every waiver status, and so on);
- puts about one volunteer in ten in a household account (`<Last name> Household`, Portwood Household
  checked): an adult who manages the household, sometimes a partner, and minors whose guardian is the
  household manager;
- gives every minor a guardian, and has the guardian sign the minor's waivers (the first waiver is
  always a minor's, signed by a guardian);
- gives every person a different full name, so the org's duplicate rules have nothing to flag;
- keeps statuses in line with dates: past shifts are Completed or Cancelled, assignments on past
  shifts are Completed, No Show, Checked In, or Cancelled (with hours only when Completed), future
  ones are Requested, Confirmed, Waitlisted, or Cancelled, and event registrations follow the same
  rule.

All of it is plainly fake: names come from a built-in list, emails end in `@example.org`, phone
numbers are in the 555-0100 to 555-0199 range set aside for fiction, towns and streets are made up
("Maple Hollow", "123 Sample St"), postal codes are below 00501 (not in use), and IP addresses are
from the documentation ranges. Nothing is fetched from anywhere.

Fields the plan marks `derived` (rollups, scores, giving totals) are left empty; Portwood jobs fill
them. Fields the loading user cannot set (system-managed fields, and digest fields only Apex can
write) are left out and listed at the start of the run.

## How it loads

1. **Generate.** The records are built in memory from the plan, the size, the seed, the day, and the
   time zone. Links between records are reference Ids (`ContactRef12`) at this point.
2. **Write files.** One sObject Tree file per group of records and a `plan.json`, in the output
   folder. The plan works with `sf data import tree --plan plan.json` on its own, except that fields
   that take the loading user (owners, reviewers) are filled only when the tool knows the user.
3. **Check the org.** The tool describes every object as the loading user (25 objects a request) and
   stops before loading anything if an object is missing or a required field would be empty. Values
   the org would refuse (a field the user cannot set, a picklist value the org does not have) are
   left out and listed.
4. **Turn Portwood triggers off.** It sets `PW_Trigger_Setting__c.PW_Skip_All__c` for the loading
   user, and puts the setting back the way it was when the load ends, even if the load fails. If the
   run is killed, the next run puts it back.
5. **Load.** Each request sends up to 200 records of one object to the sObject Tree API through
   `sf api request rest`. A request is all-or-nothing. Requests run in parallel as soon as every
   record they point at has an Id; parents always go first, and records that point at their own
   object (a minor and their guardian) go in waves. The request carries
   `Sforce-Duplicate-Rule-Header: allowSave=true`, so a duplicate rule set to Alert lets the record
   save, as it would in the app; a rule set to Block still blocks.
6. **Record what was made.** After every request the new record Ids go into a manifest.
7. **Verify.** Every object is queried back: each record must be in the org, and each lookup must hold
   the Id of the record the generator meant. The run prints a table of expected and found records and
   links, and exits 1 on any difference.

## Removing the data

`--reset` and `--remove` delete exactly the record Ids in the manifest, children before parents, 200
Ids a request (REST sObject Collections delete through `sf api request rest`), with Portwood
triggers off. Records anyone else made are never sent for deletion. One thing to know: Salesforce
deletes a master-detail child with its parent, so a record someone added under a sample record (an
assignment on a sample shift, say) goes when that sample record goes, and a lookup to a sample record
is cleared. Records already gone (deleted by hand, or with a parent) count as removed. Contacts and
accounts go one request at a time, because parallel deletes of them lock the same rows; a request that
hits a row lock is retried, and anything left gets a final pass one request at a time. Ids that
cannot be deleted stay in the manifest and are listed, so you can fix the cause and run `--remove` again.

The manifest lives in `~/.portwood/sample-data/manifests/<org Id>.json` (set `PW_SAMPLE_DATA_HOME`
to move it). It is saved after every request, so a run that stops halfway can still be removed. If you
lose the manifest, the tool can no longer find its records; delete the scratch org instead.

## Exit codes

`0` loaded (or removed) and checked; `1` the load, removal, or check failed; `2` the options were wrong
or the org already has this tool's data.

## Measured times

Scratch org (Enterprise, from `config/project-scratch-def.json`), `force-app/core` objects and
permission set groups deployed, loading as the admin with `PW_Admin` and `PW_Demographics`.

| Run                              | Records | Generate    | Load                        | Check | Remove        |
| -------------------------------- | ------- | ----------- | --------------------------- | ----- | ------------- |
| `--size demo`                    | 5,043   | 0.1 s       | 30 to 34 s (93 requests)    | 16 s  | 47 to 55 s    |
| `--size regression`              | 1,073   | under 0.1 s | 25 s (82 requests)          | 16 s  |               |
| `--size volume --concurrency 10` | 79,916  | 0.7 s       | 110 to 118 s (464 requests) | 13 s  | about 4.5 min |
