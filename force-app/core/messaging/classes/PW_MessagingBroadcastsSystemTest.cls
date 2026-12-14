/**
 * Tests for PW_MessagingBroadcastsSystem: the Bulk Send save and stop check the user first (MSG-007).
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

    // A held Bulk Send someone else wrote, with its Messages (Messages are never shared).
    private static PW_Broadcast__c heldSendWith(Integer people) {
        PW_Broadcast__c bulkSend = PW_TestDataFactoryEngagement.broadcast()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{ PW_Broadcast__c.PW_Status__c => 'Scheduled' }
                }
            )[0];
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < people; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Message__c.PW_Contact__c => ava.Id,
                    PW_Message__c.PW_Broadcast__c => bulkSend.Id,
                    PW_Message__c.PW_Status__c => 'Queued',
                    PW_Message__c.PW_Template_Name__c => 'PW_Bulk_Message',
                    PW_Message__c.PW_Subject__c => 'Parking has moved'
                }
            );
        }
        PW_TestDataFactoryEngagement.message().insertRows(rows);
        return bulkSend;
    }

    private static Integer stoppedMessages(Id bulkSendId) {
        return [
            SELECT COUNT()
            FROM PW_Message__c
            WHERE PW_Broadcast__c = :bulkSendId AND PW_Status__c = 'Stopped'
            WITH SYSTEM_MODE
        ];
    }

    @IsTest
    static void aCoordinatorStopsAHeldSendSomeoneElseWrote() {
        PW_Broadcast__c bulkSend = heldSendWith(200);
        User casey = PW_TestDataFactory.createUser('Standard User', new List<String>{ 'PW_Coordinator' });
        Integer stopped;
        System.runAs(casey) {
            Test.startTest();
            stopped = PW_MessagingServices.broadcasts().stopSend(bulkSend.Id);
            Assert.isTrue(Limits.getQueries() <= 2, 'Within 2 queries, used ' + Limits.getQueries());
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'Within 2 saves, used ' + Limits.getDmlStatements());
            Test.stopTest();
        }
        Assert.areEqual(200, stopped, 'Every held Message');
        Assert.areEqual(200, stoppedMessages(bulkSend.Id), 'Each is stopped, though Casey does not own them');
        Assert.areEqual(
            'Stopped',
            [SELECT PW_Status__c FROM PW_Broadcast__c WHERE Id = :bulkSend.Id WITH SYSTEM_MODE].PW_Status__c,
            'The Bulk Send is stopped'
        );
    }

    @IsTest
    static void someoneWhoCannotEditBulkSendsCannotStopOne() {
        User lead = PW_TestDataFactory.createUser('Standard User', new List<String>{ 'PW_Shift_Lead' });
        PW_Broadcast__c bulkSend;
        System.runAs(lead) {
            bulkSend = PW_TestDataFactoryEngagement.broadcast()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{ PW_Broadcast__c.PW_Status__c => 'Scheduled' }
                    }
                )[0];
            try {
                PW_MessagingServices.broadcasts().stopSend(bulkSend.Id);
                Assert.fail('A shift lead may write Bulk Sends but not edit them');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'Not authorized');
            }
        }
        Assert.areEqual(
            'Scheduled',
            [SELECT PW_Status__c FROM PW_Broadcast__c WHERE Id = :bulkSend.Id WITH SYSTEM_MODE].PW_Status__c,
            'Still held'
        );
    }
}
