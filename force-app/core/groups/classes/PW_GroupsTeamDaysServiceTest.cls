// The public team day form: Groups.requestTeamDay as the guest user, through the service and the REST endpoint.
@IsTest(testFor='ApexClass:PW_GroupsTeamDaysService, ApexClass:PW_GroupsTeamDaysForm')
private class PW_GroupsTeamDaysServiceTest {
    private static final String VALIDATION = PW_Exception.LABEL_VALIDATION;
    private static final String RATE_LIMITED = PW_Exception.LABEL_RATE_LIMITED;
    private static final String HELP_EMAIL = 'help@example.org';
    private static final String PAT = 'pat.morgan@example.com';
    private static final Integer ROOMY = 200;

    private static final PW_GroupsTeamDaysService SERVICE = new PW_GroupsTeamDaysService();

    /**
     * Stands in for Messaging.sendTemplated and records what would be sent.
     */
    private class RecordingSends implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Records the sends.
         * @param sends the sends
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Sends nothing.
         * @param asOf ignored
         * @return zero
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    /**
     * The public form, as the Portal sends it to the guest endpoint.
     */
    public class RequestTeamDayCall implements PW_ContractSupport.Call {
        public PW_TeamDayRequestInputDto request;

        /**
         * Calls Groups.requestTeamDay.
         * @return the answer
         */
        public Object call() {
            return SERVICE.requestTeamDay(request);
        }
    }

    private static RecordingSends recordSends() {
        RecordingSends sends = new RecordingSends();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', sends);
        return sends;
    }

    private static void useSettings(Integer perDay, Integer perHour, String helpEmail) {
        PW_GroupsTeamDaysForm.settingsOverride = new PW_Settings__mdt(
            PW_Team_Day_Requests_Per_Day__c = perDay,
            PW_Forms_Per_Hour__c = perHour,
            PW_Support_Email__c = helpEmail
        );
    }

    // A user with no Portwood access, like the site guest user.
    private static User guest() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_TeamDayRequestInputDto form(String email) {
        PW_TeamDayRequestInputDto request = new PW_TeamDayRequestInputDto();
        request.companyName = 'Acme Logistics';
        request.contactName = 'Pat Morgan';
        request.contactEmail = email;
        request.headcount = 12;
        request.earliestDate = Date.today().addDays(30);
        request.latestDate = Date.today().addDays(37);
        request.interests = 'Outdoor work is fine';
        return request;
    }

    private static RestResponse postForm(PW_TeamDayRequestInputDto request) {
        PW_RestTestSupport.prepare(
            '/portwood/v1/groups/requestTeamDay',
            new Map<String, Object>{ 'request' => request }
        );
        RestContext.request.remoteAddress = '203.0.113.7';
        PW_RestSupport.serve(new Map<String, Type>{ 'requestTeamDay' => RequestTeamDayCall.class });
        return RestContext.response;
    }

