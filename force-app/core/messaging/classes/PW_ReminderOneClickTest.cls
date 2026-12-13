/**
 * Tests for the one-click Confirm and Cancel links in shift and event reminders (MSG-011): the
 * reminder job mints one secret per booking, sends the links only in the email, and keeps just the
 * digest and expiry on the reminder's Message, where applyOneClick finds them.
 */
@IsTest(testFor='ApexClass:PW_ReminderJob, ApexClass:PW_MessagingPreferencesService')
private class PW_ReminderOneClickTest {
    private static final String PORTAL = 'https://portal.example.org';

    /**
     * Sends through the real Messaging, keeping each send so a test can read the links that only
     * the email carries.
     */
    private with sharing class Capture implements PW_IMessagingSendsService {
        private final List<PW_TemplatedSendDto> seen = new List<PW_TemplatedSendDto>();
        private final PW_IMessagingSendsService real = new PW_MessagingSendsService();

        /**
         * Keeps the sends, then sends them.
         * @param sends the templated sends
         * @return Messaging's results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            seen.addAll(sends);
            return real.sendTemplated(sends);
        }

        /**
         * Releases held sends through Messaging.
         * @param asOf the time to judge against
         * @return how many were released
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return real.releaseHeldSends(asOf);
        }
    }

    private static Capture capture(String portalUrl) {
        // Tests do not spend the org's real daily email allowance, and have no portal site.
        PW_MessagingSendsService.capacityOverride = 5000;
        PW_ReminderJob.oneClickBaseOverride = portalUrl;
        Capture sends = new Capture();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', sends);
        return sends;
    }

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Integer remind() {
        Integer sent;
        System.runAs(runner()) {
            sent = PW_MessagingServices.broadcasts().sendReminders(Datetime.now());
        }
        return sent;
    }

    private static Map<SObjectField, Object> person(String firstName) {
        return new Map<SObjectField, Object>{
            Contact.FirstName => firstName,
            Contact.LastName => 'Ruiz',
            Contact.Email => firstName.toLowerCase() + '@example.org',
            Contact.PW_Reminders_Enabled__c => true,
            Contact.PW_Quiet_Start_Hour__c => 0,
            Contact.PW_Quiet_End_Hour__c => 0
        };
    }

    private static PW_Shift__c shiftIn(Integer hours) {
        Datetime startsAt = Datetime.now().addHours(hours);
        return PW_TestDataFactoryScheduling.shift()
            .put('Name', 'Saturday Sort')
            .withStart(startsAt)
            .withEnd(startsAt.addHours(3))
            .insertOne();
    }

    private static PW_Assignment__c bookingFor(Id shiftId, Id contactId) {
        return PW_TestDataFactoryScheduling.assignment()
            .withShift(shiftId)
            .withContact(contactId)
            .withStatus('Confirmed')
            .insertOne();
    }

    private static PW_Message__c reminderFor(Id relatedId) {
        return [
            SELECT PW_Body__c, PW_Link_Digest__c, PW_Link_Expires_On__c, PW_Template_Name__c
            FROM PW_Message__c
            WHERE PW_Related_Record_Id__c = :relatedId
            WITH SYSTEM_MODE
        ];
    }

    private static String keyOf(String link) {
        return link.substringAfter(PW_MessagingPreferencesService.ONE_CLICK_PATH);
    }

    private static String refusalOf(String actionKey) {
        try {
            new PW_MessagingPreferencesService().applyOneClick(actionKey);
            return null;
        } catch (PW_Exception refused) {
            return refused.getLabelKey();
        }
    }

    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    @IsTest
    static void aShiftReminderCarriesConfirmAndCancelLinksStoredOnlyAsADigest() {
        Contact ana = PW_TestDataFactory.createContacts(new List<Map<SObjectField, Object>>{ person('Ana') })[0];
        PW_Shift__c saturday = shiftIn(23);
        PW_Assignment__c booking = bookingFor(saturday.Id, ana.Id);
        Capture sends = capture(PORTAL);

        System.runAs(runner()) {
            Assert.areEqual(1, PW_MessagingServices.broadcasts().sendReminders(Datetime.now()), 'Ana is reminded');
        }

        Map<String, String> merged = sends.seen[0].mergeValues;
        String confirmKey = keyOf(merged.get('confirmLink'));
        String cancelKey = keyOf(merged.get('cancelLink'));
        Assert.isTrue(merged.get('confirmLink').startsWith(PORTAL + '/#/one-click/'), 'The link opens the portal');
        Assert.areEqual(
            PW_MessagingPreferencesService.oneClickKey(confirmKey.substringBeforeLast('.'), 'Confirm'),
            confirmKey,
            'The confirm link carries a Confirm key'
        );
        Assert.areEqual(
            PW_MessagingPreferencesService.oneClickKey(confirmKey.substringBeforeLast('.'), 'Cancel'),
            cancelKey,
            'Both links share one secret'
        );
        String secret = confirmKey.substringBeforeLast('.');
        PW_Message__c reminder = reminderFor(booking.Id);
        Assert.areEqual('PW_Shift_Reminder', reminder.PW_Template_Name__c, 'The shift reminder');
        Assert.areEqual(PW_MessagingPreferencesService.linkDigest(secret), reminder.PW_Link_Digest__c, 'The digest');
        Assert.areEqual(
            [SELECT PW_Start__c FROM PW_Shift__c WHERE Id = :saturday.Id WITH SYSTEM_MODE].PW_Start__c,
            reminder.PW_Link_Expires_On__c,
            'The links expire when the shift starts'
        );
        Assert.isFalse(reminder.PW_Body__c.contains(secret), 'The stored body never holds the secret');
        Assert.isTrue(
            reminder.PW_Body__c.contains(System.Label.PW_Email_Hidden_Value),
            'The stored body shows the hidden value in place of the links'
        );
    }

    @IsTest
    static void aReminderLinkWorksOnceForSomeoneWithNoAccess() {
        Contact ana = PW_TestDataFactory.createContacts(new List<Map<SObjectField, Object>>{ person('Ana') })[0];
        PW_Assignment__c booking = bookingFor(shiftIn(23).Id, ana.Id);
        Capture sends = capture(PORTAL);
        remind();
        String confirmKey = keyOf(sends.seen[0].mergeValues.get('confirmLink'));
        String cancelKey = keyOf(sends.seen[0].mergeValues.get('cancelLink'));

        System.runAs(guestLike()) {
            PW_OneClickResultDto result = new PW_MessagingPreferencesService().applyOneClick(confirmKey);
            Assert.isTrue(result.done, 'Ana confirmed');
            Assert.areEqual('myMessages.oneClick.confirm.done', result.messageKey, 'The page says so');
            Assert.areEqual('PW_Error_Msg_Link_Used', refusalOf(confirmKey), 'The link works once');
            Assert.areEqual('PW_Error_Msg_Link_Used', refusalOf(cancelKey), 'Its twin is used up too');
        }
        Assert.areEqual(
            'Confirmed',
            [SELECT PW_Status__c FROM PW_Assignment__c WHERE Id = :booking.Id WITH SYSTEM_MODE].PW_Status__c,
            'The Assignment stays Confirmed'
        );
    }

    @IsTest
    static void aShiftCancelLinkCancelsLikeAnyOtherCancel() {
        Contact ana = PW_TestDataFactory.createContacts(new List<Map<SObjectField, Object>>{ person('Ana') })[0];
        PW_Assignment__c booking = bookingFor(shiftIn(23).Id, ana.Id);
        Capture sends = capture(PORTAL);
        remind();
        String cancelKey = keyOf(sends.seen[0].mergeValues.get('cancelLink'));

        Integer queries;
        Integer writes;
        Integer jobs;
        System.runAs(guestLike()) {
            Integer queriesBefore = Limits.getQueries();
            Integer writesBefore = Limits.getDmlStatements();
            PW_OneClickResultDto result = new PW_MessagingPreferencesService().applyOneClick(cancelKey);
            queries = Limits.getQueries() - queriesBefore;
            writes = Limits.getDmlStatements() - writesBefore;
            jobs = Limits.getQueueableJobs();
            Assert.isTrue(result.done, 'Ana cancelled');
            Assert.areEqual('myMessages.oneClick.cancel.done', result.messageKey, 'The page says so');
        }
        PW_Assignment__c after = [
            SELECT PW_Status__c, PW_Cancelled_On__c
            FROM PW_Assignment__c
            WHERE Id = :booking.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Cancelled', after.PW_Status__c, 'The Assignment is cancelled');
        Assert.isNotNull(after.PW_Cancelled_On__c, 'Cancelled On is set');
        Assert.isTrue(jobs >= 1, 'The usual cancel email and waitlist fill are queued');
        Assert.isTrue(queries <= 5, 'Within 5 queries, used ' + queries);
        // Rate limit, the used link, the cancel, and its change event.
        Assert.isTrue(writes <= 4, 'Within 4 writes, used ' + writes);
    }

    @IsTest
    static void anEventReminderCancelLinkCancelsTheRegistration() {
        Contact ben = PW_TestDataFactory.createContacts(new List<Map<SObjectField, Object>>{ person('Ben') })[0];
        PW_Event__c gala = PW_TestDataFactoryEvents.event()
            .withStart(Datetime.now().addHours(10))
            .withEnd(Datetime.now().addHours(13))
            .insertOne();
        PW_Registration__c ticket = PW_TestDataFactoryEvents.registration()
            .withEvent(gala.Id)
            .withRegistrant(ben.Id)
            .withStatus('Registered')
            .insertOne();
        Capture sends = capture(PORTAL);
        remind();

        PW_Message__c reminder = reminderFor(ticket.Id);
        Assert.areEqual('PW_Event_Reminder', reminder.PW_Template_Name__c, 'The event reminder');
        Assert.areEqual(
            [SELECT PW_Start__c FROM PW_Event__c WHERE Id = :gala.Id WITH SYSTEM_MODE].PW_Start__c,
            reminder.PW_Link_Expires_On__c,
            'The links expire when the event starts'
        );
        System.runAs(guestLike()) {
            Assert.isTrue(
                new PW_MessagingPreferencesService()
                    .applyOneClick(keyOf(sends.seen[0].mergeValues.get('cancelLink')))
                    .done,
                'Ben cancelled'
            );
        }
        Assert.areEqual(
            'Cancelled',
            [SELECT PW_Status__c FROM PW_Registration__c WHERE Id = :ticket.Id WITH SYSTEM_MODE].PW_Status__c,
            'The registration is cancelled'
        );
    }

    @IsTest
    static void withNoPortalAddressRemindersCarryNoLinks() {
        Contact ana = PW_TestDataFactory.createContacts(new List<Map<SObjectField, Object>>{ person('Ana') })[0];
        PW_Assignment__c booking = bookingFor(shiftIn(23).Id, ana.Id);
        Capture sends = capture('');

        System.runAs(runner()) {
            Assert.areEqual(
                1,
                PW_MessagingServices.broadcasts().sendReminders(Datetime.now()),
                'Ana is still reminded'
            );
        }
        Assert.areEqual('', sends.seen[0].mergeValues.get('confirmLink'), 'No confirm link');
        Assert.areEqual('', sends.seen[0].mergeValues.get('cancelLink'), 'No cancel link');
        Assert.isNull(reminderFor(booking.Id).PW_Link_Digest__c, 'No digest to find');
    }

    @IsTest
    static void twoHundredBookingsGetTwoHundredSecretsWithinTheBudget() {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(person('Volunteer' + i));
        }
        PW_Shift__c tomorrow = shiftIn(23);
        List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
        for (Contact booked : PW_TestDataFactory.createContacts(rows)) {
            bookings.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => tomorrow.Id,
                    PW_Assignment__c.PW_Contact__c => booked.Id,
                    PW_Assignment__c.PW_Status__c => 'Confirmed'
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(bookings);
        capture(PORTAL);

        Integer sent;
        Integer queries;
        Integer writes;
        Integer cpu;
        System.runAs(runner()) {
            Test.startTest();
            sent = PW_MessagingServices.broadcasts().sendReminders(Datetime.now());
            queries = Limits.getQueries();
            writes = Limits.getDmlStatements();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }

        Assert.areEqual(200, sent, 'Every booking');
        Assert.isTrue(queries <= 5, 'Within 5 queries, used ' + queries);
        Assert.isTrue(writes <= 2, 'Within 2 writes, used ' + writes);
        Assert.isTrue(cpu <= 8000, 'Within 8000 ms of CPU, used ' + cpu);
        Set<String> digests = new Set<String>();
        for (PW_Message__c reminder : [
            SELECT PW_Link_Digest__c
            FROM PW_Message__c
            WHERE PW_Template_Name__c = 'PW_Shift_Reminder'
            WITH SYSTEM_MODE
        ]) {
            digests.add(reminder.PW_Link_Digest__c);
        }
        Assert.areEqual(200, digests.size(), 'One secret for each booking');
        Assert.isFalse(digests.contains(null), 'Every reminder has its digest');
    }
}
