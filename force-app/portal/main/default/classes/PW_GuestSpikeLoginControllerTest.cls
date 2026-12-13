/**
 * SPIKE ONLY tests for PW_GuestSpikeLoginController. Site.login cannot succeed in a test, so
 * these tests cover input checks and the failure path; the success path is covered by the
 * Playwright large org mode check in tests/spike.
 */
@IsTest
private class PW_GuestSpikeLoginControllerTest {
    private static User siteGuest() {
        return [SELECT Id FROM User WHERE UserType = 'Guest' AND Profile.Name = 'PW_Volunteer_Portal Profile' LIMIT 1];
    }

    private static void prepareRest() {
        RestContext.request = new RestRequest();
        RestContext.response = new RestResponse();
    }

    @IsTest
    static void missingOrOversizedInputIsABadRequest() {
        System.runAs(siteGuest()) {
            List<List<String>> inputs = new List<List<String>>{
                new List<String>{ '', 'x' },
                new List<String>{ 'someone@example.org', '' },
                new List<String>{ 'a'.repeat(81), 'x' },
                new List<String>{ 'someone@example.org', 'p'.repeat(129) }
            };
            Test.startTest();
            for (List<String> input : inputs) {
                prepareRest();
                PW_GuestSpikeLoginController.LoginResultDto result = PW_GuestSpikeLoginController.login(input[0], input[1]);
                Assert.isFalse(result.ok, 'Bad input never signs in.');
                Assert.isNull(result.redirectUrl, 'Bad input gets no redirect.');
                Assert.areEqual(400, RestContext.response.statusCode, 'Bad input is a 400.');
            }
            Test.stopTest();
        }
    }

    @IsTest
    static void wrongCredentialsAreRefused() {
        System.runAs(siteGuest()) {
            prepareRest();
            Test.startTest();
            PW_GuestSpikeLoginController.LoginResultDto result = PW_GuestSpikeLoginController.login(
                'nobody@example.org.invalid',
                'not-the-right-one'
            );
            Test.stopTest();

            Assert.isFalse(result.ok, 'Wrong credentials never sign in.');
            Assert.areEqual(401, RestContext.response.statusCode, 'Wrong credentials are a 401.');
        }
    }

    @IsTest
    static void aStartedSessionReturnsItsRedirect() {
        System.runAs(siteGuest()) {
            prepareRest();
            Test.startTest();
            PW_GuestSpikeLoginController.LoginResultDto result = PW_GuestSpikeLoginController.toResult(
                new PageReference('/secur/frontdoor.jsp')
            );
            Test.stopTest();

            Assert.isTrue(result.ok, 'A started session signs in.');
            Assert.areEqual('/secur/frontdoor.jsp', result.redirectUrl, 'The redirect starts the site session.');
        }
    }
}
