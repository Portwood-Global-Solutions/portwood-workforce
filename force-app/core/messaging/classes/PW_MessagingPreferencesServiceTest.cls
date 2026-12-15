/**
 * Tests for the signed-in operations of PW_MessagingPreferencesService, from the MSG-003 scenarios
 * in score/acceptance/msg.feature: a volunteer reads and saves their notification preferences and
 * turns their private calendar link on, gets a new one, or turns it off. One-click links and the calendar feed itself are tested in
 * PW_MessagingPreferencesSystemTest.
 */
@IsTest(testFor='ApexClass:PW_MessagingPreferencesService, ApexClass:PW_MessagingPreferencesFeed')
private class PW_MessagingPreferencesServiceTest {
    private static User adminUser;

    // A54: a factory user who holds PW_Admin, never the org's own user.
    private static User runner() {
        if (adminUser == null) {
            adminUser = PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
        }
        return adminUser;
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
                PW_Calendar_Feed_Digest__c,
                PW_Calendar_Feed_Made_On__c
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
                    service.newMyCalendarFeed(identity);
                } catch (PW_Exception.NotAuthorizedException error) {
                    refused++;
                }
                try {
                    service.turnOffMyCalendarFeed(identity);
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
        Assert.areEqual(8, refused, 'Every call without the self scope is refused');
    }

    @IsTest
    static void newMyCalendarFeedMakesARandomKeyShownOnceAndStoresOnlyItsDigest() {
        Contact ava;
        System.runAs(runner()) {
            ava = volunteer(true, 'en_US');
        }
        PW_CalendarFeedLinkDto first;
        PW_CalendarFeedLinkDto second;
        PW_CalendarFeedLinkDto status;
        Date today;
        System.runAs(guestLike()) {
            PW_MessagingPreferencesService service = new PW_MessagingPreferencesService();
            // The volunteer's own today, in the running user's time zone.
            today = Date.today();
            Test.startTest();
            first = service.newMyCalendarFeed(identityOf(ava.Id));
            Assert.isTrue(Limits.getQueries() <= 1, 'newMyCalendarFeed: 1 SOQL (A57: no portal address read)');
            Assert.isTrue(Limits.getDmlStatements() <= 1, 'newMyCalendarFeed: 1 DML');
            second = service.newMyCalendarFeed(identityOf(ava.Id));
            status = service.getMyCalendarFeed(identityOf(ava.Id));
            Test.stopTest();
        }
        String firstKey = first.feedPath.substringAfterLast('/').removeEnd('.ics');
        String secondKey = second.feedPath.substringAfterLast('/').removeEnd('.ics');
        Assert.isTrue(
            PW_Digest.isUrlValue(firstKey) && PW_Digest.isUrlValue(secondKey),
            'Keys are 43 base64url characters'
        );
        Assert.areNotEqual(firstKey, secondKey, 'A new link has a new key');
        Assert.isTrue(first.feedOn && second.feedOn, 'A new link is on');
        Assert.areEqual(today, second.createdOn, 'The link has the day it was made');
        Contact saved = reread(ava.Id);
        Assert.areEqual(
            PW_Digest.sha256Hex(secondKey),
            saved.PW_Calendar_Feed_Digest__c,
            'Only the newest key\'s digest is stored'
        );
        Assert.areEqual(today, saved.PW_Calendar_Feed_Made_On__c, 'The day is stored');
        Assert.isTrue(status.feedOn, 'Reading the status says the link is on');
        Assert.isNull(status.feedPath, 'The link is never shown again');
        Assert.isNull(status.feedUrl, 'feedUrl is never filled (A57)');
        Assert.areEqual(today, status.createdOn, 'The status carries the stored day');
    }

