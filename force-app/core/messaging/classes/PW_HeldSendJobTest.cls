/**
 * Tests for PW_HeldSendJob.
 */
@IsTest(testFor='ApexClass:PW_HeldSendJob')
private class PW_HeldSendJobTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static List<PW_Message__c> heldConfirmations(Integer count) {
        Contact ava = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{ Contact.PW_Quiet_Start_Hour__c => 0, Contact.PW_Quiet_End_Hour__c => 0 }
            }
        )[0];
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Message__c.PW_Contact__c => ava.Id,
                    PW_Message__c.PW_Template_Name__c => 'PW_Shift_Confirmation',
                    PW_Message__c.PW_Email_Address__c => 'ava' +
                    i +
                    '@example.org',
                    PW_Message__c.PW_Subject__c => 'You are on Saturday Sort',
                    PW_Message__c.PW_Body__c => 'See you there.'
                }
            );
        }
        return PW_TestDataFactoryEngagement.message().insertRows(rows);
    }

    // Tests use the org's real email allowance and deliverability; a busy or locked-down org
    // keeps the Messages Queued instead.
    private static Boolean orgHasAllowance(Integer count) {
        try {
            Messaging.reserveSingleEmailCapacity(count);
            Messaging.SingleEmailMessage probe = new Messaging.SingleEmailMessage();
            probe.setToAddresses(new List<String>{ 'probe@example.org' });
            probe.setSubject('probe');
            probe.setPlainTextBody('probe');
            return Messaging.sendEmail(new List<Messaging.SingleEmailMessage>{ probe }, false)[0].isSuccess();
        } catch (System.HandledException error) {
            return false;
        } catch (System.EmailException error) {
            return false;
        }
    }

    private static Integer queuedCount() {
        return [SELECT COUNT() FROM PW_Message__c WHERE PW_Status__c = 'Queued' WITH SYSTEM_MODE];
    }

    @IsTest
    static void runsHourlyAndIsInTheCatalog() {
        System.runAs(runner()) {
            Assert.areEqual('0 0 * * * ?', new PW_HeldSendJob().cronExpression(), 'Runs at the top of each hour');
            Boolean listed = false;
            for (PW_JobCatalog.Entry entry : PW_JobCatalog.entries()) {
                listed = listed || entry.className == 'PW_HeldSendJob';
            }
            Assert.isTrue(listed, 'The job is in the job catalog');
        }
    }

    @IsTest
    static void theScheduledRunReleasesHeldEmail() {
        System.runAs(runner()) {
            Test.setCreatedDate(heldConfirmations(1)[0].Id, Datetime.now().addHours(-1));
            Boolean allowance = orgHasAllowance(1);
            Test.startTest();
            new PW_HeldSendJob().execute((SchedulableContext) null);
            Test.stopTest();
            Assert.areEqual(allowance ? 0 : 1, queuedCount(), 'Held email is handed to Salesforce');
        }
    }

    @IsTest
    static void theQueuedRunSends200MessagesWithinBudget() {
        System.runAs(runner()) {
            List<PW_Message__c> messages = heldConfirmations(200);
            Boolean allowance = orgHasAllowance(200);
            Set<Id> ids = new Map<Id, PW_Message__c>(messages).keySet();
            Test.startTest();
            System.enqueueJob(new PW_HeldSendJob.Run(ids));
            Test.stopTest();
            Assert.areEqual(allowance ? 0 : 200, queuedCount(), 'Every given Message is handed to Salesforce');
        }
    }

    @IsTest
    static void eachEmailComesFromTheSenderPortwoodWasGiven() {
        System.runAs(runner()) {
            PW_Message__c message = new PW_Message__c(
                PW_Email_Address__c = 'ana@example.com',
                PW_Subject__c = 'Your shift',
                PW_Body__c = 'See you Saturday.'
            );
            Id orgWideId =
                OrgWideEmailAddress.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                '000000000001';

            Messaging.SingleEmailMessage fromAddress = PW_HeldSendJob.toEmail(message, orgWideId, 'Food Bank');
            Messaging.SingleEmailMessage fromName = PW_HeldSendJob.toEmail(message, null, 'Food Bank');

            Assert.areEqual(orgWideId, fromAddress.getOrgWideEmailAddressId(), 'The sender address wins');
            Assert.isNull(fromAddress.getSenderDisplayName(), 'No display name with a sender address');
            Assert.areEqual('Food Bank', fromName.getSenderDisplayName(), 'Otherwise the org name shows');
            Assert.areEqual(
                new List<String>{ 'ana@example.com' },
                fromName.getToAddresses(),
                'Sent to the Message address'
            );
            Assert.areEqual('See you Saturday.', fromName.getPlainTextBody(), 'Plain text body');
        }
    }

    @IsTest
    static void aRefusalWithoutDetailStillSaysWhy() {
        System.runAs(runner()) {
            Assert.areEqual(
                'Salesforce did not send this email.',
                PW_HeldSendJob.firstError(null),
                'A refusal always has a reason'
            );
            Assert.areEqual(
                'Salesforce did not send this email.',
                PW_HeldSendJob.firstError(new List<Messaging.SendEmailError>()),
                'Even with an empty error list'
            );
        }
    }
}
