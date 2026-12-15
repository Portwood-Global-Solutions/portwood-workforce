/**
 * Tests for PW_MessagingPreferencesSystem and the public operations of
 * PW_MessagingPreferencesService, from the MSG-003 scenarios in score/acceptance/msg.feature:
 * one-click links in emails and the private calendar feed, opened with no session by someone with
 * no object access.
 */
@IsTest(
    testFor='ApexClass:PW_MessagingPreferencesSystem, ApexClass:PW_MessagingPreferencesService, ApexClass:PW_MessagingPreferencesFeed'
)
private class PW_MessagingPreferencesSystemTest {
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

    private static PW_Assignment__c booking(Id contactId, String status) {
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().put('Name', 'Saturday Sort').insertOne();
        return PW_TestDataFactoryScheduling.assignment()
            .withContact(contactId)
            .withShift(shift.Id)
            .withStatus(status)
            .insertOne();
    }

    /**
     * Logs a reminder email carrying one-click links about a record, and returns the links' secret.
     * @param related the Assignment or Registration the links act on
     * @param contactId the person the email went to
     * @return the secret
     */
    private static String emailWithLinks(Id related, Id contactId) {
        String secret = PW_Digest.randomUrlValue();
        PW_TestDataFactoryEngagement.message()
            .withContact(contactId)
            .put('PW_Status__c', 'Sent')
            .put('PW_Related_Record_Id__c', related)
            .put('PW_Link_Digest__c', PW_MessagingPreferencesService.linkDigest(secret))
            .put('PW_Link_Expires_On__c', Datetime.now().addDays(2))
            .insertOne();
        return secret;
    }

    private static PW_OneClickResultDto click(String secret, String action) {
        return new PW_MessagingPreferencesService()
            .applyOneClick(PW_MessagingPreferencesService.oneClickKey(secret, action));
    }

    private static PW_Assignment__c reread(Id assignmentId) {
        return [
            SELECT PW_Status__c, PW_Cancelled_On__c
            FROM PW_Assignment__c
            WHERE Id = :assignmentId
            WITH SYSTEM_MODE
        ];
    }

    private static String refusalOf(String actionKey) {
        try {
            new PW_MessagingPreferencesService().applyOneClick(actionKey);
            return null;
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
    }

    @IsTest
    static void confirmLinkConfirmsTheAssignment() {
        Contact ava;
        PW_Assignment__c requested;
        String secret;
        System.runAs(runner()) {
            ava = PW_TestDataFactory.createContacts(1)[0];
            requested = booking(ava.Id, 'Requested');
            secret = emailWithLinks(requested.Id, ava.Id);
        }
        PW_OneClickResultDto result;
        System.runAs(guestLike()) {
            Test.startTest();
            result = click(secret, 'Confirm');
            Assert.isTrue(Limits.getQueries() <= 5, 'applyOneClick uses at most 5 queries');
            Assert.isTrue(Limits.getDmlStatements() <= 3, 'applyOneClick saves at most 3 times');
            Test.stopTest();
        }
        Assert.areEqual('Confirm', result.action, 'The link confirmed');
        Assert.isTrue(result.done, 'The confirm was done');
        Assert.areEqual('myMessages.oneClick.confirm.done', result.messageKey, 'The answer names what happened');
        Assert.areEqual('Confirmed', reread(requested.Id).PW_Status__c, 'The Assignment is confirmed');
        Map<String, Object> answer = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(result));
        Assert.areEqual(
            new Set<String>{ 'action', 'done', 'messageKey' },
            answer.keySet(),
            'The answer holds only allow-listed fields'
        );
    }

    @IsTest
    static void cancelAndUnsubscribeLinksWork() {
        Contact ava;
        PW_Assignment__c confirmed;
        String cancelSecret;
        String unsubscribeSecret;
        System.runAs(runner()) {
            ava = PW_TestDataFactory.contact().put('PW_Email_Opt_In__c', true).insertOne();
            confirmed = booking(ava.Id, 'Confirmed');
            cancelSecret = emailWithLinks(confirmed.Id, ava.Id);
            unsubscribeSecret = emailWithLinks(confirmed.Id, ava.Id);
        }
        User guest = guestLike();
        System.runAs(guest) {
            Assert.isTrue(click(unsubscribeSecret, 'Unsubscribe').done, 'The unsubscribe was done');
        }
        Assert.areEqual('Confirmed', reread(confirmed.Id).PW_Status__c, 'Unsubscribe leaves the Assignment alone');
        System.runAs(guest) {
            Assert.isTrue(click(cancelSecret, 'Cancel').done, 'The cancel was done');
        }
        PW_Assignment__c after = reread(confirmed.Id);
        Assert.areEqual('Cancelled', after.PW_Status__c, 'The Assignment is cancelled');
        Assert.isNotNull(after.PW_Cancelled_On__c, 'Cancelled On is set');
        Assert.isFalse(
            [SELECT PW_Email_Opt_In__c FROM Contact WHERE Id = :ava.Id WITH SYSTEM_MODE].PW_Email_Opt_In__c,
            'News email is off'
        );
    }

