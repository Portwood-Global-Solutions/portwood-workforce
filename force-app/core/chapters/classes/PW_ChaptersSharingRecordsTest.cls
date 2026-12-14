@IsTest(
    testFor='ApexClass:PW_ChaptersSharingRecords, ApexClass:PW_ChaptersSharingService, ApexClass:PW_ChaptersSharingPlan, ApexClass:PW_ChaptersSharingSystem, ApexClass:PW_ChapterSharingJob'
)
private class PW_ChaptersSharingRecordsTest {
    private static final PW_ChaptersSharingService SERVICE = new PW_ChaptersSharingService();
    private static final List<String> REASONS = new List<String>{ 'PW_Chapter_Member__c', 'PW_All_Staff__c' };
    private static final List<String> SHARED = new List<String>{
        'PW_Volunteer_Screening__c',
        'PW_Reference__c',
        'PW_Qualification__c',
        'PW_Course_Enrollment__c',
        'PW_Screening_Plan__c',
        'PW_Course__c',
        'PW_Background_Check__c',
        'PW_Expense_Claim__c'
    };

    private static User admin() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static void bypassTriggers() {
        for (String objectName : SHARED) {
            PW_TriggerHandler.bypass(objectName);
        }
    }

    private static Id groupOf(Id chapterId) {
        return (Id) [SELECT PW_Sharing_Group_Id__c FROM PW_Chapter__c WHERE Id = :chapterId].PW_Sharing_Group_Id__c;
    }

    private static Map<Id, String> sharesOf(Set<Id> ids) {
        List<SObject> shares = new List<SObject>();
        shares.addAll(
            [
                SELECT ParentId, UserOrGroupId, RowCause, AccessLevel
                FROM PW_Volunteer_Screening__Share
                WHERE ParentId IN :ids AND RowCause IN :REASONS
            ]
        );
        shares.addAll(
            [
                SELECT ParentId, UserOrGroupId, RowCause, AccessLevel
                FROM PW_Reference__Share
                WHERE ParentId IN :ids AND RowCause IN :REASONS
            ]
        );
        shares.addAll(
            [
                SELECT ParentId, UserOrGroupId, RowCause, AccessLevel
                FROM PW_Qualification__Share
                WHERE ParentId IN :ids AND RowCause IN :REASONS
            ]
        );
        shares.addAll(
            [
                SELECT ParentId, UserOrGroupId, RowCause, AccessLevel
                FROM PW_Course_Enrollment__Share
                WHERE ParentId IN :ids AND RowCause IN :REASONS
            ]
        );
        shares.addAll(
            [
                SELECT ParentId, UserOrGroupId, RowCause, AccessLevel
                FROM PW_Screening_Plan__Share
                WHERE ParentId IN :ids AND RowCause IN :REASONS
            ]
        );
        shares.addAll(
            [
                SELECT ParentId, UserOrGroupId, RowCause, AccessLevel
                FROM PW_Course__Share
                WHERE ParentId IN :ids AND RowCause IN :REASONS
            ]
        );
        shares.addAll(
            [
                SELECT ParentId, UserOrGroupId, RowCause, AccessLevel
                FROM PW_Background_Check__Share
                WHERE ParentId IN :ids AND RowCause IN :REASONS
            ]
        );
        shares.addAll(
            [
                SELECT ParentId, UserOrGroupId, RowCause, AccessLevel
                FROM PW_Expense_Claim__Share
                WHERE ParentId IN :ids AND RowCause IN :REASONS
            ]
        );
        Map<Id, String> found = new Map<Id, String>();
        for (SObject share : shares) {
            Assert.areEqual('Edit', share.get('AccessLevel'), 'Every Portwood share gives Read/Edit');
            found.put(
                (Id) share.get('ParentId'),
                String.valueOf(share.get('UserOrGroupId')) + '/' + share.get('RowCause')
            );
        }
        return found;
    }

    private static Id allStaff() {
        return [SELECT Id FROM Group WHERE DeveloperName = 'PW_All_Staff'].Id;
    }

