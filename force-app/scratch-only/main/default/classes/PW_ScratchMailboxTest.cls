/**
 * Tests the scratch-org mailbox (MSG-014): it keeps Portwood email as Scratch Mail records only
 * while its switch is on, the outlet uses it only in a scratch org, and only a user with Modify All
 * Data may flip the switch or take mail.
 */
@IsTest(testFor='ApexClass:PW_ScratchMailbox')
private class PW_ScratchMailboxTest {
    private static final Integer MANY = 200;
    private static final String AVA_ADDRESS = 'ava.reed@example.com';

    /**
     * The test's own user.
     * @return an admin with Modify All Data
     */
    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Integer call(String method, String body, Map<String, String> params) {
        RestRequest request = new RestRequest();
        request.requestURI = '/services/apexrest/portwood/scratch/mailbox';
        request.httpMethod = method;
        request.requestBody = Blob.valueOf(body ?? '');
        request.params.putAll(params ?? new Map<String, String>());
        RestContext.request = request;
        RestContext.response = new RestResponse();
        if (method == 'POST') {
            PW_ScratchMailbox.setSwitch();
        } else {
            PW_ScratchMailbox.take();
        }
        return RestContext.response.statusCode;
    }

    private static Map<String, Object> answer() {
        return (Map<String, Object>) JSON.deserializeUntyped(RestContext.response.responseBody.toString());
    }

    private static Messaging.SingleEmailMessage email(String address, String body) {
        Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
        message.setToAddresses(new List<String>{ address });
        message.setSubject('Your sign-in code');
        message.setPlainTextBody(body);
        return message;
    }

    private static Integer kept() {
        return [SELECT COUNT() FROM PW_Scratch_Mail__c WITH SYSTEM_MODE LIMIT 1000];
    }

    @IsTest
    static void isOffUntilTheAdminSwitchesItOn() {
        PW_ScratchMailbox mailbox = new PW_ScratchMailbox();
        Boolean before;
        Integer onStatus;
        Boolean during;
        Integer offStatus;
        Boolean after;
        System.runAs(admin()) {
            Test.startTest();
            before = mailbox.isOn();
            onStatus = call('POST', '{"on": true}', null);
            during = mailbox.isOn();
            offStatus = call('POST', '{"on": false}', null);
            after = mailbox.isOn();
            Test.stopTest();
        }
        Assert.isFalse(before, 'The mailbox is off by default');
        Assert.areEqual(200, onStatus, 'The admin switches it on');
        Assert.isTrue(during, 'It keeps mail while on');
        Assert.areEqual(200, offStatus, 'The admin switches it off');
        Assert.isFalse(after, 'It sends again once off');
    }

    @IsTest
    static void refusesASwitchThatIsNotTrueOrFalse() {
        Integer status;
        System.runAs(admin()) {
            status = call('POST', '{"on": "yes"}', null);
        }
        Assert.areEqual(400, status, 'Only true or false is taken');
        Assert.isFalse(new PW_ScratchMailbox().isOn(), 'The switch did not change');
    }

