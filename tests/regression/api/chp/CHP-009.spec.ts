// Regression script for CHP-009 (API, through the Apex REST resources): Chapters service: share Impact Metrics with staff.
// Skeleton written by tools/generators/regression from the @card:CHP-009 scenarios in
// score/acceptance/chp.feature. Each test.fixme is a scenario that is not built yet;
// the card's builder turns each one into a real test and keeps its title. The generator never
// rewrites this file once it exists (tests/regression/README.md).

import { test } from '../../lib/fixtures.ts';

test.describe('CHP-009 Chapters service: share Impact Metrics with staff', () => {
    test.fixme(
        'Any coordinator can log entries on a metric another coordinator made @card:CHP-009',
        { tag: '@api' },
        async () => {
            // Tags: @card:CHP-009 @api @op:Chapters.shareChapterRecords @system
            // Given Chapters is off, and coordinators "Kim Diaz" and "Lee Park", both in PW_All_Staff
            // And "Kim Diaz" saved an Impact Metric "Meals Served" with no Program, and the queued sharing job ran
            //   """
            //   Impact Metric = PW_Impact_Metric__c, Impact Entry = PW_Impact_Entry__c
            //   """
            // When "Lee Park" logs an Impact Entry of 120 on "Meals Served"
            // Then the entry is saved, and "Meals Served" has an Edit share with PW_All_Staff (reason PW_All_Staff__c)
            // And with Chapters on, a metric whose Program is in chapter "North" is shared with North's group instead
        }
    );
});
