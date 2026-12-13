/**
 * Guest tests for the portal half of the Recognition Views part (REC-002), called the way the
 * portal calls them: through PW_GuestRecognitionResource with a real portal session, as a user with
 * no object permissions. Covers the signed-in volunteer's recognition, the opt-in leaderboard, the
 * leaderboard choice, and refusals for missing, expired, revoked, forged, and kiosk sessions.
 */
@IsTest(testFor='ApexClass:PW_RecognitionViewsSystem, ApexClass:PW_RecognitionViewsService')
private class PW_RecognitionViewsSystemTest {
    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static Contact volunteer(String fullName, Decimal yearHours, Boolean shown) {
        return PW_TestDataFactory.contact()
            .put('FirstName', fullName.substringBefore(' '))
            .put('LastName', fullName.substringAfter(' '))
            .put('PW_Hours_This_Year__c', yearHours)
            .put('PW_Lifetime_Hours__c', yearHours * 3)
            .put('PW_Leaderboard_Opt_In__c', shown)
            .insertOne();
    }

    /**
     * Saves a portal session for a Contact and returns its raw key, as the sign-in flow would.
     * @param person the Contact, read with its Email
     * @param extra field values that override the defaults
     * @return the session key the browser would hold
     */
    private static String sessionFor(Contact person, Map<Schema.SObjectField, Object> extra) {
        String key = PW_Digest.randomUrlValue();
        Map<Schema.SObjectField, Object> row = new Map<Schema.SObjectField, Object>{
            PW_Portal_Session__c.PW_Contact__c => person.Id,
            PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(key),
            PW_Portal_Session__c.PW_Issued_Contact_Id__c => String.valueOf(person.Id),
            PW_Portal_Session__c.PW_Email_Digest__c => PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email)),
            PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_MAGIC_LINK,
            PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addDays(1)
        };
        row.putAll(extra);
        PW_TestDataFactory.createPortalSessions(new List<Map<Schema.SObjectField, Object>>{ row });
        return key;
    }

    private static String sessionFor(Contact person) {
        return sessionFor(person, new Map<Schema.SObjectField, Object>());
    }

    private static RestResponse post(String operation, Map<String, Object> body) {
        PW_RestTestSupport.prepare('/portwood/v1/recognition/' + operation, body);
        PW_GuestRecognitionResource.handle();
        return RestContext.response;
    }

    private static Object answer(RestResponse response) {
        return JSON.deserializeUntyped(response.responseBody.toString());
    }

    private static Boolean shownOnLeaderboard(Id contactId) {
        return [SELECT PW_Leaderboard_Opt_In__c FROM Contact WHERE Id = :contactId WITH SYSTEM_MODE]
        .PW_Leaderboard_Opt_In__c;
    }

    @IsTest
    static void getMyRecognitionShowsOnlyTheSignedInVolunteer() {
        PW_IdentityResolver.modeOverride = PW_IdentityResolver.MODE_SMALL;
        Contact ana = volunteer('Ana Ruiz', 20, false);
        Contact ben = volunteer('Ben Cole', 20, false);
        PW_Milestone__c fifty = PW_TestDataFactoryRecognition.milestone().put('Name', '50 Hours').insertOne();
        PW_TestDataFactoryRecognition.volunteerMilestone().withContact(ana.Id).withMilestone(fifty.Id).insertOne();
        PW_Badge__c half = PW_TestDataFactoryRecognition.badge().put('Name', 'Half Century').insertOne();
        PW_Badge__c century = PW_TestDataFactoryRecognition.badge().put('Name', 'Century').insertOne();
        PW_Badge__c staffOnly = PW_TestDataFactoryRecognition.badge().put('PW_Show_On_Portal__c', false).insertOne();
        PW_TestDataFactoryRecognition.volunteerBadge().withContact(ana.Id).withBadge(half.Id).insertOne();
        PW_TestDataFactoryRecognition.volunteerBadge().withContact(ana.Id).withBadge(staffOnly.Id).insertOne();
        PW_TestDataFactoryRecognition.volunteerBadge().withContact(ben.Id).withBadge(century.Id).insertOne();
        String key = sessionFor(ana);

        System.runAs(guestLike()) {
            Test.startTest();
            RestResponse response = post('getMyRecognition', new Map<String, Object>{ 'session' => key });
            Test.stopTest();
            Assert.areEqual(200, response.statusCode, response.responseBody.toString());
            PW_RecognitionSummaryDto summary = (PW_RecognitionSummaryDto) JSON.deserialize(
                response.responseBody.toString(),
                PW_RecognitionSummaryDto.class
            );
            Assert.areEqual(ana.Id, summary.contactId, 'Ana\'s own recognition');
            Assert.areEqual(1, summary.milestones.size(), 'Ana\'s milestone');
            Assert.areEqual('50 Hours', summary.milestones[0].name, 'The 50 Hours milestone');
            Assert.areEqual(1, summary.badges.size(), 'Only Ana\'s portal badge');
            Assert.areEqual('Half Century', summary.badges[0].name, 'Nothing of Ben\'s, nothing staff-only');
        }
    }

    @IsTest
    static void theLeaderboardListsOnlyPeopleWhoChoseToBeShown() {
        PW_IdentityResolver.modeOverride = PW_IdentityResolver.MODE_SMALL;
        PW_RecognitionViewsService.leaderboardOnOverride = true;
        Contact ana = volunteer('Ana Ruiz', 40, true);
        Contact ben = volunteer('Ben Cole', 75, true);
        volunteer('Cara Diaz', 90, false);
        volunteer('Dev Shah', 20, true);
        PW_TestDataFactoryRecognition.volunteerBadge().withContact(ben.Id).insertMany(2);
        String key = sessionFor(ana);

        System.runAs(guestLike()) {
            Test.startTest();
            RestResponse response = post(
                'getLeaderboard',
                new Map<String, Object>{ 'session' => key, 'scope' => 'ThisYear' }
            );
            Test.stopTest();
            Assert.areEqual(200, response.statusCode, response.responseBody.toString());
            String body = response.responseBody.toString();
            List<PW_LeaderboardEntryDto> entries = (List<PW_LeaderboardEntryDto>) JSON.deserialize(
                body,
                List<PW_LeaderboardEntryDto>.class
            );
            Assert.areEqual(3, entries.size(), 'Cara chose Hidden');
            Assert.areEqual('Ben C.', entries[0].displayName, 'Most hours first');
            Assert.areEqual(1, entries[0].rank, 'Ben is first');
            Assert.areEqual(75, entries[0].hours, 'Hours this year');
            Assert.areEqual(2, entries[0].badges, 'Ben has two badges');
            Assert.areEqual('Ana R.', entries[1].displayName, 'Ana is second');
            Assert.isTrue(entries[1].isMe, 'Only Ana is marked as me');
            Assert.isFalse(entries[0].isMe || entries[2].isMe, 'Nobody else is me');
            Assert.areEqual('Dev S.', entries[2].displayName, 'Dev is third');
            Assert.isFalse(
                body.contains('Cara') || body.contains('Ruiz') || body.contains(ana.Id),
                'No hidden name, last name, or Id'
            );
            Assert.isFalse(body.contains('@'), 'No email address');
        }
    }

    @IsTest
    static void theAllTimeLeaderboardRanksByLifetimeHours() {
        PW_IdentityResolver.modeOverride = PW_IdentityResolver.MODE_SMALL;
        PW_RecognitionViewsService.leaderboardOnOverride = true;
        Contact ana = volunteer('Ana Ruiz', 100, true);
        volunteer('Ben Cole', 100, true);
        String key = sessionFor(ana);
        System.runAs(guestLike()) {
            RestResponse response = post(
                'getLeaderboard',
                new Map<String, Object>{ 'session' => key, 'scope' => 'AllTime' }
            );
            List<PW_LeaderboardEntryDto> entries = (List<PW_LeaderboardEntryDto>) JSON.deserialize(
                response.responseBody.toString(),
                List<PW_LeaderboardEntryDto>.class
            );
            Assert.areEqual(2, entries.size(), 'Both are shown');
            Assert.areEqual(300, entries[0].hours, 'Lifetime hours');
            Assert.areEqual(1, entries[1].rank, 'Equal hours share a rank');
        }
    }

    @IsTest
    static void theLeaderboardIsRefusedWhenTurnedOff() {
        PW_IdentityResolver.modeOverride = PW_IdentityResolver.MODE_SMALL;
        PW_RecognitionViewsService.leaderboardOnOverride = false;
        String key = sessionFor(volunteer('Ana Ruiz', 10, true));
        System.runAs(guestLike()) {
            RestResponse response = post('getLeaderboard', new Map<String, Object>{ 'session' => key });
            Assert.areEqual(400, response.statusCode, 'Refused');
            Assert.areEqual('PW_Error_Feature_Off', PW_RestTestSupport.labelOf(response), 'The feature is off');
        }
    }

    @IsTest
    static void aVolunteerChangesOnlyTheirOwnLeaderboardChoice() {
        PW_IdentityResolver.modeOverride = PW_IdentityResolver.MODE_SMALL;
        Contact ana = volunteer('Ana Ruiz', 10, false);
        Contact ben = volunteer('Ben Cole', 10, true);
        String key = sessionFor(ana);
        System.runAs(guestLike()) {
            RestResponse sneaky = post(
                'setLeaderboardChoice',
                new Map<String, Object>{ 'session' => key, 'choice' => 'Hidden', 'contactId' => ben.Id }
            );
            Assert.areEqual(400, sneaky.statusCode, 'A body with an extra field is refused');
            RestResponse bad = post(
                'setLeaderboardChoice',
                new Map<String, Object>{ 'session' => key, 'choice' => 'Maybe' }
            );
            Assert.areEqual('PW_Error_Validation', PW_RestTestSupport.labelOf(bad), 'Only Shown or Hidden');
            RestResponse response = post(
                'setLeaderboardChoice',
                new Map<String, Object>{ 'session' => key, 'choice' => 'Shown' }
            );
            Assert.areEqual(200, response.statusCode, response.responseBody.toString());
            Assert.areEqual('Shown', answer(response), 'The saved choice');
        }
        Assert.isTrue(shownOnLeaderboard(ana.Id), 'Ana is now shown');
        Assert.isTrue(shownOnLeaderboard(ben.Id), 'Ben is unchanged');
    }

    @IsTest
    static void everyOperationRefusesABadSessionBeforeAnyQuery() {
        PW_IdentityResolver.modeOverride = PW_IdentityResolver.MODE_SMALL;
        PW_RecognitionViewsService.leaderboardOnOverride = true;
        Contact ana = volunteer('Ana Ruiz', 10, true);
        List<String> keys = new List<String>{
            null,
            '',
            PW_Digest.randomUrlValue(),
            sessionFor(
                ana,
                new Map<Schema.SObjectField, Object>{
                    PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addMinutes(-1)
                }
            ),
            sessionFor(ana, new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Revoked__c => true }),
            sessionFor(
                ana,
                new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_KIOSK }
            )
        };
        System.runAs(guestLike()) {
            for (String key : keys) {
                for (
                    String operation : new List<String>{ 'getMyRecognition', 'getLeaderboard', 'setLeaderboardChoice' }
                ) {
                    Map<String, Object> body = new Map<String, Object>{ 'session' => key };
                    if (operation == 'setLeaderboardChoice') {
                        body.put('choice', 'Hidden');
                    }
                    Integer before = Limits.getQueries();
                    RestResponse response = post(operation, body);
                    Assert.areEqual(401, response.statusCode, operation + ' must refuse this session');
                    Assert.isTrue(Limits.getQueries() - before <= 1, operation + ' runs only the session lookup');
                }
            }
        }
        Assert.isTrue(shownOnLeaderboard(ana.Id), 'Ana\'s choice is unchanged');
    }

    @IsTest
    static void theServiceRefusesAnIdentityWithoutTheSelfScope() {
        Contact ana = volunteer('Ana Ruiz', 10, true);
        PW_Identity kiosk = new PW_Identity(ana.Id, PW_Identity.MODE_KIOSK, null);
        System.runAs(guestLike()) {
            for (PW_Identity identity : new List<PW_Identity>{ kiosk, null }) {
                try {
                    PW_RecognitionServices.views().getMyRecognition(identity);
                    Assert.fail('Only a signed-in volunteer may read recognition');
                } catch (PW_Exception.NotAuthorizedException error) {
                    Assert.areEqual('PW_Error_Not_Authorized', error.getLabelKey(), 'Refused as not authorized');
                }
            }
        }
    }

    @IsTest
    static void displayNameIsFirstNameAndLastInitial() {
        System.runAs(guestLike()) {
            Assert.areEqual('Ana R.', PW_RecognitionViewsSystem.displayName(' Ana ', 'ruiz'), 'First name and initial');
            Assert.areEqual('R.', PW_RecognitionViewsSystem.displayName(null, 'Ruiz'), 'Initial only');
            Assert.areEqual('Ana', PW_RecognitionViewsSystem.displayName('Ana', null), 'First name only');
        }
    }
}
