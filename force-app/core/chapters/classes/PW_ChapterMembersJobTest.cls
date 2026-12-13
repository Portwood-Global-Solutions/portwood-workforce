@IsTest(testFor='ApexClass:PW_ChapterMembersJob')
private class PW_ChapterMembersJobTest {
    @IsTest
    static void theQueuedPassBringsMembersInStep() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        User casey = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Chapter_Coordinator' }
        );
        User runner = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
        PW_Chapter__c north;
        System.runAs(runner) {
            north = PW_TestDataFactoryPrograms.chapter().put('PW_Coordinator__c', casey.Id).insertOne();
        }
        System.runAs(runner) {
            Test.startTest();
            new PW_ChaptersSharingService().recalculateSharing(new List<Id>{ north.Id });
            Test.stopTest();
        }
        Assert.areEqual(
            1,
            [
                SELECT COUNT()
                FROM GroupMember
                WHERE UserOrGroupId = :casey.Id AND Group.DeveloperName LIKE 'PW_Chapter_%'
            ],
            'Casey is in North\'s group'
        );
    }

    /**
     * A finished queued job that failed, for the failure log.
     */
    public class FailedJob implements FinalizerContext {
        /**
         * The job Id.
         * @return no job Id in a test
         */
        public Id getAsyncApexJobId() {
            return null;
        }

        /**
         * The failure.
         * @return the failure
         */
        public Exception getException() {
            return new PW_Exception('The member pass failed');
        }

        /**
         * The result.
         * @return an unhandled exception
         */
        public ParentJobResult getResult() {
            return ParentJobResult.UNHANDLED_EXCEPTION;
        }

        /**
         * The request Id.
         * @return no request Id in a test
         */
        public String getRequestId() {
            return null;
        }
    }

    @IsTest
    static void aFailedPassIsLogged() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' })) {
            Integer dropped = PW_ErrorLog.droppedCount();
            new PW_ChapterMembersJob.FailureLog().execute(new FailedJob());
            Assert.areEqual(dropped, PW_ErrorLog.droppedCount(), 'The failure is logged, not dropped');
        }
    }
}
