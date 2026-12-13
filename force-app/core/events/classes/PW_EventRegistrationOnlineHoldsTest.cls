/**
 * Tests for the EVT-011 paid seat hold in score/acceptance/evt.feature: promoteEventWaitlists holds
 * a paid seat from the waitlist until it is paid (PW_EventRegistrationOnlineHolds), keeps the person
 * first in line when the payments slot is not ready, and a cancel fills the freed seat through the
 * PW_EventRegistrationOnlinePromotion Queueable. Messaging and the payments slot are test doubles.
 */
@IsTest(
    testFor='ApexClass:PW_EventRegistrationOnlineHolds, ApexClass:PW_EventRegistrationOnlinePromotion, ApexClass:PW_EventRegistrationOnlineWaitlist, ApexClass:PW_EventRegistrationOnlineNotices, ApexClass:PW_EventRegistrationOnlineService'
)
private class PW_EventRegistrationOnlineHoldsTest {
    @IsTest
    static void promoteHoldsAPaidSeatUntilItIsPaid() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = openEvent('Spring Fun Run', 2);
            Contact cara = PW_EventOnlineTestKit.person('Cara', 'Diaz', 'cara.diaz@example.org');
            PW_Registration__c caraBooking = waiting(run.Id, 1, paidBy(cara.Id));
            Test.startTest();
            Integer moved = new PW_EventRegistrationOnlineService().promoteEventWaitlists(new List<Id>{ run.Id });
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();
            PW_Registration__c held = heldRow(caraBooking.Id);
            Assert.areEqual(1, moved, 'Cara moved up');
            Assert.areEqual('Registered', held.PW_Status__c, 'Cara has the seat');
            Assert.areEqual('Pending', held.PW_Payment_Status__c, 'Payment is still due');
            Assert.areEqual(25.00, held.PW_Amount_Due__c, 'Cara owes the Supporter price');
            Assert.isNull(held.PW_Waitlist_Position__c, 'Cara is no longer in line');
            Long minutesOff = Math.abs(
                (held.PW_Hold_Expires__c.getTime() - Datetime.now().addHours(holdHours()).getTime()) / 60000
            );
            Assert.isTrue(minutesOff <= 5, 'Hold Expires is Paid Seat Hold Hours from now, off by ' + minutesOff);
            Assert.areEqual(
                new List<Id>{ caraBooking.Id },
                PW_EventOnlineTestKit.paymentsAsked,
                'A checkout request is saved for Cara'
            );
            Assert.areEqual(1, sends.sent.size(), 'One email is queued');
            Assert.areEqual('PW_Event_Seat_Held', sends.sent[0].templateKey, 'Cara is told her seat is held');
            Assert.areEqual(cara.Id, sends.sent[0].contactId, 'The email goes to Cara');
            Assert.isNotNull(sends.sent[0].mergeValues.get('holdUntil'), 'The email gives the deadline');
            Assert.isTrue(queries <= 9, 'promoteEventWaitlists stays within 9 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 5, 'promoteEventWaitlists stays within 5 DML statements, used ' + dml);
        }
    }

    @IsTest
    static void promoteKeepsAPaidPersonFirstWhenThePaymentsSlotIsNotReady() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_EventOnlineTestKit.paymentsFail = true;
            PW_Event__c run = openEvent('Spring Fun Run', 3);
            Contact ben = PW_EventOnlineTestKit.person('Ben', 'Cole', 'ben.cole@example.org');
            Contact cara = PW_EventOnlineTestKit.person('Cara', 'Diaz', 'cara.diaz@example.org');
            PW_Registration__c benBooking = waiting(run.Id, 1, new Map<String, Object>{ 'PW_Registrant__c' => ben.Id });
            PW_Registration__c caraBooking = waiting(run.Id, 2, paidBy(cara.Id));
            PW_Registration__c devBooking = waiting(run.Id, 3, new Map<String, Object>());
            Test.startTest();
            Integer moved = new PW_EventRegistrationOnlineService().promoteEventWaitlists(new List<Id>{ run.Id });
            Test.stopTest();
            Test.getEventBus().deliver();
            Assert.areEqual(1, moved, 'Only Ben, with a free ticket, moved up');
            Assert.areEqual('Registered', heldRow(benBooking.Id).PW_Status__c, 'Ben is booked');
            PW_Registration__c caraNow = heldRow(caraBooking.Id);
            Assert.areEqual('Waitlisted', caraNow.PW_Status__c, 'Cara\'s seat is not held');
            Assert.areEqual(1, caraNow.PW_Waitlist_Position__c, 'Cara is first in line');
            Assert.isNull(caraNow.PW_Hold_Expires__c, 'Cara has no hold');
            Assert.isNull(caraNow.PW_Check_In_Ref__c, 'Cara has no ticket code');
            Assert.areEqual(2, heldRow(devBooking.Id).PW_Waitlist_Position__c, 'Dev is not moved ahead of Cara');
            Assert.areEqual(1, sends.sent.size(), 'Only Ben gets an email');
            Assert.areEqual('PW_Event_Ticket', sends.sent[0].templateKey, 'Ben gets his ticket');
            Assert.areEqual(
                1,
                [
                    SELECT COUNT()
                    FROM PW_Error_Log__c
                    WHERE PW_Source__c = 'PW_EventRegistrationOnlineHolds: Payment slot'
                    WITH SYSTEM_MODE
                ],
                'An Error Log names the Payment slot'
            );
        }
    }

    @IsTest
    static void cancelHoldsAPaidSeatForTheNextPersonInAQueueable() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = openEvent('Spring Fun Run', 1);
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            Contact cara = PW_EventOnlineTestKit.person('Cara', 'Diaz', 'cara.diaz@example.org');
            PW_Registration__c anaBooking = PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Registrant__c' => ana.Id }
            );
            PW_Registration__c caraBooking = waiting(run.Id, 1, paidBy(cara.Id));
            Test.startTest();
            new PW_EventRegistrationOnlineService()
                .cancelMyRegistration(PW_EventOnlineTestKit.signedIn(ana.Id), anaBooking.Id);
            Assert.areEqual('Waitlisted', heldRow(caraBooking.Id).PW_Status__c, 'Cara waits until the Queueable runs');
            Test.stopTest();
            PW_Registration__c caraNow = heldRow(caraBooking.Id);
            Assert.areEqual('Registered', caraNow.PW_Status__c, 'Cara has the freed seat');
            Assert.areEqual('Pending', caraNow.PW_Payment_Status__c, 'Cara still has to pay');
            Assert.isNotNull(caraNow.PW_Hold_Expires__c, 'The seat is held, not booked');
            Map<String, Id> recipientByTemplate = new Map<String, Id>();
            for (PW_TemplatedSendDto sent : sends.sent) {
                recipientByTemplate.put(sent.templateKey, sent.contactId);
            }
            Assert.areEqual(cara.Id, recipientByTemplate.get('PW_Event_Seat_Held'), 'Cara is told her seat is held');
            Assert.isFalse(recipientByTemplate.containsKey('PW_Event_Ticket'), 'No ticket is sent before payment');
            Assert.isFalse(PW_EventRegistrationOnlinePromotion.enqueueFor(null), 'No event, no Queueable');
        }
    }

    // A published event with a waitlist and room for some people.
    private static PW_Event__c openEvent(String name, Integer capacity) {
        return PW_EventOnlineTestKit.event(
            name,
            21,
            new Map<String, Object>{ 'PW_Capacity__c' => capacity, 'PW_Waitlist_Enabled__c' => true }
        );
    }

    // A place in line, free unless extra sets an Amount Due.
    private static PW_Registration__c waiting(Id eventId, Integer place, Map<String, Object> extra) {
        Map<String, Object> values = new Map<String, Object>{
            'PW_Waitlist_Position__c' => place,
            'PW_Check_In_Ref__c' => null
        };
        values.putAll(extra);
        return PW_EventOnlineTestKit.registration(eventId, 'Waitlisted', values);
    }

    // A Supporter ticket's 25.00, owed by a person.
    private static Map<String, Object> paidBy(Id contactId) {
        return new Map<String, Object>{ 'PW_Registrant__c' => contactId, 'PW_Amount_Due__c' => 25.00 };
    }

    private static PW_Registration__c heldRow(Id registrationId) {
        return [
            SELECT
                PW_Status__c,
                PW_Payment_Status__c,
                PW_Amount_Due__c,
                PW_Hold_Expires__c,
                PW_Waitlist_Position__c,
                PW_Check_In_Ref__c
            FROM PW_Registration__c
            WHERE Id = :registrationId
            WITH SYSTEM_MODE
        ];
    }

    private static Integer holdHours() {
        Decimal hours = PW_EventRegistrationOnlineRules.settings()?.PW_Paid_Hold_Hours__c;
        return hours == null ? 48 : hours.intValue();
    }
}
