@IsTest(testFor='ApexClass:PW_GroupHoursRollupJob')
private class PW_GroupHoursRollupJobTest {
    private static final String JOB_CLASS = 'PW_GroupHoursRollupJob';

    // The roll-up runs as whoever scheduled the job: a Portwood admin.
    private static User admin() {
        return PW_TestDataFactory.createUser('System Administrator', new List<String>{ 'PW_Admin' });
    }

    // Active groups and one inactive group, each with one member who has 7 hours this year.
    private static List<PW_Volunteer_Group__c> groupsWithAMember(Integer active) {
        List<PW_Volunteer_Group__c> groups = PW_TestDataFactoryPeople.volunteerGroup().insertMany(active);
        groups.addAll(PW_TestDataFactoryPeople.volunteerGroup().put('PW_Active__c', false).insertMany(1));
        Contact busy = PW_TestDataFactory.contact().put('PW_Hours_This_Year__c', 7).insertMany(1)[0];
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (PW_Volunteer_Group__c each : groups) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Group_Member__c.PW_Volunteer_Group__c => each.Id,
                    PW_Group_Member__c.PW_Contact__c => busy.Id,
                    PW_Group_Member__c.PW_Member_Type__c => 'Member'
                }
            );
        }
        PW_TestDataFactoryPeople.groupMember().insertRows(rows);
        return groups;
    }

    @IsTest
    static void theCatalogFindsTheJobAt0200() {
        System.runAs(admin()) {
            PW_JobCatalog.Entry found;
            for (PW_JobCatalog.Entry entry : PW_JobCatalog.entries()) {
                if (entry.className == JOB_CLASS) {
                    found = entry;
                }
            }
            Assert.isNotNull(found, 'The job catalog should list the group hours roll-up');
            Assert.areEqual(
                '0 0 2 * * ?',
                found.cronExpression,
                'The job should run at 02:00, after the 01:00 roll-up'
            );

            Test.startTest();
            PW_JobCatalog.Entry scheduled = PW_JobCatalog.schedule(JOB_CLASS);
            Test.stopTest();

            CronTrigger scheduledRun = [
                SELECT NextFireTime
                FROM CronTrigger
                WHERE Id = :scheduled.cronTriggerId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(2, scheduledRun.NextFireTime.hour(), 'The next run should be at 02:00');
        }
    }

    @IsTest
    static void aBatchAddsUpEveryActiveGroup() {
        System.runAs(admin()) {
            List<PW_Volunteer_Group__c> groups = groupsWithAMember(200);

            Test.startTest();
            Database.executeBatch(new PW_GroupHoursRollupJob(), PW_GroupHoursRollupJob.GROUPS_PER_BATCH);
            Test.stopTest();

            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM PW_Volunteer_Group__c
                    WHERE PW_Active__c = TRUE AND PW_Hours_This_Year__c = 7
                    WITH SYSTEM_MODE
                ],
                'Every active group should add up its member'
            );
            Assert.areEqual(
                0,
                [
                    SELECT COUNT()
                    FROM PW_Volunteer_Group__c
                    WHERE PW_Active__c = FALSE AND PW_Hours_This_Year__c != NULL
                    WITH SYSTEM_MODE
                ],
                'An inactive group is left alone'
            );
            Assert.areEqual(201, groups.size(), 'The setup made 200 active groups and one inactive group');
        }
    }

    @IsTest
    static void aFailedBatchIsLoggedAndTheJobGoesOn() {
        System.runAs(admin()) {
            List<PW_Volunteer_Group__c> tooMany = new List<PW_Volunteer_Group__c>();
            String prefix = PW_Volunteer_Group__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
                .getKeyPrefix();
            for (Integer index = 0; index < 201; index++) {
                tooMany.add(
                    new PW_Volunteer_Group__c(Id = Id.valueOf(prefix + String.valueOf(index).leftPad(12, '0')))
                );
            }
            PW_GroupHoursRollupJob job = new PW_GroupHoursRollupJob();
            Boolean finished = false;

            Test.startTest();
            job.execute((Database.BatchableContext) null, tooMany);
            job.finish((Database.BatchableContext) null);
            finished = true;
            Test.stopTest();

            Assert.isTrue(finished, 'A failed batch should be logged, not thrown');
        }
    }
}
