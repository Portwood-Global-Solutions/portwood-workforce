@IsTest(
    testFor='ApexClass:PW_SharingTriggerSupport, ApexTrigger:PW_VolunteerScreeningSharing, ApexTrigger:PW_ReferenceSharing, ApexTrigger:PW_QualificationSharing, ApexTrigger:PW_CourseEnrollmentSharing, ApexTrigger:PW_ScreeningPlanSharing, ApexTrigger:PW_CourseSharing, ApexTrigger:PW_BackgroundCheckSharing, ApexTrigger:PW_ExpenseClaimSharing'
)
private class PW_SharingTriggerSupportTest {
    private static User admin() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static Integer sharingRuns() {
        return [SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name = 'PW_ChapterSharingQueue'];
    }

    private static Integer screeningShares() {
        return [
            SELECT COUNT()
            FROM PW_Volunteer_Screening__Share
            WHERE RowCause IN ('PW_Chapter_Member__c', 'PW_All_Staff__c')
        ];
    }

    @IsTest
    static void twoHundredScreeningsAreSharedInOneQueuedJob() {
        PW_TriggerHandler.bypass('PW_Screening_Plan__c');
        PW_ChaptersSharingService.chaptersOnOverride = false;
        System.runAs(admin()) {
            Contact ana = PW_TestDataFactory.contact().insertMany(1)[0];
            Test.startTest();
            PW_TestDataFactoryScreening.volunteerScreening().withContact(ana.Id).insertMany(200);
            Test.stopTest();
        }
        Assert.areEqual(1, sharingRuns(), 'One sharing run for the 200 rows');
        Assert.areEqual(200, screeningShares(), 'Each screening is shared with all staff');
    }

    @IsTest
    static void fourHundredScreeningsGetOneJobPerTriggerChunk() {
        PW_TriggerHandler.bypass('PW_Screening_Plan__c');
        PW_ChaptersSharingService.chaptersOnOverride = false;
        System.runAs(admin()) {
            Contact ana = PW_TestDataFactory.contact().insertMany(1)[0];
            Test.startTest();
            PW_TestDataFactoryScreening.volunteerScreening().withContact(ana.Id).insertMany(400);
            Test.stopTest();
        }
        Assert.areEqual(2, sharingRuns(), 'One sharing run for each 200-row chunk');
        Assert.areEqual(400, screeningShares(), 'None waits for the nightly run');
    }

    @IsTest
    static void onlyRowsWhosePathChangedAreQueued() {
        System.runAs(admin()) {
            PW_Program__c tutoring = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Screening_Plan__c plan = PW_TestDataFactoryScreening.screeningPlan().insertOne();
            PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
            PW_Screening_Plan__c renamed = plan.clone(true);
            renamed.Name = 'Renamed';
            PW_Screening_Plan__c moved = plan.clone(true);
            moved.PW_Program__c = tutoring.Id;
            Map<Id, SObject> before = new Map<Id, SObject>{ plan.Id => plan };
            Test.startTest();
            Assert.areEqual(
                0,
                PW_SharingTriggerSupport.queueChanged(new List<SObject>{ renamed }, before),
                'A new name does not move the plan'
            );
            Assert.areEqual(
                1,
                PW_SharingTriggerSupport.queueChanged(new List<SObject>{ moved }, before),
                'A new Program moves it'
            );
            Assert.areEqual(
                1,
                PW_SharingTriggerSupport.queueChanged(new List<SObject>{ course }, null),
                'A new course is queued'
            );
            Assert.areEqual(
                0,
                PW_SharingTriggerSupport.queueChanged(
                    new List<SObject>{ course },
                    new Map<Id, SObject>{ course.Id => course }
                ),
                'A course never moves'
            );
            Assert.areEqual(
                0,
                PW_SharingTriggerSupport.queueChanged(new List<SObject>{ new Account(Name = 'Acme') }, null),
                'An object that is not chapter-shared is never queued'
            );
            Assert.areEqual(0, PW_SharingTriggerSupport.queueChanged(new List<SObject>(), null), 'No rows');
            PW_TriggerHandler.bypass('PW_Volunteer_Screening__c');
            Assert.areEqual(
                0,
                PW_SharingTriggerSupport.queueChanged(
                    new List<SObject>{
                        new PW_Volunteer_Screening__c(
                            Id = PW_TestDataFactoryScreening.volunteerScreening().insertOne().Id
                        )
                    },
                    null
                ),
                'A bypassed object queues nothing'
            );
            Test.stopTest();
        }
    }

    @IsTest
    static void theSaveGoesOnWhenTheServiceIsAStub() {
        PW_ServiceRegistry.setOverride('PW_ChaptersSharingService', new PW_ChaptersSharingServiceStub());
        System.runAs(admin()) {
            Test.startTest();
            PW_Reference__c reference = PW_TestDataFactoryScreening.reference().insertOne();
            PW_Qualification__c qualification = PW_TestDataFactoryCompliance.qualification().insertOne();
            PW_Course_Enrollment__c enrollment = PW_TestDataFactoryTraining.courseEnrollment().insertOne();
            PW_Background_Check__c check = PW_TestDataFactoryProviderSlots.backgroundCheck().insertOne();
            PW_Expense_Claim__c claim = PW_TestDataFactoryProviderSlots.expenseClaim().insertOne();
            Test.stopTest();
            Assert.isNotNull(reference.Id, 'The reference is saved');
            Assert.isNotNull(qualification.Id, 'The qualification is saved');
            Assert.isNotNull(enrollment.Id, 'The enrollment is saved');
            Assert.isNotNull(check.Id, 'The background check is saved');
            Assert.isNotNull(claim.Id, 'The expense claim is saved');
        }
        Assert.areEqual(0, sharingRuns(), 'Nothing is queued while the service is a stub');
    }

    /**
     * Inside a Queueable that used its one child job, Limits.getQueueableJobs() equals the limit. Tests
     * cannot chain Queueables, so this uses up the transaction's Queueables instead, which takes the same
     * path in queueSharing.
     */
    @IsTest
    static void withNoQueueableLeftTheSaveStillWorks() {
        PW_TriggerHandler.bypass('PW_Screening_Plan__c');
        Contact ana;
        System.runAs(admin()) {
            ana = PW_TestDataFactory.contact().insertMany(1)[0];
            PW_TestDataFactoryScreening.ScreeningStepBuilder steps = PW_TestDataFactoryScreening.screeningStep();
            Id stepId = steps.insertOne().Id;
            Test.startTest();
            Integer calls = 0;
            while (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs() && calls < 100) {
                useOneQueueable();
                calls++;
            }
            PW_TestDataFactoryScreening.volunteerScreening()
                .withContact(ana.Id)
                .put('PW_Screening_Step__c', stepId)
                .insertOne();
            Test.stopTest();
        }
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Volunteer_Screening__c WHERE PW_Contact__c = :ana.Id],
            'The screening is saved'
        );
        Assert.areEqual(0, sharingRuns(), 'No sharing run is queued; the nightly run shares it');
    }

    private static void useOneQueueable() {
        System.enqueueJob(new DoesNothing());
    }

    /** A job that does nothing. */
    private class DoesNothing implements Queueable {
        /**
         * Does nothing.
         * @param context the queue
         */
        public void execute(QueueableContext context) {
            System.attachFinalizer(new PW_ChapterMembersJob.FailureLog('PW_SharingTriggerSupportTest'));
        }
    }
}
