# The job catalog and scheduled jobs

Portwood's nightly and hourly work runs as scheduled Apex. This page says how a job joins the catalog, and the rule (A50) that keeps a scheduled job from blocking a deploy or a package upgrade.

## How the catalog finds a job

`PW_JobCatalog` (`force-app/core/main/default/classes`) needs no list (A21). It finds every `PW_*Job` class that implements the job interface, and each job gives its own schedule as a cron expression. The setup assistant lists the catalog, and an admin schedules or stops a job there. A scheduled job is named `Portwood: <class name>`, so Portwood's jobs are easy to find in Setup.

## Why a scheduled class must name no other Portwood code

Salesforce refuses to deploy a class while a scheduled job depends on it at compile time, directly or through other classes: "This schedulable class has jobs pending or in progress". In pwv-preview, a scheduled `PW_ChapterSharingJob` stopped a deploy of `PW_IdentitySystem`, which it reaches only through the sharing service. In a customer org, the same block would stop every Portwood upgrade for as long as any Portwood job is scheduled, and the nightly jobs are always scheduled.

A dynamic reference (`Type.forName`) does not count. Only the class that is scheduled, and the classes it names, are held.

## The rule

1. **One Schedulable class, `PW_ScheduledWork`.** The catalog schedules `new PW_ScheduledWork('<job class name>')`. The class name is the only state of the scheduled instance.
2. **`execute()` starts the job by name.** It finds the job with `Type.forName`. If the job is a `PW_ScheduledJob`, it calls `start()`.
3. **A missing job stops itself.** If the name no longer resolves to a `PW_ScheduledJob` (the class was renamed or removed in an upgrade), `execute()` aborts its own CronTrigger and throws an exception that names the class. The job fails once and never runs again.
4. **`PW_ScheduledJob` is the interface every catalog job implements**: `cronExpression()` and `start()`.
5. **These two classes name nothing else.** `PW_ScheduledWork` names no Portwood class, object, field, or label except `PW_ScheduledJob`. `PW_ScheduledJob` names none at all. They are the only Portwood code a scheduled job holds.
6. **They never change after the first release.** An upgrade that changes either one fails in every org that has a Portwood job scheduled. A new need gets a new interface, not a changed one. Before the first release, a change to either one follows [Changing the runner](#changing-the-runner).
7. **A `PW_*Job` is not Schedulable.** Its `start()` batches it (`Database.executeBatch(this, size)`), enqueues it (`System.enqueueJob`), or does the work, whichever the job needs. The job can then change in any upgrade. Only a batch or queueable that is running at that moment holds it, and only for that run.
8. **Only `PW_JobCatalog` schedules anything.** No other code calls `System.schedule`, apart from tests.
9. **Tests use their own job names.** A test schedules under the catalog's test prefix (PLT-020). It never stops a job it did not schedule, and it never asserts how many jobs the org already had.

`npm run scan` holds the rule (PLT-022). It fails when any of these is true:

- a class that is not a test implements Schedulable, other than `PW_ScheduledWork`;
- `PW_ScheduledWork` or `PW_ScheduledJob` names any other `PW_` identifier;
- code outside `PW_JobCatalog` and tests calls `System.schedule`.

## Changing the runner

PLT-021 proved that Salesforce will not deploy `PW_ScheduledWork` or `PW_ScheduledJob` while any job is scheduled through `PW_ScheduledWork` (A54). So a change to either class, before the first release, goes in three steps in every org that has a Portwood job scheduled, such as pwv-preview or a scratch org kept with `--keep`:

1. Note which catalog jobs are scheduled (`PW_JobCatalog.entries()` gives each one's CronTrigger), then stop them all with `PW_JobCatalog.unscheduleAll()` in anonymous Apex.
2. Deploy.
3. Schedule each of those jobs again with `PW_JobCatalog.schedule('<class name>')`, one call per job.

A fresh scratch org has nothing scheduled, so `npm run ci:local` needs none of this. CON-005's change to `PW_ScheduledWork` is the last one planned, and its merge note gives the conductor these steps for pwv-preview. After the first release, neither class changes (rule 6): an upgrade cannot run these steps for the admin.

## Moving the jobs over

PLT-021 builds `PW_ScheduledWork` and `PW_ScheduledJob` and converts `PW_IdentityCleanupJob` as the worked example. It also makes the catalog schedule every job through `PW_ScheduledWork`.

A job that each area's catch-up has not yet converted still implements Schedulable and the old `PW_JobCatalog.ScheduledJob`. Until then, `PW_ScheduledWork` runs it by calling its `execute()`, without naming it. So once PLT-021 merges, a job scheduled through the catalog holds only `PW_ScheduledWork` and `PW_ScheduledJob`.

A job that was scheduled before PLT-021 must be stopped and scheduled again through the catalog.

Each area's catch-up converts the jobs of the cards it covers:

| Catch-up | Jobs |
| --- | --- |
| CHP-006 | `PW_ChapterSharingJob` |
| DRQ-005 | `PW_RetentionPurgeJob` |
| EVT-008 | `PW_EventHoldJob` |
| GRP-010 | `PW_GroupHoursRollupJob` |
| HRS-013 | `PW_HoursRollupJob` |
| INC-007 | `PW_SurveyInviteJob` |
| INS-007 | `PW_MetricSnapshotJob` |
| MSG-008 | `PW_HeldSendJob`, `PW_ReminderJob` |
| PLC-005 | `PW_PlacementReminderJob` |
| PPL-002 | `PW_HouseholdJob` |
| PRV-010 | `PW_ProviderRequestJob` |
| REC-005 | `PW_RecognitionJob` |
| RET-006 | `PW_DonorFlagJob`, `PW_LifecycleJob`, `PW_RetentionScoringJob` |
| SHF-008 | `PW_ShiftGenerationJob` |
| SWP-005 | `PW_AutoFillJob`, `PW_CoverageWaveJob`, `PW_SwapExpiryJob` |
| TRN-006 | `PW_CredentialExpiryJob` |
| WVR-007 | `PW_WaiverExpiryJob` |

To convert a job:

1. It implements `PW_ScheduledJob` and no longer implements Schedulable or `PW_JobCatalog.ScheduledJob`.
2. Its old `execute(SchedulableContext)` becomes `start()`.
3. Its tests schedule it through the catalog or `PW_ScheduledWork`, never as a Schedulable.
4. The scan stops listing it as not yet converted.

A job built after A50 (PPL-004's `PW_HouseholdCleanupJob`, for one) is built this way from the start.

The scan allows the jobs in the table only through a fixed list in `tools/code-analyzer/lib.ts`, and nothing is ever added to that list. CON-005 deletes the list, the old interface, and `PW_ScheduledWork`'s path for unconverted jobs once every catch-up is done.