    private static Map<String, Id> makeRecords(Id personId, Id northId, Id southId) {
        Map<String, Id> records = new Map<String, Id>();
        PW_Program__c mentoring = PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', northId).insertOne();
        PW_Program__c tutoring = PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', southId).insertOne();
        PW_Role__c tutor = PW_TestDataFactoryPrograms.role().put('PW_Program__c', tutoring.Id).insertOne();
        records.put('screening', PW_TestDataFactoryScreening.volunteerScreening().withContact(personId).insertOne().Id);
        records.put('reference', PW_TestDataFactoryScreening.reference().withContact(personId).insertOne().Id);
        records.put('qualification', PW_TestDataFactoryCompliance.qualification().withContact(personId).insertOne().Id);
        records.put('enrollment', PW_TestDataFactoryTraining.courseEnrollment().withContact(personId).insertOne().Id);
        records.put(
            'programPlan',
            PW_TestDataFactoryScreening.screeningPlan().put('PW_Program__c', mentoring.Id).insertOne().Id
        );
        records.put('rolePlan', PW_TestDataFactoryScreening.screeningPlan().put('PW_Role__c', tutor.Id).insertOne().Id);
        records.put('check', PW_TestDataFactoryProviderSlots.backgroundCheck().withContact(personId).insertOne().Id);
        records.put('claim', PW_TestDataFactoryProviderSlots.expenseClaim().withContact(personId).insertOne().Id);
        records.put('course', PW_TestDataFactoryTraining.course().insertOne().Id);
        records.put('loosePlan', PW_TestDataFactoryScreening.screeningPlan().insertOne().Id);
        return records;
    }

    @IsTest
    static void eachObjectIsSharedThroughItsPathAndTheShareMovesWithIt() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        bypassTriggers();
        User runner = admin();
        PW_Chapter__c north;
        PW_Chapter__c south;
        Contact ana;
        Map<String, Id> records;
        System.runAs(runner) {
            north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne();
            south = PW_TestDataFactoryPrograms.chapter().put('Name', 'South').insertOne();
            SERVICE.recalculateSharing(new List<Id>{ north.Id, south.Id });
        }
        System.runAs(runner) {
            ana = PW_TestDataFactory.contact().put('PW_Chapter__c', north.Id).insertMany(1)[0];
            records = makeRecords(ana.Id, north.Id, south.Id);
            Test.startTest();
            Integer changed = SERVICE.shareChapterRecords(new List<Id>(records.values()));
            Assert.isTrue(Limits.getQueries() <= 12, 'shareChapterRecords should stay within 12 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'shareChapterRecords should stay within 2 DML statements');
            Test.stopTest();
            Assert.areEqual(10, changed, 'One share for each record');
        }
        String northShare = groupOf(north.Id) + '/PW_Chapter_Member__c';
        String southShare = groupOf(south.Id) + '/PW_Chapter_Member__c';
        String staffShare = allStaff() + '/PW_All_Staff__c';
        Map<Id, String> shares = sharesOf(new Set<Id>(records.values()));
        for (
            String key : new List<String>{ 'screening', 'reference', 'qualification', 'enrollment', 'check', 'claim' }
        ) {
            Assert.areEqual(northShare, shares.get(records.get(key)), key + ' is shared with its Person\'s chapter');
        }
        Assert.areEqual(northShare, shares.get(records.get('programPlan')), 'A plan follows its Program');
        Assert.areEqual(southShare, shares.get(records.get('rolePlan')), 'A plan with no Program follows its Role');
        Assert.areEqual(staffShare, shares.get(records.get('course')), 'A course is shared with all staff');
        Assert.areEqual(staffShare, shares.get(records.get('loosePlan')), 'A plan with no chapter goes to all staff');

        System.runAs(runner) {
            update new Contact(Id = ana.Id, PW_Chapter__c = south.Id);
            List<Id> personal = new List<Id>{
                records.get('screening'),
                records.get('reference'),
                records.get('qualification'),
                records.get('enrollment'),
                records.get('check'),
                records.get('claim')
            };
            Assert.areEqual(12, SERVICE.shareChapterRecords(personal), 'Six North shares go and six South shares come');
            Assert.areEqual(0, SERVICE.shareChapterRecords(personal), 'Sharing again changes nothing');
        }
        shares = sharesOf(new Set<Id>{ records.get('screening'), records.get('enrollment'), records.get('check') });
        Assert.areEqual(southShare, shares.get(records.get('screening')), 'The screening moved to South');
        Assert.areEqual(southShare, shares.get(records.get('check')), 'The background check moved to South');
        Assert.areEqual(southShare, shares.get(records.get('enrollment')), 'The enrollment moved to South');
    }

