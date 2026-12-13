/**
 * Tests for PW_MagicLinkEmailJob.
 */
@IsTest(testFor='ApexClass:PW_MagicLinkEmailJob')
private class PW_MagicLinkEmailJobTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void buildsOneEmailPerDelivery() {
        System.runAs(runner()) {
            List<Contact> contacts = PW_TestDataFactory.createContacts(200);
            List<PW_MagicLinkEmailJob.Delivery> deliveries = new List<PW_MagicLinkEmailJob.Delivery>();
            for (Contact person : contacts) {
                deliveries.add(
                    new PW_MagicLinkEmailJob.Delivery(person.Id, '123456', 'https://example.org/sign-in#link=abc')
                );
            }
            List<Messaging.SingleEmailMessage> messages = new PW_MagicLinkEmailJob(deliveries)
                .buildMessages('Subject', 'Code {0} link {1} minutes {2}');
            Assert.areEqual(200, messages.size(), 'One email per delivery');
            Assert.areEqual(contacts[0].Id, messages[0].getTargetObjectId(), 'The email goes to the Contact');
            Assert.areEqual(
                'Code 123456 link https://example.org/sign-in#link=abc minutes ' +
                PW_MagicLinkService.CHALLENGE_MINUTES,
                messages[0].getPlainTextBody(),
                'The body fills in the code, link, and minutes'
            );
            Assert.isFalse(messages[0].getSaveAsActivity(), 'Sign-in emails are not saved as activities');
        }
    }

    @IsTest
    static void missingLabelsSendNothingAndLogAnError() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            Test.startTest();
            System.enqueueJob(
                new PW_MagicLinkEmailJob(
                    new List<PW_MagicLinkEmailJob.Delivery>{
                        new PW_MagicLinkEmailJob.Delivery(person.Id, '123456', 'https://example.org')
                    }
                )
            );
            Test.stopTest();
            Assert.areEqual(0, Limits.getEmailInvocations(), 'No email is sent without its labels');
            Test.getEventBus().deliver();
            Boolean labelsExist = PW_Exception.labelOrNull(PW_MagicLinkEmailJob.SUBJECT_LABEL) != null;
            Integer logged = [
                SELECT COUNT()
                FROM PW_Error_Log__c
                WHERE PW_Source__c = 'PW_MagicLinkEmailJob.execute'
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(labelsExist ? 0 : 1, logged, 'A missing label is logged');
        }
    }

    @IsTest
    static void aLabelThatIsGoneSendsNothingAndLogsOneError() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            PW_MagicLinkEmailJob job = new PW_MagicLinkEmailJob(
                new List<PW_MagicLinkEmailJob.Delivery>{
                    new PW_MagicLinkEmailJob.Delivery(person.Id, '123456', 'https://example.org')
                }
            );
            job.subjectLabel = 'PW_No_Such_Label_For_This_Test';
            Test.startTest();
            System.enqueueJob(job);
            Test.stopTest();
            Assert.areEqual(0, Limits.getEmailInvocations(), 'No email is sent when a label is gone');
            Test.getEventBus().deliver();
            Assert.areEqual(
                1,
                [
                    SELECT COUNT()
                    FROM PW_Error_Log__c
                    WHERE PW_Source__c = 'PW_MagicLinkEmailJob.execute' AND PW_Severity__c = :PW_ErrorLog.SEVERITY_ERROR
                    WITH SYSTEM_MODE
                ],
                'The missing label is logged once, as an error'
            );
        }
    }

    @IsTest
    static void emptyJobDoesNothing() {
        System.runAs(runner()) {
            Test.startTest();
            System.enqueueJob(new PW_MagicLinkEmailJob(null));
            Test.stopTest();
            Test.getEventBus().deliver();
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Error_Log__c WITH SYSTEM_MODE],
                'Nothing to send, nothing logged'
            );
        }
    }
}