    @IsTest
    static void newMyCalendarFeedAnswersAPathUnderTheSiteApiPathNotAnAddress() {
        Contact ava;
        System.runAs(runner()) {
            ava = volunteer(true, 'en_US');
        }
        PW_CalendarFeedLinkDto link;
        System.runAs(guestLike()) {
            link = new PW_MessagingPreferencesService().newMyCalendarFeed(identityOf(ava.Id));
        }
        // A57: the portal page puts location.origin + SFDC_ENV.apiPath in front of this path; the
        // site answers its HTML page for <site>/services/apexrest/..., so no whole address is made here.
        Assert.isTrue(
            Pattern.matches('/services/apexrest/portwood/v1/calendar/[A-Za-z0-9_-]{43}\\.ics', link.feedPath),
            'feedPath is the calendar path, a 43-character base64url key, and .ics'
        );
        Assert.isTrue(link.feedPath.length() <= 120, 'feedPath fits its 120 characters');
        Assert.isNull(link.feedUrl, 'feedUrl is never filled (A57)');
    }

    @IsTest
    static void getMyCalendarFeedOnlyReads() {
        Contact ava;
        System.runAs(runner()) {
            ava = volunteer(true, 'en_US');
        }
        PW_CalendarFeedLinkDto status;
        System.runAs(guestLike()) {
            Test.startTest();
            status = new PW_MessagingPreferencesService().getMyCalendarFeed(identityOf(ava.Id));
            Assert.areEqual(0, Limits.getDmlStatements(), 'Reading the status saves nothing');
            Test.stopTest();
        }
        Assert.isFalse(status.feedOn, 'A volunteer with no link has the feed off');
        Assert.isNull(status.feedPath, 'No link is shown');
        Assert.isNull(status.feedUrl, 'feedUrl is never filled (A57)');
        Assert.isNull(status.createdOn, 'An off link has no date');
        Assert.isNull(reread(ava.Id).PW_Calendar_Feed_Digest__c, 'Reading never makes a link');
    }

    @IsTest
    static void turnOffMyCalendarFeedClearsTheLinkAndSavesNothingWhenAlreadyOff() {
        Contact ava;
        System.runAs(runner()) {
            ava = volunteer(true, 'en_US');
        }
        PW_CalendarFeedLinkDto off;
        Integer secondCallDml;
        System.runAs(guestLike()) {
            PW_MessagingPreferencesService service = new PW_MessagingPreferencesService();
            service.newMyCalendarFeed(identityOf(ava.Id));
            Test.startTest();
            off = service.turnOffMyCalendarFeed(identityOf(ava.Id));
            Integer before = Limits.getDmlStatements();
            service.turnOffMyCalendarFeed(identityOf(ava.Id));
            secondCallDml = Limits.getDmlStatements() - before;
            Test.stopTest();
        }
        Assert.isFalse(off.feedOn, 'The answer says the link is off');
        Assert.isNull(off.feedPath, 'No link is shown');
        Contact saved = reread(ava.Id);
        Assert.isNull(saved.PW_Calendar_Feed_Digest__c, 'The digest is cleared');
        Assert.isNull(saved.PW_Calendar_Feed_Made_On__c, 'The day is cleared');
        Assert.areEqual(0, secondCallDml, 'Turning off a link that is already off saves nothing');
    }

    @IsTest
    static void calendarFeedOperationsRefuseAContactThatIsGone() {
        // An identity whose Id names no Contact, as when the Contact is gone after sign-in.
        PW_Shift__c notAPerson;
        System.runAs(runner()) {
            notAPerson = PW_TestDataFactoryScheduling.shift().insertOne();
        }
        Integer refused = 0;
        System.runAs(guestLike()) {
            PW_MessagingPreferencesService service = new PW_MessagingPreferencesService();
            try {
                service.newMyCalendarFeed(identityOf(notAPerson.Id));
            } catch (PW_Exception.NotAuthorizedException error) {
                refused++;
            }
            try {
                service.turnOffMyCalendarFeed(identityOf(notAPerson.Id));
            } catch (PW_Exception.NotAuthorizedException error) {
                refused++;
            }
        }
        Assert.areEqual(2, refused, 'A deleted Contact gets no link');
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
