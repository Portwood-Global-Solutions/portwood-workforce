/**
 * Tests listWaitlist, promoteNext, and promoteManually against score/acceptance/wtl.feature (card
 * WTL-001). Eligibility and Messaging are swapped for doubles through PW_ServiceRegistry, so each
 * scenario sets who may take a shift and sees which emails were asked for. Reorder and the portal
 * place in line are tested in PW_WaitlistCoreSelectorTest and PW_WaitlistCoreSystemTest.
 */
@IsTest(
    testFor='ApexClass:PW_WaitlistCoreService, ApexClass:PW_WaitlistCorePass, ApexClass:PW_WaitlistCoreChecks, ApexClass:PW_WaitlistCoreNotices'
)
private class PW_WaitlistCoreServiceTest {
    private static final List<PW_TemplatedSendDto> SENT = new List<PW_TemplatedSendDto>();
    private static final Set<Id> BLOCKED = new Set<Id>();

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_IWaitlistCoreService service() {
        PW_ServiceRegistry.setOverride('PW_EligibilityChecksService', new EligibilityDouble());
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', new MessagingDouble());
        PW_WaitlistCoreService.autoPromoteOverride = true;
        return PW_WaitlistServices.core();
    }

    private static PW_Shift__c shift(Integer capacity, Integer confirmed) {
        PW_Shift__c record = PW_TestDataFactoryScheduling.shift().withCapacity(capacity).insertOne();
        if (confirmed > 0) {
            PW_TestDataFactoryScheduling.assignment()
                .withShift(record.Id)
                .withStatus('Confirmed')
                .insertMany(confirmed);
        }
        return record;
    }

