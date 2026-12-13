/**
 * Tests for PW_MessagingBroadcastsSystem: the Bulk Send save checks the user first (MSG-007).
 */
@IsTest(testFor='ApexClass:PW_MessagingBroadcastsSystem')
private class PW_MessagingBroadcastsSystemTest {
    private static PW_Broadcast__c draftSend() {
        return new PW_Broadcast__c(
            Name = 'Saturday crew update',
            PW_Subject__c = 'Saturday crew update',
            PW_Body__c = 'Bring gloves.',
            PW_Status__c = 'Scheduled',
            PW_Send_At__c = Datetime.now().addMinutes(5)
        );
    }

    @IsTest
    static void aCoordinatorSavesTheRulesAndCount() {
        User coordinator = PW_TestDataFactory.createUser('Standard User', new List<String>{ 'PW_Coordinator' });
        PW_Broadcast__c bulkSend = draftSend();
        System.runAs(coordinator) {
            PW_MessagingBroadcastsSystem.insertBulkSend(bulkSend, '{"kind":"Shift"}', 3);
            PW_MessagingBroadcastsSystem.saveRecipientCount(bulkSend.Id, 2);
        }
        PW_Broadcast__c saved = [
            SELECT PW_Audience_Json__c, PW_Recipient_Count__c
            FROM PW_Broadcast__c
            WHERE Id = :bulkSend.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('{"kind":"Shift"}', saved.PW_Audience_Json__c, 'The audience rules are kept');
        Assert.areEqual(2, saved.PW_Recipient_Count__c, 'The count is what was queued');
    }

    @IsTest
    static void someoneWhoCannotCreateBulkSendsIsRefused() {
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            try {
                PW_MessagingBroadcastsSystem.insertBulkSend(draftSend(), '{}', 1);
                Assert.fail('Refused');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'Not authorized');
            }
        }
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Broadcast__c WHERE Name = 'Saturday crew update' WITH SYSTEM_MODE],
            'Nothing saved'
        );
    }

    @IsTest
    static void aFieldTheCoordinatorCannotSetIsRefused() {
        User coordinator = PW_TestDataFactory.createUser('Standard User', new List<String>{ 'PW_Coordinator' });
        PW_Broadcast__c bulkSend = draftSend();
        bulkSend.PW_Recipient_Count__c = 999;
        System.runAs(coordinator) {
            try {
                PW_MessagingBroadcastsSystem.insertBulkSend(bulkSend, '{}', 1);
                Assert.fail('Recipients is Portwood\'s to set');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'Not authorized');
            }
        }
    }
}
