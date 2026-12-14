/**
 * Tests for PW_GuestCalendarFeedResource: calendar apps get ICS text for a known feed key and a
 * labeled 404 for an unknown one, with no session.
 */
@IsTest(testFor='ApexClass:PW_GuestCalendarFeedResource')
private class PW_GuestCalendarFeedResourceTest {
    private static RestResponse get(String feedKey) {
        RestRequest request = new RestRequest();
        request.httpMethod = 'GET';
        request.requestURI = '/portwood/v1/calendar/' + feedKey;
        RestContext.request = request;
        RestContext.response = new RestResponse();
        PW_GuestCalendarFeedResource.feed();
        return RestContext.response;
    }

    @IsTest
    static void servesTheFeedForAKnownKey() {
        Contact ava;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            ava = PW_TestDataFactory.createContacts(1)[0];
        }
        User guest = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(guest) {
            String feedUrl = PW_MessagingServices.preferences()
                .newMyCalendarFeed(new PW_Identity(ava.Id, PW_Identity.MODE_MAGIC_LINK, null))
                .feedUrl;
            RestResponse response = get(feedUrl.substringAfterLast('/'));
            Assert.areEqual(200, response.statusCode, 'A known key gets the feed');
            Assert.isTrue(response.responseBody.toString().startsWith('BEGIN:VCALENDAR'), 'The feed is ICS text');
            Assert.areEqual(
                'text/calendar; charset=utf-8',
                response.headers.get('Content-Type'),
                'The feed is served as a calendar'
            );
        }
    }

    @IsTest
    static void answersNotFoundForAnUnknownKey() {
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            RestResponse response = get(PW_Digest.randomHex() + '.ics');
            Assert.areEqual(404, response.statusCode, 'An unknown key is not found');
            Map<String, Object> body = (Map<String, Object>) JSON.deserializeUntyped(response.responseBody.toString());
            Assert.areEqual('PW_Error_Not_Found', body.get('labelKey'), 'The answer names the label');
        }
    }

    @IsTest
    static void answersLabeledErrors() {
        PW_ServiceRegistry.setOverride('PW_MessagingPreferencesService', new PW_MessagingPreferencesServiceStub());
        RestResponse response;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            response = get('anything');
        }
        Assert.areEqual(501, response.statusCode, 'A part not built yet answers 501');
        RestContext.request = null;
        PW_GuestCalendarFeedResource.feed();
        Assert.areEqual(500, RestContext.response.statusCode, 'An unexpected error answers 500');
        Assert.isFalse(
            RestContext.response.responseBody.toString().contains('Exception'),
            'No technical detail leaves the org'
        );
    }
}