    @IsTest
    static void withChaptersOffScreeningGoesToAllStaff() {
        PW_ChaptersSharingService.chaptersOnOverride = false;
        bypassTriggers();
        Id screeningId;
        System.runAs(admin()) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().insertOne();
            Contact ana = PW_TestDataFactory.contact().put('PW_Chapter__c', north.Id).insertMany(1)[0];
            screeningId = PW_TestDataFactoryScreening.volunteerScreening().withContact(ana.Id).insertOne().Id;
            Assert.areEqual(1, SERVICE.shareChapterRecords(new List<Id>{ screeningId }), 'One all-staff share');
        }
        Assert.areEqual(
            allStaff() + '/PW_All_Staff__c',
            sharesOf(new Set<Id>{ screeningId }).get(screeningId),
            'All staff share it while Chapters is off'
        );
    }

    @IsTest
    static void twoHundredEnrollmentsAreSharedInOneCall() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        bypassTriggers();
        User runner = admin();
        PW_Chapter__c north;
        System.runAs(runner) {
            north = PW_TestDataFactoryPrograms.chapter().insertOne();
            SERVICE.recalculateSharing(new List<Id>{ north.Id });
        }
        System.runAs(runner) {
            Contact ana = PW_TestDataFactory.contact().put('PW_Chapter__c', north.Id).insertMany(1)[0];
            List<Id> ids = new List<Id>(
                new Map<Id, PW_Course_Enrollment__c>(
                        PW_TestDataFactoryTraining.courseEnrollment().withContact(ana.Id).insertMany(200)
                    )
                    .keySet()
            );
            Test.startTest();
            Assert.areEqual(200, SERVICE.shareChapterRecords(ids), 'Each enrollment is shared');
            Assert.isTrue(Limits.getQueries() <= 12, 'shareChapterRecords should stay within 12 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'shareChapterRecords should stay within 2 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 3000, 'shareChapterRecords should stay within 3000 ms of CPU');
            Test.stopTest();
        }
    }

    @IsTest
    static void theNightlyJobReadsOnlyRecordsChangedSinceItsLastGoodRun() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        bypassTriggers();
        User runner = admin();
        Integer screeningStep =
            PW_ChaptersSharingRecords.ROWS.indexOf(
                PW_ChaptersSharingRecords.rowOf(PW_Volunteer_Screening__c.SObjectType)
            ) + 1;
        System.runAs(runner) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().insertOne();
            SERVICE.recalculateSharing(new List<Id>{ north.Id });
            Contact ana = PW_TestDataFactory.contact().put('PW_Chapter__c', north.Id).insertMany(1)[0];
            PW_TestDataFactoryScreening.volunteerScreening().withContact(ana.Id).insertMany(3);
            Datetime yesterday = Datetime.now().addDays(-1);
            for (Integer step = 0; step <= PW_ChaptersSharingRecords.ROWS.size(); step++) {
                Assert.isNotNull(
                    new PW_ChapterSharingJob(step, yesterday).start(null),
                    'Step ' + step + ' has a query'
                );
            }
            Assert.isFalse(
                new PW_ChapterSharingJob(screeningStep, Datetime.now().addDays(1)).start(null).iterator().hasNext(),
                'Nothing changed after tomorrow, so nothing is read'
            );
            Test.startTest();
            Database.executeBatch(new PW_ChapterSharingJob(screeningStep, yesterday), 200);
            Test.stopTest();
        }
        Assert.areEqual(
            3,
            [SELECT COUNT() FROM PW_Volunteer_Screening__Share WHERE RowCause = 'PW_Chapter_Member__c'],
            'The screenings made since the last run are shared'
        );
    }

    @IsTest
    static void aRunIsGoodOnlyWhenEveryBatchFinishedCleanly() {
        Boolean checked = false;
        System.runAs(admin()) {
            checked = checkGoodRuns();
        }
        Assert.isTrue(checked, 'Every case was checked');
    }

    private static Boolean checkGoodRuns() {
        Integer steps = PW_ChaptersSharingRecords.ROWS.size() + 1;
        Datetime started = Datetime.newInstanceGmt(2026, 12, 1, 2, 30, 0);
        List<AsyncApexJob> clean = new List<AsyncApexJob>();
        for (Integer index = steps; index > 0; index--) {
            clean.add(job(started.addMinutes(index - 1), 'Completed', 0));
        }
        clean.add(job(started.addDays(-1), 'Failed', 1));
        Assert.areEqual(started, PW_ChapterSharingJob.goodRunStart(clean, steps), 'A clean run starts the next');
        List<AsyncApexJob> failed = new List<AsyncApexJob>(clean);
        failed.add(0, job(started.addHours(1), 'Completed', 2));
        Assert.isNull(PW_ChapterSharingJob.goodRunStart(failed, steps), 'A batch with errors means a full pass');
        Assert.isNull(
            PW_ChapterSharingJob.goodRunStart(new List<AsyncApexJob>{ clean[0] }, steps),
            'A run cut short means a full pass'
        );
        Assert.isNull(PW_ChapterSharingJob.goodRunStart(new List<AsyncApexJob>(), steps), 'No run, full pass');
        Assert.isNull(PW_ChapterSharingJob.lastGoodRun(), 'A new org has no good run');
        return true;
    }

    private static AsyncApexJob job(Datetime created, String status, Integer errors) {
        return (AsyncApexJob) JSON.deserialize(
            JSON.serialize(
                new Map<String, Object>{ 'CreatedDate' => created, 'Status' => status, 'NumberOfErrors' => errors }
            ),
            AsyncApexJob.class
        );
    }
}
