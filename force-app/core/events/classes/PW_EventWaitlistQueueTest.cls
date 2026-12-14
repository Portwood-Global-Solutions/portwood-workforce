/**
 * Tests for PW_EventWaitlistQueue against the EVT-011 scenario "A cancelled seat goes to the next
 * person through a queued run" in score/acceptance/evt.feature (A25): cancelMyRegistration queues
 * one run for its event, which books a free ticket or holds a paid one, and with no Queueable left
 * the cancel still works. Messaging and the payments slot are test doubles.
 */
@IsTest(testFor='ApexClass:PW_EventWaitlistQueue, ApexClass:PW_EventRegistrationOnlineService')
private class PW_EventWaitlistQueueTest {
    @IsTest
    static void aCancelledSeatGoesToTheNextPersonThroughAQueuedRun() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = openEvent(2);
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            Contact cara = PW_EventOnlineTestKit.person('Cara', 'Diaz', 'cara.diaz@example.org');
            PW_Registration__c anaBooking = PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Registrant__c' => ana.Id }
            );
            PW_EventOnlineTestKit.registration(run.Id, 'Registered', new Map<String, Object>());
            PW_Registration__c caraBooking = waiting(run.Id, cara.Id, 0);
            Test.startTest();
            PW_RegistrationResultDto result = new PW_EventRegistrationOnlineService()
                .cancelMyRegistration(PW_EventOnlineTestKit.signedIn(ana.Id), anaBooking.Id);
            Assert.areEqual(1, Limits.getQueueableJobs(), 'One PW_EventWaitlistQueue run is queued');
            Assert.areEqual('Waitlisted', row(caraBooking.Id).PW_Status__c, 'Cara waits until the run');
            Test.stopTest();
            Assert.areEqual('Cancelled', result.status, 'The answer says cancelled');
            PW_Registration__c caraNow = row(caraBooking.Id);
            Assert.areEqual('Registered', caraNow.PW_Status__c, 'Cara has the freed seat');
            Assert.isNotNull(caraNow.PW_Check_In_Ref__c, 'Cara has a QR code');
            Assert.isNull(caraNow.PW_Waitlist_Position__c, 'Cara is no longer in line');
            Assert.areEqual(cara.Id, recipients(sends).get('PW_Event_Ticket'), 'Cara gets her ticket');
        }
    }

    @IsTest
    static void cancelHoldsAPaidSeatForTheNextPersonInAQueueable() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = openEvent(1);
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            Contact cara = PW_EventOnlineTestKit.person('Cara', 'Diaz', 'cara.diaz@example.org');
            PW_Registration__c anaBooking = PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Registrant__c' => ana.Id }
            );
            PW_Registration__c caraBooking = waiting(run.Id, cara.Id, 25.00);
            Test.startTest();
            new PW_EventRegistrationOnlineService()
                .cancelMyRegistration(PW_EventOnlineTestKit.signedIn(ana.Id), anaBooking.Id);
            Assert.areEqual('Waitlisted', row(caraBooking.Id).PW_Status__c, 'Cara waits until the Queueable runs');
            Test.stopTest();
            PW_Registration__c caraNow = row(caraBooking.Id);
            Assert.areEqual('Registered', caraNow.PW_Status__c, 'Cara has the freed seat');
            Assert.areEqual('Pending', caraNow.PW_Payment_Status__c, 'Cara still has to pay');
            Assert.isNotNull(caraNow.PW_Hold_Expires__c, 'The seat is held, not booked');
            Map<String, Id> recipientByTemplate = recipients(sends);
            Assert.areEqual(cara.Id, recipientByTemplate.get('PW_Event_Seat_Held'), 'Cara is told her seat is held');
            Assert.isFalse(recipientByTemplate.containsKey('PW_Event_Ticket'), 'No ticket is sent before payment');
        }
    }

    @IsTest
    static void theCancelStillWorksWithNoQueueableLeft() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = openEvent(1);
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_Registration__c anaBooking = PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Registrant__c' => ana.Id }
            );
            Contact cara = PW_EventOnlineTestKit.person('Cara', 'Diaz', 'cara.diaz@example.org');
            PW_Registration__c caraBooking = waiting(run.Id, cara.Id, 0);
            Test.startTest();
            PW_EventWaitlistQueue.queueableLimit = Limits.getQueueableJobs();
            PW_RegistrationResultDto result = new PW_EventRegistrationOnlineService()
                .cancelMyRegistration(PW_EventOnlineTestKit.signedIn(ana.Id), anaBooking.Id);
            Assert.isFalse(PW_EventWaitlistQueue.enqueueFor(run.Id), 'No Queueable is left to add');
            Assert.isFalse(PW_EventWaitlistQueue.enqueueFor(null), 'No event, no Queueable');
            Test.stopTest();
            Assert.areEqual('Cancelled', result.status, 'Ana\'s cancel still works');
            Assert.areEqual('Cancelled', row(anaBooking.Id).PW_Status__c, 'Ana is cancelled');
            Assert.areEqual('Waitlisted', row(caraBooking.Id).PW_Status__c, 'The hourly job fills the spot later');
            Assert.areEqual(
                (Id) null,
                recipients(sends).get('PW_Event_Ticket'),
                'Nobody gets a ticket until a run fills the spot'
            );
        }
    }

    @IsTest
    static void aRunLeavesAnEventThatIsNotPublishedAlone() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c draft = PW_EventOnlineTestKit.event(
                'Fall Gala',
                60,
                new Map<String, Object>{ 'PW_Status__c' => 'Draft', 'PW_Capacity__c' => 5 }
            );
            Contact cara = PW_EventOnlineTestKit.person('Cara', 'Diaz', 'cara.diaz@example.org');
            PW_Registration__c caraBooking = waiting(draft.Id, cara.Id, 0);
            Test.startTest();
            System.enqueueJob(new PW_EventWaitlistQueue(new Set<Id>{ draft.Id }));
            Test.stopTest();
            Assert.areEqual('Waitlisted', row(caraBooking.Id).PW_Status__c, 'A draft event\'s line does not move');
            Assert.isTrue(sends.sent.isEmpty(), 'No email is queued');
        }
    }

    private static PW_Event__c openEvent(Integer capacity) {
        return PW_EventOnlineTestKit.event(
            'Spring Fun Run',
            21,
            new Map<String, Object>{ 'PW_Capacity__c' => capacity, 'PW_Waitlist_Enabled__c' => true }
        );
    }

    // First in line; an Amount Due above 0 makes it a paid ticket.
    private static PW_Registration__c waiting(Id eventId, Id contactId, Decimal amountDue) {
        return PW_EventOnlineTestKit.registration(
            eventId,
            'Waitlisted',
            new Map<String, Object>{
                'PW_Registrant__c' => contactId,
                'PW_Waitlist_Position__c' => 1,
                'PW_Check_In_Ref__c' => null,
                'PW_Amount_Due__c' => amountDue
            }
        );
    }

    private static Map<String, Id> recipients(PW_EventOnlineTestKit.FakeSends sends) {
        Map<String, Id> recipientByTemplate = new Map<String, Id>();
        for (PW_TemplatedSendDto sent : sends.sent) {
            recipientByTemplate.put(sent.templateKey, sent.contactId);
        }
        return recipientByTemplate;
    }

    private static PW_Registration__c row(Id registrationId) {
        return [
            SELECT PW_Status__c, PW_Payment_Status__c, PW_Hold_Expires__c, PW_Waitlist_Position__c, PW_Check_In_Ref__c
            FROM PW_Registration__c
            WHERE Id = :registrationId
            WITH SYSTEM_MODE
        ];
    }
}