    @IsTest
    static void keepsAWaveOfTwoHundredInOneSave() {
        List<Messaging.SingleEmailMessage> messages = new List<Messaging.SingleEmailMessage>();
        for (Integer index = 0; index < MANY; index++) {
            messages.add(email('Volunteer' + index + '@Example.com', 'Hello ' + index));
        }
        Integer statements;
        System.runAs(admin()) {
            Test.startTest();
            new PW_ScratchMailbox().keep(messages);
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(1, statements, 'One save for the whole wave');
        Assert.areEqual(MANY, kept(), 'Every message is kept');
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Scratch_Mail__c WHERE PW_To__c = 'volunteer7@example.com' WITH SYSTEM_MODE],
            'Addresses are kept in lower case'
        );
    }

    @IsTest
    static void keepsMailSentToAContactUnderTheContactsAddress() {
        Contact ava = PW_TestDataFactory.contact().put('Email', AVA_ADDRESS).insertOne();
        Messaging.SingleEmailMessage message = new Messaging.SingleEmailMessage();
        message.setTargetObjectId(ava.Id);
        message.setSubject('A reply');
        message.setPlainTextBody('Thanks');
        System.runAs(admin()) {
            new PW_ScratchMailbox().keep(new List<Messaging.SingleEmailMessage>{ message });
        }
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Scratch_Mail__c WHERE PW_To__c = :AVA_ADDRESS WITH SYSTEM_MODE],
            'The mail is kept under the Contact address'
        );
    }

    @IsTest
    static void takesTheNewestMailAndDeletesIt() {
        Integer status;
        Map<String, Object> body;
        Integer missing;
        Integer blank;
        System.runAs(admin()) {
            new PW_ScratchMailbox()
                .keep(new List<Messaging.SingleEmailMessage>{ email(AVA_ADDRESS, 'Code 1234 5678') });
            Test.startTest();
            status = call('DELETE', null, new Map<String, String>{ 'to' => 'Ava.Reed@example.com' });
            body = answer();
            missing = call('DELETE', null, new Map<String, String>{ 'to' => AVA_ADDRESS });
            blank = call('DELETE', null, null);
            Test.stopTest();
        }
        Assert.areEqual(200, status, 'The admin takes the mail');
        Assert.areEqual('Code 1234 5678', body.get('body'), 'The answer holds the body');
        Assert.areEqual(0, kept(), 'The mail is deleted once taken');
        Assert.areEqual(404, missing, 'No mail left for that address');
        Assert.areEqual(400, blank, 'An address is needed');
    }

    @IsTest
    static void aUserWithoutModifyAllDataGets403() {
        User staff = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(admin()) {
            new PW_ScratchMailbox().keep(new List<Messaging.SingleEmailMessage>{ email(AVA_ADDRESS, 'Hello') });
        }
        Integer switchStatus;
        Integer takeStatus;
        Test.startTest();
        System.runAs(staff) {
            switchStatus = call('POST', '{"on": true}', null);
            takeStatus = call('DELETE', null, new Map<String, String>{ 'to' => AVA_ADDRESS });
        }
        Test.stopTest();
        Assert.areEqual(403, switchStatus, 'No Modify All Data, no switch');
        Assert.areEqual(403, takeStatus, 'No Modify All Data, no mail');
        Assert.isFalse(new PW_ScratchMailbox().isOn(), 'The switch did not change');
        Assert.areEqual(1, kept(), 'The mail is still there');
    }

    @IsTest
    static void theOutletUsesTheMailboxOnlyInAScratchOrg() {
        Integer sentInProduction;
        Integer keptInProduction;
        Integer sentInScratch;
        System.runAs(admin()) {
            call('POST', '{"on": true}', null);
            Test.startTest();
            PW_EmailOutlet.scratchOrg = false;
            PW_EmailOutlet.send(new List<Messaging.SingleEmailMessage>{ email(AVA_ADDRESS, 'Hello') });
            sentInProduction = Limits.getEmailInvocations();
            keptInProduction = kept();
            PW_EmailOutlet.scratchOrg = true;
            PW_EmailOutlet.send(new List<Messaging.SingleEmailMessage>{ email(AVA_ADDRESS, 'Hello') });
            sentInScratch = Limits.getEmailInvocations() - sentInProduction;
            Test.stopTest();
        }
        Assert.areEqual(1, sentInProduction, 'Outside a scratch org the email goes out, mailbox on or not');
        Assert.areEqual(0, keptInProduction, 'Outside a scratch org nothing is kept');
        Assert.areEqual(0, sentInScratch, 'In a scratch org with the mailbox on, nothing goes out');
        Assert.areEqual(1, kept(), 'The scratch mailbox kept it');
    }
}
