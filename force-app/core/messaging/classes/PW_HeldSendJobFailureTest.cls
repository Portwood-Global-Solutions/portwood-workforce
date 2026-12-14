/**
 * Tests what PW_HeldSendJob does when a send fails after the handler committed (MSG-015, A44): a
 * release with refusals saves each outcome in one update and logs one entry with the count and
 * status codes only; an unexpected error in the queued work leaves its Messages Failed with Error
 * Detail and one log entry; a Failed Message is never sent again on its own.
 */
@IsTest(testFor='ApexClass:PW_HeldSendJob')
private class PW_HeldSendJobFailureTest {
    private static final Integer MANY = 200;
    private static final Integer REFUSED = 3;
    private static final String BAD_ADDRESS = 'INVALID_EMAIL_ADDRESS';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private class StoppedJob implements System.FinalizerContext {
        private final System.ParentJobResult result;

        StoppedJob(System.ParentJobResult result) {
            this.result = result;
        }

        /**
         * No real job ran.
         * @return null
         */
        public Id getAsyncApexJobId() {
            return null;
        }

        /**
         * No real request ran.
         * @return a made-up request Id
         */
        public String getRequestId() {
            return 'test-request';
        }

        /**
         * How the job ended.
         * @return the result it was built with
         */
        public System.ParentJobResult getResult() {
            return result;
        }

        /**
         * The error that stopped the job.
         * @return an error, or null when it succeeded
         */
        public Exception getException() {
            return result == System.ParentJobResult.UNHANDLED_EXCEPTION
                ? new IllegalArgumentException('Something broke')
                : null;
        }
    }

    private static List<PW_Message__c> queued(Integer count) {
        Contact ava = PW_TestDataFactory.contact().insertOne();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < count; index++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Message__c.PW_Contact__c => ava.Id,
                    PW_Message__c.PW_Email_Address__c => 'ava' +
                    index +
                    '@example.org',
                    PW_Message__c.PW_Subject__c => 'You are on Saturday Sort',
                    PW_Message__c.PW_Body__c => 'See you there.'
                }
            );
        }
        return PW_TestDataFactoryEngagement.message().insertRows(rows);
    }

    private static Integer withStatus(String status) {
        return [SELECT COUNT() FROM PW_Message__c WHERE PW_Status__c = :status WITH SYSTEM_MODE];
    }

    private static List<PW_Error_Log__c> logs() {
        Test.getEventBus().deliver();
        return [SELECT PW_Message__c FROM PW_Error_Log__c WITH SYSTEM_MODE LIMIT 100];
    }

    @IsTest
    static void aReleaseWithRefusalsSavesEachOutcomeAndLogsOnce() {
        List<PW_Message__c> messages = queued(MANY);
        List<PW_EmailOutlet.Result> outcomes = new List<PW_EmailOutlet.Result>();
        for (Integer index = 0; index < MANY; index++) {
            outcomes.add(
                index < REFUSED
                    ? new PW_EmailOutlet.Result('Invalid to address: ava' + index + '@example.org', BAD_ADDRESS)
                    : new PW_EmailOutlet.Result(null)
            );
        }
        Integer sent;
        Integer statements;
        System.runAs(runner()) {
            Test.startTest();
            sent = PW_HeldSendJob.saveOutcomes(messages, outcomes);
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(MANY - REFUSED, sent, '197 went out');
        Assert.isTrue(statements <= 2, 'One update for the Messages, plus at most the log entry');
        Assert.areEqual(MANY - REFUSED, withStatus(PW_HeldSendJob.STATUS_SENT), '197 are Sent');
        Assert.areEqual(
            REFUSED,
            [
                SELECT COUNT()
                FROM PW_Message__c
                WHERE PW_Status__c = :PW_HeldSendJob.STATUS_FAILED AND PW_Error_Detail__c != NULL
                WITH SYSTEM_MODE
            ],
            '3 are Failed with Error Detail'
        );
        List<PW_Error_Log__c> entries = logs();
        Assert.areEqual(1, entries.size(), 'One log entry for the release');
        Assert.isTrue(entries[0].PW_Message__c.contains('3 of 200'), 'The entry gives the count');
        Assert.isTrue(entries[0].PW_Message__c.contains(BAD_ADDRESS), 'The entry gives the status code');
        Assert.isFalse(entries[0].PW_Message__c.contains('@'), 'The entry names no address');
    }

    @IsTest
    static void aReleaseWithNoRefusalsLogsNothing() {
        List<PW_Message__c> messages = queued(2);
        System.runAs(runner()) {
            PW_HeldSendJob.saveOutcomes(
                messages,
                new List<PW_EmailOutlet.Result>{ new PW_EmailOutlet.Result(null), new PW_EmailOutlet.Result(null) }
            );
        }
        Assert.areEqual(0, logs().size(), 'Nothing to log');
    }

    @IsTest
    static void anUnexpectedErrorLeavesTheMessagesFailedAndLoggedOnce() {
        Set<Id> ids = new Map<Id, PW_Message__c>(queued(MANY)).keySet();
        System.runAs(runner()) {
            Test.startTest();
            new PW_HeldSendJob.FailOnError(ids).execute(new StoppedJob(System.ParentJobResult.UNHANDLED_EXCEPTION));
            Test.stopTest();
        }
        Assert.areEqual(0, withStatus('Queued'), 'No Message is left Queued');
        Assert.areEqual(
            MANY,
            [
                SELECT COUNT()
                FROM PW_Message__c
                WHERE
                    PW_Status__c = :PW_HeldSendJob.STATUS_FAILED
                    AND PW_Error_Detail__c = :PW_HeldSendJob.STOPPED_BY_ERROR
                WITH SYSTEM_MODE
            ],
            'Each Message says the send stopped'
        );
        Assert.areEqual(1, logs().size(), 'The error is logged once');
    }

    @IsTest
    static void aJobThatFinishedLeavesItsMessagesAlone() {
        Set<Id> ids = new Map<Id, PW_Message__c>(queued(2)).keySet();
        System.runAs(runner()) {
            new PW_HeldSendJob.FailOnError(ids).execute(new StoppedJob(System.ParentJobResult.SUCCESS));
        }
        Assert.areEqual(2, withStatus('Queued'), 'Nothing changes after a good run');
        Assert.areEqual(0, logs().size(), 'Nothing is logged');
    }

    @IsTest
    static void aFailedMessageIsNotSentAgainByTheNextRelease() {
        Set<Id> ids = new Map<Id, PW_Message__c>(queued(2)).keySet();
        Integer invocations;
        System.runAs(runner()) {
            new PW_HeldSendJob.FailOnError(ids).execute(new StoppedJob(System.ParentJobResult.UNHANDLED_EXCEPTION));
            Test.startTest();
            new PW_HeldSendJob.Run(ids).deliverQueued();
            invocations = Limits.getEmailInvocations();
            Test.stopTest();
        }
        Assert.areEqual(0, invocations, 'No email went out again');
        Assert.areEqual(2, withStatus(PW_HeldSendJob.STATUS_FAILED), 'They stay Failed');
    }
}
