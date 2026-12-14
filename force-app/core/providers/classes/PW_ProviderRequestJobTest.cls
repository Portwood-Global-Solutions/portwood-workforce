/**
 * Tests for PW_ProviderRequestJob: it sends requests still unsent after 15 minutes, once, leaves
 * newer and sent ones alone, and when its user cannot publish it logs one entry and sends nothing.
 */
@IsTest(testFor='ApexClass:PW_ProviderRequestJob')
private class PW_ProviderRequestJobTest {
    private static PW_Provider_Outbox__c outbox(String correlationId, Datetime sentOn) {
        return PW_TestDataFactoryProviderSlots.providerOutbox()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Provider_Outbox__c.PW_Correlation_Id__c => correlationId,
                        PW_Provider_Outbox__c.PW_Record_Id__c => null,
                        PW_Provider_Outbox__c.PW_Sent_On__c => sentOn
                    }
                }
            )[0];
    }

    private static PW_Provider_Outbox__c reread(Id requestId) {
        return [SELECT PW_Sent_On__c FROM PW_Provider_Outbox__c WHERE Id = :requestId WITH SYSTEM_MODE];
    }

    @IsTest
    static void runsHourly() {
        Assert.areEqual('0 20 * * * ?', new PW_ProviderRequestJob().cronExpression(), 'Hourly');
        Assert.areEqual(15, PW_ProviderRequestJob.WAIT_MINUTES, 'Waits 15 minutes for the flow');
    }

    @IsTest
    static void sendsWhatTheFlowMissedOnce() {
        Datetime anHourAgo = Datetime.now().addHours(-1);
        PW_Provider_Outbox__c missed = outbox('q2q2q2q2q2q2q2q2q2q2q2q2q2q2q2q2', null);
        PW_Provider_Outbox__c alreadySent = outbox('q3q3q3q3q3q3q3q3q3q3q3q3q3q3q3q3', anHourAgo);
        PW_Provider_Outbox__c fresh = outbox('q4q4q4q4q4q4q4q4q4q4q4q4q4q4q4q4', null);
        Test.setCreatedDate(missed.Id, Datetime.now().addMinutes(-20));
        Test.setCreatedDate(alreadySent.Id, Datetime.now().addMinutes(-90));

        Test.startTest();
        Database.executeBatch(new PW_ProviderRequestJob(), 200);
        Test.stopTest();

        Assert.isNotNull(reread(missed.Id).PW_Sent_On__c, 'The missed one is sent');
        Assert.areEqual(anHourAgo, reread(alreadySent.Id).PW_Sent_On__c, 'The sent one is unchanged');
        Assert.isNull(reread(fresh.Id).PW_Sent_On__c, 'A new one is left for the flow');

        PW_ProviderSlotsRequestsSystem.lastPublished = new List<PW_Provider_Request__e>();
        new PW_ProviderRequestJob().execute(null, new List<PW_Provider_Outbox__c>{ missed });
        Assert.isTrue(PW_ProviderSlotsRequestsSystem.lastPublished.isEmpty(), 'A second run sends nothing');
    }

    @IsTest
    static void aUserWhoCannotPublishLogsOnceAndSendsNothing() {
        PW_Provider_Outbox__c missed = outbox('q5q5q5q5q5q5q5q5q5q5q5q5q5q5q5q5', null);
        User plain = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(plain) {
            Assert.isFalse(PW_ProviderRequestJob.canPublish(), 'No Create on the event');
            PW_ProviderRequestJob job = new PW_ProviderRequestJob();
            job.execute(null, new List<PW_Provider_Outbox__c>{ missed });
            job.execute(null, new List<PW_Provider_Outbox__c>{ missed });
            job.finish(null);
        }
        Test.getEventBus().deliver();
        Assert.isNull(reread(missed.Id).PW_Sent_On__c, 'Left for the flow');
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Error_Log__c WHERE PW_Source__c = 'PW_ProviderRequestJob' WITH SYSTEM_MODE],
            'One entry for the run'
        );
    }

    @IsTest
    static void schedulingStartsTheBatch() {
        Test.startTest();
        new PW_ProviderRequestJob().execute((SchedulableContext) null);
        Test.stopTest();
        Assert.areEqual(
            1,
            [
                SELECT COUNT()
                FROM AsyncApexJob
                WHERE ApexClass.Name = 'PW_ProviderRequestJob' AND JobType = 'BatchApex'
                WITH SYSTEM_MODE
            ],
            'One batch'
        );
    }
}