    @IsTest
    static void cancelLinkCancelsARegistrationAndConfirmCannotRevive() {
        Contact ava;
        PW_Registration__c registration;
        PW_Assignment__c cancelled;
        String registrationSecret;
        String cancelledSecret;
        System.runAs(runner()) {
            ava = PW_TestDataFactory.createContacts(1)[0];
            registration = PW_TestDataFactoryEvents.registration().put('PW_Registrant__c', ava.Id).insertOne();
            cancelled = booking(ava.Id, 'Cancelled');
            registrationSecret = emailWithLinks(registration.Id, ava.Id);
            cancelledSecret = emailWithLinks(cancelled.Id, ava.Id);
        }
        System.runAs(guestLike()) {
            Assert.isTrue(click(registrationSecret, 'Cancel').done, 'The registration cancel was done');
            PW_OneClickResultDto revive = click(cancelledSecret, 'Confirm');
            Assert.isFalse(revive.done, 'A cancelled Assignment is not confirmed again');
            Assert.areEqual(
                'myMessages.oneClick.confirm.notPossible',
                revive.messageKey,
                'The answer says it was not possible'
            );
        }
        Assert.areEqual(
            'Cancelled',
            [SELECT PW_Status__c FROM PW_Registration__c WHERE Id = :registration.Id WITH SYSTEM_MODE].PW_Status__c,
            'The Registration is cancelled'
        );
        Assert.areEqual('Cancelled', reread(cancelled.Id).PW_Status__c, 'The cancelled Assignment is unchanged');
    }

    @IsTest
    static void usedExpiredAndMadeUpLinksChangeNothing() {
        Contact ava;
        PW_Assignment__c confirmed;
        String secret;
        String expired = PW_Digest.randomUrlValue();
        System.runAs(runner()) {
            ava = PW_TestDataFactory.createContacts(1)[0];
            confirmed = booking(ava.Id, 'Confirmed');
            secret = emailWithLinks(confirmed.Id, ava.Id);
            PW_TestDataFactoryEngagement.message()
                .withContact(ava.Id)
                .put('PW_Related_Record_Id__c', confirmed.Id)
                .put('PW_Link_Digest__c', PW_MessagingPreferencesService.linkDigest(expired))
                .put('PW_Link_Expires_On__c', Datetime.now().addMinutes(-1))
                .insertOne();
        }
        System.runAs(guestLike()) {
            click(secret, 'Unsubscribe');
            List<String> keys = new List<String>{
                PW_MessagingPreferencesService.oneClickKey(secret, 'Cancel'),
                PW_MessagingPreferencesService.oneClickKey(expired, 'Cancel'),
                PW_Digest.randomHex(),
                PW_Digest.randomUrlValue() + '.c',
                secret + '.z',
                null
            };
            for (String key : keys) {
                Assert.areEqual(
                    'PW_Error_Msg_Link_Used',
                    refusalOf(key),
                    'A used, expired, or made-up link is refused'
                );
            }
        }
        Assert.areEqual('Confirmed', reread(confirmed.Id).PW_Status__c, 'The Assignment is unchanged');
    }

    @IsTest
    static void oneClickIsRateLimitedPerNetwork() {
        String refusal;
        System.runAs(guestLike()) {
            for (Integer i = 0; i <= PW_MessagingPreferencesService.ONE_CLICK_PER_NETWORK; i++) {
                refusal = refusalOf(PW_Digest.randomUrlValue() + '.c');
            }
        }
        Assert.areEqual('PW_Error_Rate_Limited', refusal, 'Tries past the limit are rate limited');
    }

    @IsTest
    static void calendarFeedListsOnlyTheVolunteersUpcomingShifts() {
        Contact ava;
        String feedPath;
        System.runAs(runner()) {
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            ava = people[0];
            booking(ava.Id, 'Confirmed');
            PW_Shift__c other = PW_TestDataFactoryScheduling.shift().put('Name', 'Sunday, Sort; Again').insertOne();
            PW_TestDataFactoryScheduling.assignment()
                .withContact(ava.Id)
                .withShift(other.Id)
                .withStatus('Cancelled')
                .insertOne();
            booking(people[1].Id, 'Confirmed');
        }
        String ics;
        System.runAs(guestLike()) {
            feedPath = new PW_MessagingPreferencesService()
                .newMyCalendarFeed(new PW_Identity(ava.Id, PW_Identity.MODE_MAGIC_LINK, null))
                .feedPath;
            Test.startTest();
            ics = new PW_MessagingPreferencesService().renderCalendarFeed(feedPath.substringAfterLast('/'));
            Assert.isTrue(Limits.getQueries() <= 4, 'renderCalendarFeed uses at most 4 queries');
            Test.stopTest();
        }
        Assert.isTrue(ics.startsWith('BEGIN:VCALENDAR\r\n'), 'The answer is ICS text');
        Assert.areEqual(1, ics.countMatches('BEGIN:VEVENT'), 'Only the booked upcoming shift is listed');
        Assert.isTrue(ics.contains('SUMMARY:Saturday Sort'), 'The shift is named');
        Assert.isTrue(ics.contains('DTSTART:') && ics.contains('DTEND:'), 'The shift has its times');
        Assert.isFalse(ics.contains('Sunday'), 'The cancelled shift is left out');
    }

