/**
 * Tests for PW_AssignmentSystem (card ASG-001): the system-mode cancel that callers with a proven
 * identity, such as the one-click email link, run as the site guest user. The guest is stood in
 * for by a Minimum Access user with no Portwood access, and Messaging and Waitlist by a recorder
 * that notes who ran each call.
 */
@IsTest(testFor='ApexClass:PW_AssignmentSystem, ApexClass:PW_AssignmentBooking, ApexClass:PW_AssignmentNotices')
private class PW_AssignmentSystemTest {
    private static Recorder recorder = new Recorder();

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static void swapServices() {
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', recorder);
        PW_ServiceRegistry.setOverride('PW_WaitlistCoreService', recorder);
    }

    // One shift starting tomorrow, with a booking per status given.
    private static List<PW_Assignment__c> bookings(List<String> statuses) {
        Datetime startsAt = Datetime.now().addDays(1);
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
            .withCapacity(statuses.size())
            .withStart(startsAt)
            .withEnd(startsAt.addHours(2))
            .insertOne();
        List<Map<SObjectField, Object>> people = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < statuses.size(); i++) {
            people.add(new Map<SObjectField, Object>{ Contact.LastName => 'Guest Cancel ' + i });
        }
        List<Contact> contacts = PW_TestDataFactory.createContacts(people);
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < statuses.size(); i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shift.Id,
                    PW_Assignment__c.PW_Contact__c => contacts[i].Id,
                    PW_Assignment__c.PW_Status__c => statuses[i]
                }
            );
        }
        return PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    private static PW_CancelRequestDto cancelOf(List<Id> assignmentIds, String notify) {
        PW_CancelRequestDto request = new PW_CancelRequestDto();
        request.assignmentIds = assignmentIds;
        request.notify = notify;
        request.reason = 'Tapped the cancel link';
        return request;
    }

    private static String refusal(PW_CancelRequestDto request) {
        try {
            PW_AssignmentSystem.cancelAsSystem(request);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void theGuestCancelsAndTheQueuedJobRunsAsTheGuest() {
        List<PW_Assignment__c> rows;
        System.runAs(runner()) {
            rows = bookings(new List<String>{ 'Confirmed', 'Waitlisted' });
        }
        swapServices();
        User guest = guestLike();
        List<PW_AssignmentResultDto> results;

        System.runAs(guest) {
            Test.startTest();
            results = PW_AssignmentSystem.cancelAsSystem(cancelOf(new List<Id>{ rows[0].Id, rows[1].Id }, 'Email'));
            Test.stopTest();
        }

        Assert.areEqual(2, results.size(), 'one result per booking');
        for (PW_AssignmentResultDto result : results) {
            Assert.areEqual('Cancelled', result.status, 'each booking is cancelled');
        }
        for (PW_Assignment__c row : [
            SELECT PW_Status__c, PW_Cancel_Reason__c, PW_Cancelled_On__c, PW_Waitlist_Position__c
            FROM PW_Assignment__c
            WHERE Id IN :rows
        ]) {
            Assert.areEqual('Cancelled', row.PW_Status__c, 'the status is saved');
            Assert.areEqual('Tapped the cancel link', row.PW_Cancel_Reason__c, 'the reason is saved');
            Assert.isNotNull(row.PW_Cancelled_On__c, 'the cancel time is saved');
            Assert.isNull(row.PW_Waitlist_Position__c, 'a cancelled booking leaves the line');
        }
        Assert.areEqual(2, PW_AssignmentBooking.published.size(), 'one Assignment Changed event per booking');
        Assert.areEqual(
            'Confirmed',
            PW_AssignmentBooking.published[0].PW_Old_Status__c,
            'the event keeps the old status'
        );
        Assert.areEqual(2, recorder.sent.size(), 'each person gets PW_Booking_Cancelled');
        Assert.areEqual('PW_Booking_Cancelled', recorder.sent[0].templateKey, 'the cancel email');
        Assert.areEqual(1, recorder.fills.size(), 'only the confirmed spot goes to the waitlist');
        Assert.areEqual(new List<Id>{ rows[0].PW_Shift__c }, recorder.fills[0], 'the shift with the freed spot');
        Assert.areEqual(new Set<Id>{ guest.Id }, recorder.ranAs, 'the job the guest queued ran as the guest');
    }

    @IsTest
    static void aFinishedOrCancelledBookingIsLeftAsItIs() {
        List<PW_Assignment__c> rows;
        System.runAs(runner()) {
            rows = bookings(new List<String>{ 'Cancelled', 'Completed' });
        }
        swapServices();

        System.runAs(guestLike()) {
            Test.startTest();
            List<PW_AssignmentResultDto> results = PW_AssignmentSystem.cancelAsSystem(
                cancelOf(new List<Id>{ rows[0].Id, rows[1].Id }, 'Email')
            );
            Test.stopTest();
            Assert.areEqual(2, results.size(), 'one result per booking');
        }

        Assert.areEqual(
            2,
            [SELECT COUNT() FROM PW_Assignment__c WHERE Id IN :rows AND PW_Cancel_Reason__c = NULL],
            'nothing is saved'
        );
        Assert.isTrue(PW_AssignmentBooking.published.isEmpty(), 'no event');
        Assert.isTrue(recorder.sent.isEmpty() && recorder.fills.isEmpty(), 'no email and no waitlist fill');
    }

    @IsTest
    static void aBadRequestOrAnIdThatIsNotABookingIsRefused() {
        List<PW_Assignment__c> rows;
        System.runAs(runner()) {
            rows = bookings(new List<String>{ 'Confirmed' });
        }
        swapServices();
        List<Id> tooMany = new List<Id>();
        String prefix = PW_Assignment__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
        for (Integer i = 1; i <= 201; i++) {
            tooMany.add(Id.valueOf(prefix + String.valueOf(i).leftPad(12, '0')));
        }

        System.runAs(guestLike()) {
            Assert.areEqual('PW_Error_Validation', refusal(null), 'no request');
            Assert.areEqual('PW_Error_Validation', refusal(cancelOf(new List<Id>{ rows[0].Id }, 'Text')), 'bad notify');
            Assert.areEqual('PW_Error_Too_Many', refusal(cancelOf(tooMany, 'None')), 'over 200 bookings');
            Assert.areEqual(
                'PW_Error_Not_Found',
                refusal(cancelOf(new List<Id>{ rows[0].Id, rows[0].PW_Contact__c }, 'None')),
                'an Id that is not a booking'
            );
        }

        Assert.areEqual(
            'Confirmed',
            [SELECT PW_Status__c FROM PW_Assignment__c WHERE Id = :rows[0].Id].PW_Status__c,
            'nothing changed'
        );
    }

    @IsTest
    static void twoHundredBookingsCancelInOnePass() {
        List<String> statuses = new List<String>();
        for (Integer i = 0; i < 200; i++) {
            statuses.add('Confirmed');
        }
        List<PW_Assignment__c> rows;
        System.runAs(runner()) {
            rows = bookings(statuses);
        }
        swapServices();
        Integer queries;
        Integer dml;

        System.runAs(guestLike()) {
            Test.startTest();
            PW_AssignmentSystem.cancelAsSystem(
                cancelOf(new List<Id>(new Map<Id, PW_Assignment__c>(rows).keySet()), 'Email')
            );
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }

        Assert.isTrue(queries <= 5, 'a fixed number of queries, not one per booking: ' + queries);
        Assert.isTrue(dml <= 3, 'within applyOneClick\'s 3 DML: ' + dml);
        Assert.areEqual(200, [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c = 'Cancelled'], 'all cancelled');
        Assert.areEqual(200, recorder.sent.size(), 'every email in one send call');
        Assert.areEqual(1, recorder.fills.size(), 'one waitlist call for the one shift');
    }

    @IsTest
    static void theJobFillsAtMostFiftyShiftsACallWhenTheGuestQueuesIt() {
        Set<Id> shiftIds = new Set<Id>();
        String prefix = PW_Shift__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
        for (Integer i = 1; i <= 101; i++) {
            shiftIds.add(Id.valueOf(prefix + String.valueOf(i).leftPad(12, '0')));
        }
        swapServices();
        User guest = guestLike();

        System.runAs(guest) {
            Test.startTest();
            System.enqueueJob(new PW_AssignmentNotices.NoticeJob(new List<PW_TemplatedSendDto>(), shiftIds));
            Test.stopTest();
        }

        Assert.areEqual(3, recorder.fills.size(), '50, 50, and 1 shift a call');
        Assert.areEqual(50, recorder.fills[0].size(), 'at most 50 shifts a call');
        Assert.areEqual(1, recorder.fills[2].size(), 'the rest in the last call');
        Assert.areEqual(new Set<Id>{ guest.Id }, recorder.ranAs, 'the job ran as the guest who queued it');
    }

    /**
     * Stands in for Messaging Sends and Waitlist Core: records each email and each waitlist fill,
     * and who was running when it was asked. Calls these tests never make fail loudly.
     */
    private class Recorder implements PW_IMessagingSendsService, PW_IWaitlistCoreService {
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();
        final List<List<Id>> fills = new List<List<Id>>();
        final Set<Id> ranAs = new Set<Id>();

        /**
         * Not used here.
         * @param asOf unused
         * @return never
         */
        public Integer releaseHeldSends(Datetime asOf) {
            throw unexpected('releaseHeldSends');
        }

        /**
         * Records the emails and who asked.
         * @param sends the emails
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            ranAs.add(UserInfo.getUserId());
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Records one waitlist fill and who asked.
         * @param shiftIds the shifts
         * @return no results
         */
        public List<PW_PromotionResultDto> promoteNext(List<Id> shiftIds) {
            ranAs.add(UserInfo.getUserId());
            fills.add(shiftIds.clone());
            return new List<PW_PromotionResultDto>();
        }

        /**
         * Not used here.
         * @param identity unused
         * @param shiftId unused
         * @return never
         */
        public PW_MyWaitlistPlaceDto getMyWaitlistPlace(PW_Identity identity, Id shiftId) {
            throw unexpected('getMyWaitlistPlace');
        }

        /**
         * Not used here.
         * @param shiftId unused
         * @param orderedAssignmentIds unused
         * @return never
         */
        public List<PW_WaitlistEntryDto> reorderWaitlist(Id shiftId, List<Id> orderedAssignmentIds) {
            throw unexpected('reorderWaitlist');
        }

        /**
         * Not used here.
         * @param assignmentIds unused
         * @return never
         */
        public List<PW_PromotionResultDto> promoteManually(List<Id> assignmentIds) {
            throw unexpected('promoteManually');
        }

        /**
         * Not used here.
         * @param shiftId unused
         * @return never
         */
        public List<PW_WaitlistEntryDto> listWaitlist(Id shiftId) {
            throw unexpected('listWaitlist');
        }

        private PW_Exception unexpected(String method) {
            return new PW_Exception('The cancel never calls ' + method);
        }
    }
}
