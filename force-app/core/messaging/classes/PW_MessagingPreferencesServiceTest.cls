/**
 * Tests for the signed-in operations of PW_MessagingPreferencesService, from the MSG-003 scenarios
 * in score/acceptance/msg.feature: a volunteer reads and saves their notification preferences and
 * gets their private calendar link. One-click links and the calendar feed itself are tested in
 * PW_MessagingPreferencesSystemTest.
 */
@IsTest(testFor='ApexClass:PW_MessagingPreferencesService')
private class PW_MessagingPreferencesServiceTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static Contact volunteer(Boolean optedIn, String language) {
        return PW_TestDataFactory.contact()
            .put('PW_Email_Opt_In__c', optedIn)
            .put('PW_Preferred_Language__c', language)
            .insertOne();
    }

    private static PW_Identity identityOf(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static Contact reread(Id contactId) {
        return [
            SELECT
                PW_Email_Opt_In__c,
                PW_Preferred_Language__c,
                PW_Quiet_Start_Hour__c,
                PW_Quiet_End_Hour__c,
                PW_Reminder_Lead_Hours__c,
                PW_Calendar_Feed_Digest__c
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
        ];
    }

    private static PW_NotificationPreferencesDto goodAnswers() {
        PW_NotificationPreferencesDto answers = new PW_NotificationPreferencesDto();
        answers.emailOptIn = false;
        answers.remindersOn = true;
        answers.preferredChannel = 'Email';
        answers.preferredLanguage = 'es';
        answers.quietHoursStart = 22;
        answers.quietHoursEnd = 7;
        answers.reminderLeadHours = 24;
        return answers;
    }

    @IsTest
    static void getMyPreferencesReadsTheVolunteersOwn() {
        Contact ava;
        System.runAs(runner()) {
            ava = volunteer(true, 'es');
            PW_TestDataFactory.createContacts(200);
        }
        PW_NotificationPreferencesDto preferences;
        System.runAs(guestLike()) {
            Test.startTest();
            preferences = new PW_MessagingPreferencesService().getMyPreferences(identityOf(ava.Id));
            Assert.areEqual(1, Limits.getQueries(), 'getMyPreferences uses one query');
            Assert.areEqual(0, Limits.getDmlStatements(), 'getMyPreferences changes nothing');
            Test.stopTest();
        }
        Assert.isTrue(preferences.emailOptIn, 'Ava opted in to news email');
        Assert.areEqual('es', preferences.preferredLanguage, 'Ava reads Spanish');
    }

    @IsTest
    static void saveMyPreferencesSavesOnTheVolunteersContact() {
        Contact ava;
        Contact ben;
        System.runAs(runner()) {
            ava = volunteer(true, 'en_US');
            ben = volunteer(true, 'en_US');
        }
        PW_NotificationPreferencesDto saved;
        System.runAs(guestLike()) {
            saved = new PW_MessagingPreferencesService().saveMyPreferences(identityOf(ava.Id), goodAnswers());
        }
        Contact after = reread(ava.Id);
        Assert.isFalse(after.PW_Email_Opt_In__c, 'News email is off');
        Assert.areEqual('es', after.PW_Preferred_Language__c, 'The language is saved');
        Assert.areEqual(22, after.PW_Quiet_Start_Hour__c, 'Quiet hours start is saved');
        Assert.areEqual(7, after.PW_Quiet_End_Hour__c, 'Quiet hours end is saved');
        Assert.areEqual(24, after.PW_Reminder_Lead_Hours__c, 'The first reminder is saved');
        Assert.areEqual('es', saved.preferredLanguage, 'The saved preferences come back');
        Assert.isTrue(reread(ben.Id).PW_Email_Opt_In__c, 'Ben is unchanged');
    }

    @IsTest
    static void saveMyPreferencesRefusesBadAnswers() {
        Contact ava;
        System.runAs(runner()) {
            ava = volunteer(true, 'en_US');
        }
        List<PW_NotificationPreferencesDto> bad = new List<PW_NotificationPreferencesDto>();
        for (Integer i = 0; i < 5; i++) {
            bad.add(goodAnswers());
        }
        bad[0].preferredLanguage = 'klingon';
        bad[1].preferredChannel = 'Text Message';
        bad[2].quietHoursStart = 25;
        bad[3].reminderLeadHours = 0;
        bad[4].emailOptIn = null;
        bad.add(null);
        System.runAs(guestLike()) {
            for (PW_NotificationPreferencesDto answers : bad) {
                try {
                    new PW_MessagingPreferencesService().saveMyPreferences(identityOf(ava.Id), answers);
                    Assert.fail('A bad answer should be refused');
                } catch (PW_Exception.ValidationException error) {
                    Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'A bad answer is a validation error');
                }
            }
        }
        Contact after = reread(ava.Id);
        Assert.isTrue(after.PW_Email_Opt_In__c, 'Ava is unchanged');
        Assert.areEqual('en_US', after.PW_Preferred_Language__c, 'Ava\'s language is unchanged');
    }

    @IsTest
    static void signedInOperationsRefuseASessionWithoutTheSelfScope() {
        Contact ava;
        System.runAs(runner()) {
            ava = volunteer(true, 'en_US');
        }
        PW_Identity kiosk = new PW_Identity(ava.Id, PW_Identity.MODE_KIOSK, null);
        PW_MessagingPreferencesService service = new PW_MessagingPreferencesService();
        Integer refused = 0;
        System.runAs(guestLike()) {
            Test.startTest();
            for (PW_Identity identity : new List<PW_Identity>{ kiosk, null }) {
                try {
                    service.getMyCalendarFeed(identity);
                } catch (PW_Exception.NotAuthorizedException error) {
                    refused++;
                }
                try {
                    service.saveMyPreferences(identity, goodAnswers());
                } catch (PW_Exception.NotAuthorizedException error) {
                    refused++;
                }
            }
            Assert.areEqual(0, Limits.getQueries(), 'No query runs before the session is checked');
            Test.stopTest();
        }
        Assert.areEqual(4, refused, 'Every call without the self scope is refused');
    }

    @IsTest
    static void getMyCalendarFeedGivesTheSameLinkAndStoresOnlyItsDigest() {
        Contact ava;
        System.runAs(runner()) {
            ava = volunteer(true, 'en_US');
        }
        PW_CalendarFeedLinkDto first;
        PW_CalendarFeedLinkDto second;
        System.runAs(guestLike()) {
            PW_MessagingPreferencesService service = new PW_MessagingPreferencesService();
            first = service.getMyCalendarFeed(identityOf(ava.Id));
            second = service.getMyCalendarFeed(identityOf(ava.Id));
        }
        Assert.areEqual(first.feedUrl, second.feedUrl, 'Asking again gives the same link');
        Assert.areEqual(Date.today(), first.createdOn, 'The link has a date');
        String feedKey = first.feedUrl.substringAfterLast('/').removeEnd('.ics');
        String digest = reread(ava.Id).PW_Calendar_Feed_Digest__c;
        Assert.areEqual(PW_Digest.sha256Hex(feedKey), digest, 'The Contact stores the digest of the key');
        Assert.areNotEqual(feedKey, digest, 'The key itself is never stored');
    }

    @IsTest
    static void staffReadPreferencesInUserMode() {
        User casey = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
        Contact ava;
        System.runAs(casey) {
            ava = volunteer(true, 'es');
        }
        System.runAs(casey) {
            Map<Id, PW_NotificationPreferencesDto> byContact = new PW_MessagingPreferencesService()
                .preferencesOf(new Set<Id>{ ava.Id });
            Assert.areEqual('es', byContact.get(ava.Id).preferredLanguage, 'A coordinator sees the preferences');
        }
    }

    @IsTest
    static void oneClickKeysNameTheirAction() {
        System.runAs(guestLike()) {
            String secret = PW_Digest.randomUrlValue();
            Assert.areEqual(
                secret + '.c',
                PW_MessagingPreferencesService.oneClickKey(secret, 'Confirm'),
                'Confirm keys end in c'
            );
            Assert.areEqual(
                PW_Digest.sha256Hex(secret),
                PW_MessagingPreferencesService.linkDigest(secret),
                'The digest is SHA-256'
            );
            try {
                PW_MessagingPreferencesService.oneClickKey(secret, 'Delete');
                Assert.fail('An unknown action should be refused');
            } catch (PW_Exception.ValidationException error) {
                Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'An unknown action is a validation error');
            }
        }
    }
}