    @IsTest
    static void calendarFeedRefusesAnUnknownKeyAndLimitsGuessing() {
        List<String> refusals = new List<String>();
        System.runAs(guestLike()) {
            for (Integer i = 0; i <= PW_MessagingPreferencesService.FEED_MISSES_PER_NETWORK; i++) {
                try {
                    new PW_MessagingPreferencesService().renderCalendarFeed(i == 0 ? null : PW_Digest.randomHex());
                } catch (PW_Exception error) {
                    refusals.add(error.getLabelKey());
                }
            }
        }
        Assert.areEqual('PW_Error_Not_Found', refusals[0], 'An unknown key is not found');
        Assert.areEqual(
            'PW_Error_Rate_Limited',
            refusals[refusals.size() - 1],
            'Guessing past the limit is rate limited'
        );
    }

    @IsTest
    static void clearOldCalendarFeedsClearsOnlyOldSchemeDigests() {
        Contact ava;
        System.runAs(runner()) {
            ava = PW_TestDataFactory.createContacts(1)[0];
            List<Map<Schema.SObjectField, Object>> oldScheme = new List<Map<Schema.SObjectField, Object>>();
            for (Integer i = 0; i < 249; i++) {
                oldScheme.add(
                    new Map<Schema.SObjectField, Object>{
                        Contact.PW_Calendar_Feed_Digest__c => PW_Digest.sha256Hex('old' + i)
                    }
                );
            }
            PW_TestDataFactory.createContacts(oldScheme);
        }
        String newLinkPath;
        System.runAs(guestLike()) {
            newLinkPath = new PW_MessagingPreferencesService()
                .newMyCalendarFeed(new PW_Identity(ava.Id, PW_Identity.MODE_MAGIC_LINK, null))
                .feedPath;
        }
        Integer first;
        Integer second;
        Integer third;
        Test.startTest();
        Assert.areEqual(
            249,
            PW_MessagingPreferencesSystem.countOldCalendarFeeds(),
            'Every old-scheme digest is counted'
        );
        first = PW_MessagingPreferencesSystem.clearOldCalendarFeeds();
        second = PW_MessagingPreferencesSystem.clearOldCalendarFeeds();
        third = PW_MessagingPreferencesSystem.clearOldCalendarFeeds();
        Test.stopTest();
        Assert.areEqual(200, first, 'One statement clears at most 200');
        Assert.areEqual(49, second, 'The next clears the rest');
        Assert.areEqual(0, third, 'Nothing is left');
        Assert.areEqual(0, PW_MessagingPreferencesSystem.countOldCalendarFeeds(), 'No old-scheme digest remains');
        String kept = PW_MessagingPreferencesSystem.preferencesOf(ava.Id).PW_Calendar_Feed_Digest__c;
        Assert.areEqual(
            PW_Digest.sha256Hex(newLinkPath.substringAfterLast('/').removeEnd('.ics')),
            kept,
            'A link made under A47 is kept'
        );
    }

    @IsTest
    static void systemReadsStayWithTheirContact() {
        List<Contact> people;
        PW_Assignment__c mine;
        PW_Registration__c registration;
        System.runAs(runner()) {
            people = PW_TestDataFactory.createContacts(2);
            mine = booking(people[0].Id, 'Confirmed');
            registration = PW_TestDataFactoryEvents.registration().put('PW_Registrant__c', people[0].Id).insertOne();
        }
        System.runAs(guestLike()) {
            Assert.isNotNull(
                PW_MessagingPreferencesSystem.assignmentOf(mine.Id, people[0].Id),
                'Her own Assignment is found'
            );
            Assert.isNull(
                PW_MessagingPreferencesSystem.assignmentOf(mine.Id, people[1].Id),
                'Another person\'s is not'
            );
            Assert.isNull(
                PW_MessagingPreferencesSystem.registrationOf(registration.Id, people[1].Id),
                'Another person\'s Registration is not'
            );
            Assert.isNull(
                PW_MessagingPreferencesSystem.preferencesOf(mine.Id),
                'An Id that is not a Contact finds nothing'
            );
            Assert.isNull(
                PW_MessagingPreferencesSystem.contactByFeedDigest(PW_Digest.randomHex()),
                'An unknown digest finds nothing'
            );
        }
    }
}
