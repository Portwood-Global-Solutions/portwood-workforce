/**
 * Tests the scratch-only Sender Address probe (MSG-015): one probe event sends one email through the
 * outlet and logs its outcome with no address.
 */
@IsTest(testFor='ApexClass:PW_SenderProbe')
private class PW_SenderProbeTest {
    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void aProbeSendsOneEmailAndLogsItsOutcome() {
        PW_EmailOutlet.scratchOrg = false;
        System.runAs(admin()) {
            Test.startTest();
            EventBus.publish(new PW_Sender_Probe__e(PW_To__c = 'probe@example.org'));
            Test.stopTest();
            Test.getEventBus().deliver();
        }
        List<PW_Error_Log__c> logs = [
            SELECT PW_Message__c
            FROM PW_Error_Log__c
            WHERE PW_Source__c = :PW_SenderProbe.SOURCE
            WITH SYSTEM_MODE
            LIMIT 10
        ];
        Assert.areEqual(1, logs.size(), 'One outcome per probe');
        Assert.isTrue(logs[0].PW_Message__c.contains('ran as'), 'The outcome says who sent it');
        Assert.isFalse(logs[0].PW_Message__c.contains('@'), 'The outcome names no address');
    }
}
