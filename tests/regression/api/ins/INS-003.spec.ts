// Regression script for INS-003 (API, through the Apex REST resources): Insights service: snapshots.
// Skeleton written by tools/generators/regression from the @card:INS-003 scenarios in
// score/acceptance/ins.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('INS-003 Insights service: snapshots', () => {
    test.fixme(
        'Nightly, write Metric Snapshot rows (date, metric, program, chapter, value) for one day @card:INS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-003 @api @op:Insights.takeSnapshots @system
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a Chapter "North"
            // And Program "Food Bank" has Chapter "North"
            // And 3 volunteers each with an Assignment with Status "Completed" and Hours 2 on a Shift in Program "Food Bank" yesterday
            // When the system calls Insights.takeSnapshots with snapshotDate yesterday
            // Then the call returns a SnapshotResult with snapshotDate yesterday and rowsWritten above 0
            // And a Metric Snapshot (PW_Metric_Snapshot__c) is saved with:
            //   | field                             | value       |
            //   | Metric (PW_Metric__c)             | Hours       |
            //   | Period (PW_Period_Type__c)        | Day         |
            //   | Period Start (PW_Period_Start__c) | yesterday   |
            //   | Program (PW_Program__c)           | Food Bank   |
            //   | Chapter (PW_Chapter__c)           | North       |
            //   | Value (PW_Value__c)               | 6           |
            // And every Metric Snapshot written has a Snapshot Key (PW_Unique_Ref__c) made of the date, metric, program, and chapter
        }
    );

    test.fixme(
        "Taking the same day's snapshots twice does not double count @card:INS-003",
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-003 @api @op:Insights.takeSnapshots @system
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And the system already called Insights.takeSnapshots with snapshotDate yesterday
            // When the system calls Insights.takeSnapshots with snapshotDate yesterday again
            // Then there is still exactly one Metric Snapshot per Snapshot Key for yesterday
        }
    );

    test.fixme(
        'Rebuild snapshots for a past range, after an import or a merge @card:INS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-003 @api @op:Insights.rebuildSnapshots
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And Metric Snapshots "Hours" for Program "Food Bank" for each day of last week with Value 0
            // And 5 Time Entries with Status "Approved" and Hours 4 in Program "Food Bank" dated last Tuesday were imported afterward
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // When "Andy Admin" calls Insights.rebuildSnapshots with a range from last Monday to last Sunday
            // Then the call returns 7
            // And after the queued work finishes, the "Hours" Metric Snapshot for Program "Food Bank" last Tuesday has Value 20
        }
    );

    test.fixme(
        'Rebuild snapshots is refused for a range longer than five years @card:INS-003',
        { tag: '@api' },
        async () => {
            // Tags: @card:INS-003 @api @op:Insights.rebuildSnapshots @negative
            // Given the default Portwood Settings
            // And the Portwood Settings Small Group Size is 10
            // And a Program "Food Bank" with Status "Active"
            // And a Role "Sorter" in Program "Food Bank"
            // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
            // And a staff user "Andy Admin" with the "Portwood Admin" permission set group
            // When "Andy Admin" calls Insights.rebuildSnapshots with a range from 6 years ago to today
            // Then the call is refused with "PW_Error_Ins_Range_Too_Long"
            // And no Metric Snapshot changes
        }
    );

    test.fixme('Only an admin can rebuild snapshots @card:INS-003', { tag: '@api' }, async () => {
        // Tags: @card:INS-003 @api @op:Insights.rebuildSnapshots @negative @security
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // When "Casey Coordinator" calls Insights.rebuildSnapshots for last week
        // Then the call is refused with "PW_Error_Not_Authorized"
        // And no snapshot job is queued
    });

    test.fixme('Rebuild snapshots runs in user mode @card:INS-003', { tag: '@api' }, async () => {
        // Tags: @card:INS-003 @api @op:Insights.rebuildSnapshots @negative @security
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And a staff user "Una Unlisted" with no Portwood permission set
        // When "Una Unlisted" calls Insights.rebuildSnapshots for last week
        // Then the call is refused
        // And no Metric Snapshot changes
    });

    test.fixme('The nightly snapshot job handles 200 records in one batch @card:INS-003', { tag: '@api' }, async () => {
        // Tags: @card:INS-003 @api @op:Insights.takeSnapshots @system @bulk
        // Given the default Portwood Settings
        // And the Portwood Settings Small Group Size is 10
        // And a Program "Food Bank" with Status "Active"
        // And a Role "Sorter" in Program "Food Bank"
        // And a staff user "Casey Coordinator" with the "Portwood Coordinator" permission set group
        // And 200 Assignments with Status "Completed" yesterday across 10 Programs
        // When PW_MetricSnapshotJob runs one batch of 200 for yesterday
        // Then the batch uses at most 12 SOQL queries, 2 DML statements, 9000 ms of CPU, and 45000 rows
        // And the "Shifts Filled" Metric Snapshots for yesterday add up across the 10 Programs to the filled shifts in the data
    });
});