    // The label key the form is refused with, or null when it is accepted.
    private static String refusalOf(PW_TeamDayRequestInputDto request) {
        try {
            SERVICE.requestTeamDay(request);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static Integer requestCount() {
        return [SELECT COUNT() FROM PW_Team_Day_Request__c LIMIT 1000];
    }

    @IsTest
    static void aCompanyAsksForATeamDayFromThePublicForm() {
        RecordingSends sends = recordSends();
        useSettings(3, 30, HELP_EMAIL);
        Integer contactsBefore = [SELECT COUNT() FROM Contact LIMIT 1000];
        PW_SubmitResultDto result;
        Integer queries;
        Integer saves;
        System.runAs(guest()) {
            Test.startTest();
            result = SERVICE.requestTeamDay(form('  Pat.Morgan@Example.com '));
            queries = Limits.getQueries();
            saves = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.isTrue(queries <= 4, 'requestTeamDay should stay within 4 SOQL queries, used ' + queries);
        Assert.isTrue(saves <= 3, 'requestTeamDay should stay within 3 DML statements, used ' + saves);
        Assert.isTrue(result.accepted, 'The form should be accepted');
        Assert.areEqual(PW_GroupsTeamDaysService.RECEIVED_KEY, result.messageKey, 'The answer should be the thank-you');

        PW_Team_Day_Request__c saved = [
            SELECT
                PW_Company_Name__c,
                PW_Requester_Name__c,
                PW_Requester_Email__c,
                PW_Headcount__c,
                PW_Earliest_Date__c,
                PW_Latest_Date__c,
                PW_Interests__c,
                PW_Status__c,
                PW_Contact__c
            FROM PW_Team_Day_Request__c
            LIMIT 1
        ];
        Assert.areEqual('Acme Logistics', saved.PW_Company_Name__c, 'Company Name');
        Assert.areEqual('Pat Morgan', saved.PW_Requester_Name__c, 'Requester Name');
        Assert.areEqual(PAT, saved.PW_Requester_Email__c, 'Requester Email, trimmed and lowercase');
        Assert.areEqual(12, saved.PW_Headcount__c, 'Headcount');
        Assert.areEqual(Date.today().addDays(30), saved.PW_Earliest_Date__c, 'Earliest Date');
        Assert.areEqual(Date.today().addDays(37), saved.PW_Latest_Date__c, 'Latest Date');
        Assert.areEqual('Outdoor work is fine', saved.PW_Interests__c, 'Interests');
        Assert.areEqual('New', saved.PW_Status__c, 'Status');
        Assert.isNull(saved.PW_Contact__c, 'An unknown email should not set Requested By');
        Assert.areEqual(contactsBefore, [SELECT COUNT() FROM Contact LIMIT 1000], 'The form never makes a Contact');
        Assert.areEqual(2, [SELECT COUNT() FROM PW_Rate_Limit_Bucket__c LIMIT 10], 'Email and address are counted');

        Assert.areEqual(2, sends.sent.size(), 'The requester and the Help Email should each get one email');
        Assert.areEqual(PAT, sends.sent[0].emailAddress, 'The thank-you goes to the requester');
        Assert.areEqual('PW_Team_Day_Received', sends.sent[0].templateKey, 'Thank-you template');
        Assert.areEqual('Acme Logistics', sends.sent[0].mergeValues.get('companyName'), 'Merge value companyName');
        Assert.areEqual('12', sends.sent[0].mergeValues.get('headcount'), 'Merge value headcount');
        Assert.areEqual(HELP_EMAIL, sends.sent[1].emailAddress, 'The note goes to the Help Email');
        Assert.areEqual('PW_Team_Day_New', sends.sent[1].templateKey, 'Staff template');
        Assert.isTrue(
            sends.sent[1].mergeValues.get('teamDaysLink').endsWith(PW_GroupsTeamDaysForm.TEAM_DAYS_PATH),
            'The staff note links to the Team days screen'
        );
        Assert.areEqual(saved.Id, sends.sent[1].relatedRecordId, 'The emails relate to the request');
    }

    @IsTest
    static void noHelpEmailMeansOnlyTheRequesterIsEmailed() {
        RecordingSends sends = recordSends();
        useSettings(null, null, null);
        System.runAs(guest()) {
            SERVICE.requestTeamDay(form(PAT));
        }
        Assert.areEqual(1, sends.sent.size(), 'Without a Help Email only the requester gets an email');
    }

    @IsTest
    static void requestedByIsSetOnlyWhenExactlyOneContactHasTheEmail() {
        recordSends();
        useSettings(10, 30, null);
        Contact patContact = PW_TestDataFactory.contact().put('Email', PAT).insertOne();
        PW_TestDataFactory.contact().put('Email', 'shared@example.com').insertMany(2);
        System.runAs(guest()) {
            SERVICE.requestTeamDay(form(PAT));
            SERVICE.requestTeamDay(form('shared@example.com'));
        }
        Map<String, Id> contactByEmail = new Map<String, Id>();
        for (PW_Team_Day_Request__c saved : [
            SELECT PW_Requester_Email__c, PW_Contact__c
            FROM PW_Team_Day_Request__c
            LIMIT 10
        ]) {
            contactByEmail.put(saved.PW_Requester_Email__c, saved.PW_Contact__c);
        }
        Assert.areEqual(patContact.Id, contactByEmail.get(PAT), 'One matching Contact becomes Requested By');
        Assert.isNull(contactByEmail.get('shared@example.com'), 'Two matching Contacts leave Requested By blank');
    }

    @IsTest
    static void theAnswerIsTheSameWhetherOrNotTheEmailIsKnown() {
        recordSends();
        useSettings(10, 30, null);
        PW_TestDataFactory.contact().put('Email', PAT).insertOne();
        RestResponse known;
        String knownBody;
        RestResponse unknown;
        System.runAs(guest()) {
            known = postForm(form(PAT));
            knownBody = known.responseBody.toString();
            unknown = postForm(form('nobody.here@example.com'));
        }
        Assert.areEqual(200, known.statusCode, 'A known email is accepted');
        Assert.areEqual(200, unknown.statusCode, 'An unknown email is accepted');
        Assert.areEqual(knownBody, unknown.responseBody.toString(), 'Both answers should be the same');
        Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(knownBody);
        Assert.areEqual(new Set<String>{ 'accepted', 'messageKey' }, body.keySet(), 'Only the allow-listed fields');
    }

    @IsTest
    static void aBadFormIsRefusedAndNothingIsSaved() {
        recordSends();
        useSettings(ROOMY, ROOMY, null);
        PW_TeamDayRequestInputDto notAnEmail = form('pat at acme');
        PW_TeamDayRequestInputDto nobody = form(PAT);
        nobody.headcount = 0;
        PW_TeamDayRequestInputDto crowd = form(PAT);
        crowd.headcount = 501;
        PW_TeamDayRequestInputDto today = form(PAT);
        today.earliestDate = Date.today();
        PW_TeamDayRequestInputDto backwards = form(PAT);
        backwards.latestDate = backwards.earliestDate.addDays(-1);
        PW_TeamDayRequestInputDto tooFar = form(PAT);
        tooFar.latestDate = Date.today().addDays(366);
        PW_TeamDayRequestInputDto longName = form(PAT);
        longName.companyName = 'A'.repeat(121);
        PW_TeamDayRequestInputDto noName = form(PAT);
        noName.contactName = ' ';
        PW_TeamDayRequestInputDto longInterests = form(PAT);
        longInterests.interests = 'A'.repeat(2001);
        List<PW_TeamDayRequestInputDto> bad = new List<PW_TeamDayRequestInputDto>{
            null,
            notAnEmail,
            nobody,
            crowd,
            today,
            backwards,
            tooFar,
            longName,
            noName,
            longInterests
        };
        Integer status;
        System.runAs(guest()) {
            for (PW_TeamDayRequestInputDto request : bad) {
                Assert.areEqual(VALIDATION, refusalOf(request), 'A bad form is refused: ' + JSON.serialize(request));
            }
            status = postForm(notAnEmail).statusCode;
        }
        Assert.areEqual(400, status, 'The endpoint answers 400 for a bad email');
        Assert.areEqual(0, requestCount(), 'No Team Day Request should be saved');
    }

    @IsTest
    static void theFourthRequestInADayFromOneEmailIsRefused() {
        recordSends();
        useSettings(3, 30, null);
        RestResponse fourth;
        System.runAs(guest()) {
            for (Integer i = 0; i < 3; i++) {
                SERVICE.requestTeamDay(form(PAT));
            }
            fourth = postForm(form(PAT));
        }
        Assert.areEqual(429, fourth.statusCode, 'Past the daily limit the endpoint answers 429');
        Assert.areEqual(RATE_LIMITED, PW_RestTestSupport.labelOf(fourth), 'Past the limit is PW_Error_Rate_Limited');
        Assert.areEqual(3, requestCount(), 'The refused request should not be saved');
    }

    @IsTest
    static void tooManyFormsFromOneAddressAreRefused() {
        recordSends();
        useSettings(10, 2, null);
        RestContext.request = new RestRequest();
        RestContext.request.remoteAddress = '198.51.100.20';
        String third;
        System.runAs(guest()) {
            SERVICE.requestTeamDay(form('one@example.com'));
            SERVICE.requestTeamDay(form('two@example.com'));
            third = refusalOf(form('three@example.com'));
        }
        Assert.areEqual(RATE_LIMITED, third, 'A third form from one address within the hour is refused');
        Assert.areEqual(2, requestCount(), 'Only the first two requests should be saved');
    }
}