    // Puts these people in line on the shift at positions 1, 2, 3, ...
    private static List<PW_Assignment__c> waitlist(Id shiftId, List<Contact> people) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shiftId,
                    PW_Assignment__c.PW_Contact__c => person.Id,
                    PW_Assignment__c.PW_Status__c => 'Waitlisted',
                    PW_Assignment__c.PW_Waitlist_Position__c => rows.size() + 1
                }
            );
        }
        return PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    private static Map<Id, PW_Assignment__c> reread(List<PW_Assignment__c> rows) {
        return new Map<Id, PW_Assignment__c>(
            [SELECT Id, PW_Status__c, PW_Waitlist_Position__c FROM PW_Assignment__c WHERE Id IN :rows WITH SYSTEM_MODE]
        );
    }

    private static String refusal(Attempt attempt) {
        try {
            attempt.call(null, null);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void listsTheLineInOrderWithEligibility() {
        System.runAs(admin()) {
            PW_Shift__c food = shift(2, 2);
            List<Contact> people = PW_TestDataFactory.createContacts(3);
            List<PW_Assignment__c> line = waitlist(food.Id, people);
            BLOCKED.add(people[1].Id);
            Test.startTest();
            List<PW_WaitlistEntryDto> entries = service().listWaitlist(food.Id);
            Test.stopTest();
            Assert.areEqual(3, entries.size(), 'Three people wait');
            for (Integer i = 0; i < 3; i++) {
                Assert.areEqual(line[i].Id, entries[i].assignmentId, 'Line order holds');
                Assert.areEqual(people[i].Id, entries[i].contactId, 'Entry names the person');
                Assert.areEqual(i + 1, entries[i].position, 'Position counts from 1');
                Assert.isNotNull(entries[i].contactName, 'Entry has the name');
                Assert.isNotNull(entries[i].requestedAt, 'Entry has the time asked');
            }
            Assert.areEqual(
                new List<Boolean>{ true, false, true },
                new List<Boolean>{ entries[0].stillEligible, entries[1].stillEligible, entries[2].stillEligible },
                'Only Ben may not take the shift'
            );
        }
    }

    @IsTest
    static void refusesAListForADeletedShift() {
        System.runAs(admin()) {
            PW_Shift__c old = shift(2, 0);
            delete as system old;
            service();
            Assert.areEqual(
                'PW_Error_Not_Found',
                refusal(new Attempt('list', old.Id, null)),
                'A deleted shift is not found'
            );
            Assert.areEqual('PW_Error_Not_Found', refusal(new Attempt('list', null, null)), 'No shift is not found');
        }
    }

    @IsTest
    static void showsNothingToAUserWithoutPortwoodAccess() {
        PW_Shift__c food = shift(1, 1);
        List<PW_Assignment__c> line = waitlist(food.Id, PW_TestDataFactory.createContacts(1));
        service();
        String refused;
        System.runAs(PW_TestDataFactory.user().insertOne()) {
            refused = refusal(new Attempt('list', food.Id, null));
        }
        Assert.areEqual('PW_Error_Not_Found', refused, 'An outsider sees no waitlist');
        Assert.areEqual(1, reread(line).get(line[0].Id).PW_Waitlist_Position__c, 'Ana is unchanged');
    }

    @IsTest
    static void promotesTheFirstEligiblePersonAndSkipsTheRest() {
        System.runAs(admin()) {
            PW_Shift__c food = shift(3, 2);
            List<Contact> people = PW_TestDataFactory.createContacts(3);
            List<PW_Assignment__c> line = waitlist(food.Id, people);
            BLOCKED.add(people[0].Id);
            Test.startTest();
            List<PW_PromotionResultDto> results = service().promoteNext(new List<Id>{ food.Id });
            Test.stopTest();
            Map<Id, PW_Assignment__c> after = reread(line);
            Assert.areEqual('Confirmed', after.get(line[1].Id).PW_Status__c, 'Ben gets the spot');
            Assert.isNull(after.get(line[1].Id).PW_Waitlist_Position__c, 'Ben leaves the line');
            Assert.areEqual(1, after.get(line[0].Id).PW_Waitlist_Position__c, 'Ana keeps first place');
            Assert.areEqual('Waitlisted', after.get(line[0].Id).PW_Status__c, 'Ana still waits');
            Assert.areEqual(2, after.get(line[2].Id).PW_Waitlist_Position__c, 'Cara moves up to 2');
            Assert.areEqual(new List<Id>{ line[1].Id }, results[0].promotedAssignmentIds, 'Ben promoted');
            Assert.areEqual(new List<Id>{ line[0].Id }, results[0].skippedAssignmentIds, 'Ana skipped');
            Assert.areEqual(0, results[0].openSpotsLeft, 'No spot left');
            Assert.areEqual(2, SENT.size(), 'One promoted and one skipped email');
            Assert.areEqual('PW_Waitlist_Promoted', SENT[0].templateKey, 'Ben is told he has the spot');
            Assert.areEqual('PW_Waitlist_Skipped', SENT[1].templateKey, 'Ana is told why she was skipped');
            Assert.areEqual(people[0].Id, SENT[1].contactId, 'The skip email goes to Ana');
            Assert.areEqual(
                System.Label.PW_Error_Asg_Not_Eligible,
                SENT[1].mergeValues.get('reason'),
                'The reason is the blocking label'
            );
            PW_Assignment_Changed__e event = PW_WaitlistCoreNotices.lastPublished[0];
            Assert.areEqual(String.valueOf(line[1].Id), event.PW_Record_Id__c, 'The event names Ben\'s Assignment');
            Assert.areEqual('Promoted', event.PW_Change_Type__c, 'Change is Promoted');
            Assert.areEqual('Waitlisted', event.PW_Old_Status__c, 'Old status');
            Assert.areEqual('Confirmed', event.PW_New_Status__c, 'New status');
        }
    }

    @IsTest
    static void tellsASkippedPersonOnlyOncePerShift() {
        System.runAs(admin()) {
            PW_Shift__c food = shift(3, 2);
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            List<PW_Assignment__c> line = waitlist(food.Id, people);
            BLOCKED.add(people[0].Id);
            PW_TestDataFactoryEngagement.message()
                .put('PW_Related_Record_Id__c', String.valueOf(line[0].Id))
                .put('PW_Template_Name__c', 'PW_Waitlist_Skipped')
                .insertOne();
            Test.startTest();
            service().promoteNext(new List<Id>{ food.Id });
            Test.stopTest();
            Assert.areEqual(1, SENT.size(), 'Only the promotion email goes out');
            Assert.areEqual('PW_Waitlist_Promoted', SENT[0].templateKey, 'Ana is not told twice');
        }
    }

    @IsTest
    static void skipsAPersonBookedAtTheSameTime() {
        System.runAs(admin()) {
            PW_Shift__c food = shift(1, 0);
            PW_Shift__c other = PW_TestDataFactoryScheduling.shift()
                .withStart(food.PW_Start__c.addHours(1))
                .withEnd(food.PW_End__c.addHours(1))
                .insertOne();
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            List<PW_Assignment__c> line = waitlist(food.Id, people);
            PW_TestDataFactoryScheduling.assignment()
                .withShift(other.Id)
                .withContact(people[0].Id)
                .withStatus('Confirmed')
                .insertOne();
            Test.startTest();
            List<PW_PromotionResultDto> results = service().promoteNext(new List<Id>{ food.Id });
            Test.stopTest();
            Assert.areEqual(new List<Id>{ line[1].Id }, results[0].promotedAssignmentIds, 'Ben gets the spot');
            Assert.areEqual(
                System.Label.PW_Error_Asg_Overlap,
                SENT[1].mergeValues.get('reason'),
                'Ana is told she is booked then'
            );
        }
    }

    @IsTest
    static void neverFillsPastPeopleNeeded() {
        System.runAs(admin()) {
            PW_Shift__c food = shift(2, 2);
            List<PW_Assignment__c> line = waitlist(food.Id, PW_TestDataFactory.createContacts(2));
            Test.startTest();
            List<PW_PromotionResultDto> results = service().promoteNext(new List<Id>{ food.Id });
            Test.stopTest();
            Assert.isTrue(results[0].promotedAssignmentIds.isEmpty(), 'Nobody promoted');
            Assert.areEqual(0, results[0].openSpotsLeft, 'Still full');
            Assert.areEqual('Waitlisted', reread(line).get(line[0].Id).PW_Status__c, 'Ana still waits');
            Assert.isTrue(SENT.isEmpty(), 'No email');
            Assert.isTrue(PW_WaitlistCoreNotices.lastPublished.isEmpty(), 'No event');
        }
    }

    @IsTest
    static void givesTwoSpotsToTheFirstTwo() {
        System.runAs(admin()) {
            PW_Shift__c food = shift(4, 2);
            List<PW_Assignment__c> line = waitlist(food.Id, PW_TestDataFactory.createContacts(3));
            Test.startTest();
            service().promoteNext(new List<Id>{ food.Id });
            Test.stopTest();
            Map<Id, PW_Assignment__c> after = reread(line);
            Assert.areEqual('Confirmed', after.get(line[0].Id).PW_Status__c, 'Ana gets a spot');
            Assert.areEqual('Confirmed', after.get(line[1].Id).PW_Status__c, 'Ben gets a spot');
            Assert.areEqual(1, after.get(line[2].Id).PW_Waitlist_Position__c, 'Cara is now first');
        }
    }

    @IsTest
    static void doesNothingWhileAutoFillIsOffOrNothingIsAsked() {
        System.runAs(admin()) {
            PW_Shift__c food = shift(2, 0);
            List<PW_Assignment__c> line = waitlist(food.Id, PW_TestDataFactory.createContacts(1));
            PW_IWaitlistCoreService waitlist = service();
            PW_WaitlistCoreService.autoPromoteOverride = false;
            Assert.isTrue(waitlist.promoteNext(new List<Id>{ food.Id }).isEmpty(), 'Nothing happens');
            Assert.areEqual('Waitlisted', reread(line).get(line[0].Id).PW_Status__c, 'Ana still waits');
            PW_WaitlistCoreService.autoPromoteOverride = null;
            Assert.isTrue(waitlist.promoteNext(null).isEmpty(), 'No shifts, nothing to do');
        }
    }

    @IsTest
    static void refusesMoreThan200Shifts() {
        System.runAs(admin()) {
            Id shiftId = shift(1, 0).Id;
            List<Id> shiftIds = new List<Id>();
            for (Integer i = 0; i < 201; i++) {
                shiftIds.add(shiftId);
            }
            service();
            Assert.areEqual(
                'PW_Error_Too_Many',
                refusal(new Attempt('next', null, shiftIds)),
                '201 shifts are too many'
            );
        }
    }

    @IsTest
    static void keepsThePromotionWhenTheEmailFails() {
        System.runAs(admin()) {
            PW_Shift__c food = shift(1, 0);
            List<PW_Assignment__c> line = waitlist(food.Id, PW_TestDataFactory.createContacts(1));
            service();
            PW_ServiceRegistry.setOverride('PW_MessagingSendsService', new PW_MessagingSendsServiceStub());
            Test.startTest();
            PW_WaitlistServices.core().promoteNext(new List<Id>{ food.Id });
            Test.stopTest();
            Assert.areEqual('Confirmed', reread(line).get(line[0].Id).PW_Status__c, 'Ana keeps the spot');
        }
    }

    @IsTest
    static void promotesTheNextPersonOn200Shifts() {
        System.runAs(admin()) {
            List<PW_Shift__c> shifts = PW_TestDataFactoryScheduling.shift().withCapacity(1).insertMany(200);
            List<Contact> people = PW_TestDataFactory.createContacts(400);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer i = 0; i < 400; i++) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => shifts[Math.mod(i, 200)].Id,
                        PW_Assignment__c.PW_Contact__c => people[i].Id,
                        PW_Assignment__c.PW_Status__c => 'Waitlisted',
                        PW_Assignment__c.PW_Waitlist_Position__c => i / 200 + 1
                    }
                );
            }
            List<PW_Assignment__c> line = PW_TestDataFactoryScheduling.assignment().insertRows(rows);
            PW_IWaitlistCoreService waitlist = service();
            Test.startTest();
            waitlist.promoteNext(new List<Id>(new Map<Id, PW_Shift__c>(shifts).keySet()));
            List<Integer> used = new List<Integer>{
                Limits.getQueries(),
                Limits.getDmlStatements(),
                Limits.getCpuTime()
            };
            Test.stopTest();
            Assert.isTrue(
                used[0] <= 14 && used[1] <= 3 && used[2] <= 5000,
                'Within 14 SOQL, 3 DML, 5000 ms CPU: ' + used
            );
            Map<Id, PW_Assignment__c> after = reread(line);
            Assert.areEqual('Confirmed', after.get(line[0].Id).PW_Status__c, 'First in line gets the spot');
            Assert.areEqual('Waitlisted', after.get(line[399].Id).PW_Status__c, 'Second still waits');
            Assert.areEqual(1, after.get(line[399].Id).PW_Waitlist_Position__c, 'Second becomes first');
            Assert.areEqual(200, SENT.size(), '200 promotion emails');
            Assert.areEqual(200, PW_WaitlistCoreNotices.lastPublished.size(), '200 events');
        }
    }

    @IsTest
    static void staffPromotePastTheLineOrder() {
        System.runAs(admin()) {
            PW_Shift__c food = shift(3, 2);
            List<PW_Assignment__c> line = waitlist(food.Id, PW_TestDataFactory.createContacts(2));
            Test.startTest();
            List<PW_PromotionResultDto> results = service().promoteManually(new List<Id>{ line[1].Id });
            Test.stopTest();
            Map<Id, PW_Assignment__c> after = reread(line);
            Assert.areEqual('Confirmed', after.get(line[1].Id).PW_Status__c, 'Ben gets the spot');
            Assert.areEqual(1, after.get(line[0].Id).PW_Waitlist_Position__c, 'Ana stays first');
            Assert.areEqual(new List<Id>{ line[1].Id }, results[0].promotedAssignmentIds, 'Ben promoted');
            Assert.areEqual(0, results[0].openSpotsLeft, 'No spot left');
            Assert.areEqual('PW_Waitlist_Promoted', SENT[0].templateKey, 'Ben is emailed');
            Assert.areEqual(1, PW_WaitlistCoreNotices.lastPublished.size(), 'One event');
        }
    }

    @IsTest
    static void refusesBadManualPromotions() {
        System.runAs(admin()) {
            List<PW_Assignment__c> line = waitlist(shift(2, 2).Id, PW_TestDataFactory.createContacts(1));
            PW_Assignment__c dev = PW_TestDataFactoryScheduling.assignment()
                .withShift(shift(3, 0).Id)
                .withStatus('Confirmed')
                .insertOne();
            service();
            Assert.areEqual(
                'PW_Error_Wtl_Not_Waitlisted',
                refusal(new Attempt('manual', null, new List<Id>{ dev.Id })),
                'Dev is booked, not waiting'
            );
            Assert.areEqual(
                'PW_Error_Asg_Shift_Full',
                refusal(new Attempt('manual', null, new List<Id>{ line[0].Id })),
                'The shift is full'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusal(new Attempt('manual', null, new List<Id>())),
                'Nothing chosen'
            );
            delete as system dev;
            Assert.areEqual(
                'PW_Error_Wtl_Not_Waitlisted',
                refusal(new Attempt('manual', null, new List<Id>{ dev.Id })),
                'A removed Assignment is not waiting'
            );
            Assert.areEqual('Waitlisted', reread(line).get(line[0].Id).PW_Status__c, 'Ana still waits');
            Assert.isTrue(SENT.isEmpty(), 'No email');
        }
    }

    @IsTest
    static void staffPromote200PeopleAtOnce() {
        System.runAs(admin()) {
            List<PW_Shift__c> shifts = PW_TestDataFactoryScheduling.shift().withCapacity(1).insertMany(200);
            List<Contact> people = PW_TestDataFactory.createContacts(200);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer i = 0; i < 200; i++) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => shifts[i].Id,
                        PW_Assignment__c.PW_Contact__c => people[i].Id,
                        PW_Assignment__c.PW_Status__c => 'Waitlisted'
                    }
                );
            }
            List<PW_Assignment__c> line = PW_TestDataFactoryScheduling.assignment().insertRows(rows);
            PW_IWaitlistCoreService waitlist = service();
            Test.startTest();
            waitlist.promoteManually(new List<Id>(new Map<Id, PW_Assignment__c>(line).keySet()));
            List<Integer> used = new List<Integer>{
                Limits.getQueries(),
                Limits.getDmlStatements(),
                Limits.getCpuTime()
            };
            Test.stopTest();
            Assert.isTrue(
                used[0] <= 12 && used[1] <= 3 && used[2] <= 3000,
                'Within 12 SOQL, 3 DML, 3000 ms CPU: ' + used
            );
            Assert.areEqual('Confirmed', reread(line).get(line[199].Id).PW_Status__c, 'Everyone gets a spot');
            Assert.areEqual(200, SENT.size(), '200 emails');
        }
    }

    /**
     * One call to the service, so a test can check which error it refuses with.
     */
    private class Attempt implements Callable {
        private final String operation;
        private final Id shiftId;
        private final List<Id> ids;

        private Attempt(String operation, Id shiftId, List<Id> ids) {
            this.operation = operation;
            this.shiftId = shiftId;
            this.ids = ids;
        }

        /**
         * Runs the operation.
         * @param action unused
         * @param args unused
         * @return the operation's answer
         */
        public Object call(String action, Map<String, Object> args) {
            PW_IWaitlistCoreService waitlist = PW_WaitlistServices.core();
            switch on operation {
                when 'list' {
                    return waitlist.listWaitlist(shiftId);
                }
                when 'next' {
                    return waitlist.promoteNext(ids);
                }
                when else {
                    return waitlist.promoteManually(ids);
                }
            }
        }
    }

    /**
     * Says yes for everyone except the people in BLOCKED, who get one blocking reason.
     */
    private class EligibilityDouble implements PW_IEligibilityChecksService {
        /**
         * Answers for every person against every shift.
         * @param contactIds the people
         * @param shiftIds the shifts
         * @return one result per pair
         */
        public List<PW_EligibilityResultDto> checkEligibility(List<Id> contactIds, List<Id> shiftIds) {
            List<PW_EligibilityResultDto> results = new List<PW_EligibilityResultDto>();
            for (Id contactId : contactIds) {
                for (Id shiftId : shiftIds) {
                    results.add(result(contactId, shiftId));
                }
            }
            return results;
        }

        private PW_EligibilityResultDto result(Id contactId, Id shiftId) {
            PW_EligibilityResultDto result = new PW_EligibilityResultDto();
            result.contactId = contactId;
            result.shiftId = shiftId;
            result.eligible = !BLOCKED.contains(contactId);
            result.reasons = new List<PW_EligibilityReasonDto>();
            PW_EligibilityReasonDto reason = new PW_EligibilityReasonDto();
            reason.code = 'ExpiredWaiver';
            reason.blocking = !result.eligible;
            reason.messageKey = 'PW_Error_Asg_Not_Eligible';
            result.reasons.add(reason);
            return result;
        }

        /**
         * Not used by the waitlist.
         * @param contactIds the people
         * @param roleIds the roles
         * @return nothing
         */
        public List<PW_EligibilityResultDto> checkRoleClearance(List<Id> contactIds, List<Id> roleIds) {
            return null;
        }

        /**
         * Not used by the waitlist.
         * @param identity the portal identity
         * @param shiftIds the shifts
         * @return nothing
         */
        public List<PW_EligibilityResultDto> checkMyEligibility(PW_Identity identity, List<Id> shiftIds) {
            return null;
        }
    }

    /**
     * Records the emails asked for.
     */
    private class MessagingDouble implements PW_IMessagingSendsService {
        /**
         * Records the sends.
         * @param sends the emails
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            SENT.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used by the waitlist.
         * @param asOf the time
         * @return zero
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }
}
