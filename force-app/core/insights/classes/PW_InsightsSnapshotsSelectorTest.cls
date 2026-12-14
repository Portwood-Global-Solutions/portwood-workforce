/**
 * Tests for PW_InsightsSnapshotsSelector: the facts each source gives for a window, and the saved
 * snapshots for some periods.
 */
@IsTest(testFor='ApexClass:PW_InsightsSnapshotsSelector')
private class PW_InsightsSnapshotsSelectorTest {
    @IsTest
    static void flattensAssignmentsShiftsAndTimeEntriesIntoFacts() {
        Date day = Date.today().addDays(-1);
        Datetime noon = Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0));
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
            .withStart(noon)
            .withEnd(noon.addHours(2))
            .withCapacity(4)
            .insertOne();
        Contact person = PW_TestDataFactory.contact().insertOne();
        PW_TestDataFactoryScheduling.assignment()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => shift.Id,
                        PW_Assignment__c.PW_Contact__c => person.Id,
                        PW_Assignment__c.PW_Status__c => 'Completed',
                        PW_Assignment__c.PW_Hours__c => 3,
                        PW_Assignment__c.PW_First_Shift__c => true
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => shift.Id,
                        PW_Assignment__c.PW_Status__c => 'No Show'
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => shift.Id,
                        PW_Assignment__c.PW_Status__c => 'Cancelled'
                    }
                }
            );
        PW_TestDataFactoryScheduling.timeEntry()
            .withContact(person.Id)
            .withDate(day)
            .withHours(5)
            .withStatus('Approved')
            .insertOne();
        PW_TestDataFactoryScheduling.timeEntry()
            .withContact(person.Id)
            .withDate(day)
            .withHours(7)
            .withStatus('Pending')
            .insertOne();
        Map<String, Decimal> totals = new Map<String, Decimal>();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            for (
                PW_InsightsSnapshotsSelector.Fact fact : new PW_InsightsSnapshotsSelector().selectFacts(day, day, 120)
            ) {
                Assert.areEqual(day, fact.day, 'Every fact is on the day');
                totals.put(
                    fact.measure,
                    (totals.containsKey(fact.measure) ? totals.get(fact.measure) : 0) + fact.amount
                );
            }
        }
        Assert.isTrue(
            totals.get(PW_InsightsSnapshotsSelector.FILLED) == 2,
            'Completed and No Show took places, Cancelled did not'
        );
        Assert.isTrue(totals.get(PW_InsightsSnapshotsSelector.PLACES) == 4, 'The places offered');
        Assert.isTrue(totals.get(PW_InsightsSnapshotsSelector.HOURS) == 8, 'Assignment and approved time entry hours');
        Assert.isTrue(totals.get(PW_InsightsSnapshotsSelector.FIRST_SHIFTS) == 1, 'One first shift');
        Assert.isTrue(totals.get(PW_InsightsSnapshotsSelector.NO_SHOWS) == 1, 'One no-show');
        Assert.isTrue(totals.get(PW_InsightsSnapshotsSelector.EXPECTED) == 2, 'Two expected');
        Assert.isTrue(totals.get(PW_InsightsSnapshotsSelector.PERSON) == 2, 'The person, once per source');
    }

    @IsTest
    static void readsSavedSnapshotsForThePeriods() {
        Date day = Date.today().addDays(-1);
        PW_TestDataFactoryOperations.metricSnapshot()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Metric_Snapshot__c.PW_Period_Type__c => 'Day',
                        PW_Metric_Snapshot__c.PW_Period_Start__c => day
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Metric_Snapshot__c.PW_Period_Type__c => 'Day',
                        PW_Metric_Snapshot__c.PW_Period_Start__c => day.addDays(-1)
                    }
                }
            );
        System.runAs(new User(Id = UserInfo.getUserId())) {
            List<PW_Metric_Snapshot__c> rows = new PW_InsightsSnapshotsSelector()
                .selectSaved(new Set<String>{ 'Day' }, new Set<Date>{ day });
            Assert.areEqual(1, rows.size(), 'Only the day asked for');
        }
    }
}
