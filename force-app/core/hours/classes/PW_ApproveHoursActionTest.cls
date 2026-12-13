/**
 * Tests the Flow action for Hours.decideHours: the same decision as the Approve hours wizard. Every
 * record comes from PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_ApproveHoursAction')
private class PW_ApproveHoursActionTest {
    @IsTest
    static void theFlowActionGivesTheSameResultAsTheWizard() {
        System.runAs(PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Coordinator' }
        )) {
            PW_Time_Entry__c pending = PW_TestDataFactoryScheduling.timeEntry().insertOne();
            PW_Time_Entry__c decided = PW_TestDataFactoryScheduling.timeEntry().withStatus('Approved').insertOne();
            PW_HoursApprovalServiceTest.Followups recorder = PW_HoursApprovalServiceTest.followups();
            PW_ApproveHoursAction.Request request = new PW_ApproveHoursAction.Request();
            request.recordIds = new List<Id>{ pending.Id, decided.Id };
            request.outcome = 'Approved';

            List<PW_ApproveHoursAction.Result> results = PW_ApproveHoursAction.decide(
                new List<PW_ApproveHoursAction.Request>{ request }
            );

            Assert.areEqual(
                new List<Id>{ pending.Id, decided.Id },
                results[0].recordIds,
                'One answer per line, in order'
            );
            Assert.areEqual(
                new List<String>{ '', 'PW_Error_Hrs_Already_Decided' },
                results[0].errorKeys,
                'Only the decided line fails'
            );
            Assert.isFalse(results[0].allSucceeded, 'Not every line succeeded');
            Assert.areEqual(
                'Approved',
                [SELECT PW_Status__c FROM PW_Time_Entry__c WHERE Id = :pending.Id WITH USER_MODE].PW_Status__c,
                'The pending entry is approved'
            );
            Assert.areEqual(1, recorder.evaluated.size(), 'The person is checked for awards');
        }
    }
}
