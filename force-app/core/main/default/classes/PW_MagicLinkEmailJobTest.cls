/**
 * Tests for PW_MagicLinkEmailJob.
 */
@IsTest(testFor='ApexClass:PW_MagicLinkEmailJob')
private class PW_MagicLinkEmailJobTest {
    private static final String PORTAL = 'https://example.org/volunteer';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_LoginChallengeDomain.Issued issued() {
        PW_LoginChallengeDomain.Issued result = new PW_LoginChallengeDomain.Issued();
        result.code = '01234567';
        result.linkValue = 'abc';
        return result;
    }

    private static String digestOf(String email) {
        return PW_Digest.sha256Hex(PW_Digest.normalizeEmail(email));
    }

    private static List<PW_Error_Log__c> logs() {
        return [
            SELECT PW_Message__c, PW_Severity__c
            FROM PW_Error_Log__c
            WHERE PW_Source__c = 'PW_MagicLinkEmailJob.execute'
            WITH SYSTEM_MODE
            LIMIT 100
        ];
    }

    // The daily send count is spread over several rows (PW_SharedLimit): their sum.
    private static Integer sentToday() {
        List<String> digests = PW_SharedLimit.digests(PW_MagicLinkEmailJob.DAILY_SEND_KEY);
        Integer total = 0;
        for (PW_Rate_Limit_Bucket__c bucket : [
            SELECT PW_Count__c
            FROM PW_Rate_Limit_Bucket__c
            WHERE PW_Bucket_Digest__c IN :digests
            WITH SYSTEM_MODE
        ]) {
            total += bucket.PW_Count__c.intValue();
        }
        return total;
    }

    @IsTest
    static void buildsOneEmailPerDeliveryToTheAddressNotTheRecord() {
        System.runAs(runner()) {
            PW_MagicLinkService.portalUrlOverride = PORTAL;
            List<Contact> contacts = PW_TestDataFactory.createContacts(200);
            List<PW_MagicLinkEmailJob.Delivery> deliveries = new List<PW_MagicLinkEmailJob.Delivery>();
            for (Contact person : contacts) {
                deliveries.add(new PW_MagicLinkEmailJob.Delivery(person.Id, digestOf(person.Email), issued()));
            }
            Test.startTest();
            List<Messaging.SingleEmailMessage> messages = new PW_MagicLinkEmailJob(deliveries)
                .buildMessages('Subject', 'Code {0} link {1} minutes {2}');
            Assert.areEqual(1, Limits.getQueries(), 'One query reads every address');
            Test.stopTest();
            Assert.areEqual(200, messages.size(), 'One email per delivery');
            Assert.areEqual(
                new List<String>{ PW_Digest.normalizeEmail(contacts[0].Email) },
                messages[0].getToAddresses(),
                'The email goes to the Contact\'s address'
            );
            Assert.isNull(
                messages[0].getTargetObjectId(),
                'No target record: the guest user who sends it cannot see Contacts'
            );
            Assert.areEqual(
                'Code 0123 4567 link ' + PORTAL + '/sign-in#link=abc minutes ' + PW_MagicLinkService.CHALLENGE_MINUTES,
                messages[0].getPlainTextBody(),
                'The body fills in the code in two groups of 4, the portal link, and minutes'
            );
            Assert.isFalse(messages[0].getSaveAsActivity(), 'Sign-in emails are not saved as activities');
        }
    }

    @IsTest
    static void skipsAContactWhoseAddressNoLongerMatches() {
        System.runAs(runner()) {
            PW_MagicLinkService.portalUrlOverride = PORTAL;
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            List<PW_MagicLinkEmailJob.Delivery> deliveries = new List<PW_MagicLinkEmailJob.Delivery>{
                new PW_MagicLinkEmailJob.Delivery(person.Id, digestOf('someone.else@example.org'), issued()),
                new PW_MagicLinkEmailJob.Delivery(null, digestOf(person.Email), issued())
            };
            Assert.isTrue(
                new PW_MagicLinkEmailJob(deliveries).buildMessages('S', '{0} {1} {2}').isEmpty(),
                'A changed address or a missing Contact gets no email'
            );
        }
    }

    @IsTest
    static void sendsAndCountsAgainstTheDailyCap() {
        System.runAs(runner()) {
            PW_MagicLinkService.portalUrlOverride = PORTAL;
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            // Tests use the org's real daily email allowance; a busy scratch org may have none left.
            Boolean orgHasAllowance = true;
            try {
                Messaging.reserveSingleEmailCapacity(1);
            } catch (System.HandledException error) {
                orgHasAllowance = false;
            }
            Test.startTest();
            System.enqueueJob(
                new PW_MagicLinkEmailJob(
                    new List<PW_MagicLinkEmailJob.Delivery>{
                        new PW_MagicLinkEmailJob.Delivery(person.Id, digestOf(person.Email), issued())
                    }
                )
            );
            Test.stopTest();
            Test.getEventBus().deliver();
            Boolean labelsExist = PW_Exception.labelOrNull(PW_MagicLinkEmailJob.SUBJECT_LABEL) != null;
            Assert.areEqual(labelsExist ? 1 : 0, sentToday(), 'A sent email counts against the daily cap');
            List<PW_Error_Log__c> written = logs();
            if (labelsExist && orgHasAllowance) {
                Assert.areEqual(0, written.size(), 'Nothing is logged when the email is sent');
            } else {
                Assert.areEqual(1, written.size(), 'A missing label or a used-up org allowance is logged once');
            }
        }
    }

    @IsTest
    static void stopsAtTheDailyCapAndLogsAWarning() {
        System.runAs(runner()) {
            PW_MagicLinkService.portalUrlOverride = PORTAL;
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex(
                            PW_MagicLinkEmailJob.DAILY_SEND_KEY
                        ),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now().addHours(-1),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => 1000000
                    }
                }
            );
            Test.startTest();
            System.enqueueJob(
                new PW_MagicLinkEmailJob(
                    new List<PW_MagicLinkEmailJob.Delivery>{
                        new PW_MagicLinkEmailJob.Delivery(person.Id, digestOf(person.Email), issued())
                    }
                )
            );
            Test.stopTest();
            Test.getEventBus().deliver();
            if (PW_Exception.labelOrNull(PW_MagicLinkEmailJob.SUBJECT_LABEL) == null) {
                return;
            }
            List<PW_Error_Log__c> written = logs();
            Assert.areEqual(1, written.size(), 'Reaching the cap is logged once');
            Assert.areEqual(PW_ErrorLog.SEVERITY_WARNING, written[0].PW_Severity__c, 'As a warning');
            Assert.isTrue(
                written[0].PW_Message__c.contains('per Day'),
                'Naming the setting: ' + written[0].PW_Message__c
            );
        }
    }

    @IsTest
    static void anEmailThePlatformRefusesIsLoggedNotThrown() {
        System.runAs(runner()) {
            Messaging.SingleEmailMessage noRecipient = new Messaging.SingleEmailMessage();
            noRecipient.setSubject('Sign in');
            noRecipient.setPlainTextBody('Sign in');
            Test.startTest();
            PW_MagicLinkEmailJob.send(new List<Messaging.SingleEmailMessage>{ noRecipient });
            Test.stopTest();
            Test.getEventBus().deliver();
            Integer logged = 0;
            for (PW_Error_Log__c log : logs()) {
                logged += log.PW_Message__c.contains('could not be sent') ? 1 : 0;
            }
            Assert.areEqual(1, logged, 'The refused email is logged as a warning');
        }
    }

    @IsTest
    static void unknownPortalAddressSendsNothingAndLogsAnError() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            PW_MagicLinkService.portalUrlOverride = '';
            Test.startTest();
            System.enqueueJob(
                new PW_MagicLinkEmailJob(
                    new List<PW_MagicLinkEmailJob.Delivery>{
                        new PW_MagicLinkEmailJob.Delivery(person.Id, digestOf(person.Email), issued())
                    }
                )
            );
            Test.stopTest();
            Test.getEventBus().deliver();
            Integer logged = 0;
            for (PW_Error_Log__c log : logs()) {
                logged += log.PW_Message__c.contains('portal address is unknown') ? 1 : 0;
            }
            Assert.areEqual(1, logged, 'The missing portal address is logged, and nothing is sent');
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
                        new PW_MagicLinkEmailJob.Delivery(person.Id, digestOf(person.Email), issued())
                    }
                )
            );
            Test.stopTest();
            Assert.areEqual(0, Limits.getEmailInvocations(), 'No email is sent without its labels');
            Test.getEventBus().deliver();
            Boolean labelsExist = PW_Exception.labelOrNull(PW_MagicLinkEmailJob.SUBJECT_LABEL) != null;
            Integer logged = 0;
            for (PW_Error_Log__c log : logs()) {
                logged += log.PW_Message__c.contains('labels are missing') ? 1 : 0;
            }
            Assert.areEqual(labelsExist ? 0 : 1, logged, 'A missing label is logged');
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
