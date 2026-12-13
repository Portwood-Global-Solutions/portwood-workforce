/**
 * Tests for PW_EventRegistrationOnlineService against the EVT-003 scenarios in
 * score/acceptance/evt.feature for signed-in bookings, cancelling, and My Tickets. Public pages,
 * public bookings, and filling freed spots are in PW_EventRegistrationOnlineServiceTest.
 * Messaging and the payments slot are test doubles.
 */
@IsTest(
    testFor='ApexClass:PW_EventRegistrationOnlineService, ApexClass:PW_EventRegistrationOnlineInputs, ApexClass:PW_EventRegistrationOnlineRules, ApexClass:PW_EventRegistrationOnlineUsage, ApexClass:PW_EventRegistrationOnlineViews, ApexClass:PW_EventRegistrationOnlineNotices, ApexClass:PW_EventRegistrationOnlineWaitlist, ApexClass:PW_EventRegistrationOnlineBooking, ApexClass:PW_EventRegistrationOnlineDemand, ApexClass:PW_EventRegistrationOnlineLimits'
)
private class PW_EventRegistrationOnlineSignedInTest {
    private static PW_EventRegistrationOnlineService service() {
        return new PW_EventRegistrationOnlineService();
    }

    // -------------------------------------------------------------------------------------------
    // registerMe
    // -------------------------------------------------------------------------------------------

    @IsTest
    static void registerMeBooksForTheVolunteerAndTheirParty() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            PW_Ticket_Type__c child = PW_EventOnlineTestKit.ticket(run.Id, 'Child', new Map<String, Object>());
            PW_Event_Session__c kidsDash = PW_TestDataFactoryEvents.eventSession()
                .withEvent(run.Id)
                .put('Name', 'Kids Dash')
                .put('PW_Capacity__c', 40)
                .insertOne();
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_AttendeeInputDto leo = PW_EventOnlineTestKit.attendee('Leo', 'Ruiz', child.Id);
            leo.minor = true;
            leo.sessionIds = new List<Id>{ kidsDash.Id };
            PW_RegistrationRequestDto booking = PW_EventOnlineTestKit.request(
                run.Id,
                new List<PW_AttendeeInputDto>{ PW_EventOnlineTestKit.attendee('Ana', 'Ruiz', adult.Id), leo }
            );
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            PW_RegistrationResultDto result = service().registerMe(PW_EventOnlineTestKit.signedIn(ana.Id), booking);
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Test.stopTest();
            PW_Registration__c saved = PW_EventOnlineTestKit.registrationsOn(run.Id)[0];
            Assert.areEqual(ana.Id, saved.PW_Registrant__c, 'Ana is the registrant');
            Assert.areEqual('Registered', saved.PW_Status__c, 'The booking is registered');
            Assert.areEqual(2, saved.PW_Party_Size__c, 'The party has two people');
            Assert.areEqual(ana.Id, saved.PW_Attendees__r[0].PW_Contact__c, 'The first attendee is Ana');
            Assert.areEqual('Leo Ruiz', saved.PW_Attendees__r[1].PW_Guest_Name__c, 'Leo is a guest');
            Assert.areEqual(kidsDash.Id, saved.PW_Attendees__r[1].PW_Session_Choices__c, 'Leo picked Kids Dash');
            Assert.areEqual('Registered', result.status, 'The answer says registered');
            Assert.areEqual(saved.PW_Check_In_Ref__c, result.ticketCode, 'The answer carries the ticket code');
            Assert.isFalse(result.paymentRequired, 'A free booking needs no payment');
            Assert.areEqual('PW_Event_Ticket', sends.sent[0].templateKey, 'A ticket email is queued');
            Assert.areEqual(ana.Id, sends.sent[0].contactId, 'The ticket goes to Ana');
            Assert.isTrue(queries <= 9, 'registerMe stays within 9 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 5, 'registerMe stays within 5 DML statements, used ' + dml);
        }
    }

    @IsTest
    static void registerMeAsksForPaymentForAPaidTicket() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c supporter = PW_EventOnlineTestKit.ticket(
                run.Id,
                'Supporter',
                new Map<String, Object>{ 'PW_Price__c' => 25.00 }
            );
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_RegistrationResultDto result = service()
                .registerMe(
                    PW_EventOnlineTestKit.signedIn(ana.Id),
                    PW_EventOnlineTestKit.oneTicket(run.Id, supporter.Id)
                );
            Assert.isTrue(result.paymentRequired, 'A paid booking needs payment');
            Assert.areEqual(
                PW_EventOnlineTestKit.REQUEST_KEY,
                result.checkoutRequestId,
                'The answer carries the checkout request'
            );
        }
    }

    @IsTest
    static void registerMeJoinsTheWaitlistOfAFullEvent() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event(
                'Spring Fun Run',
                21,
                new Map<String, Object>{ 'PW_Capacity__c' => 2, 'PW_Waitlist_Enabled__c' => true }
            );
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Party_Size__c' => 2 }
            );
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_RegistrationRequestDto booking = PW_EventOnlineTestKit.oneTicket(run.Id, adult.Id);
            booking.joinWaitlist = true;
            PW_RegistrationResultDto result = service().registerMe(PW_EventOnlineTestKit.signedIn(ana.Id), booking);
            PW_Registration__c saved = PW_EventOnlineTestKit.reload(result.registrationId);
            Assert.areEqual('Waitlisted', saved.PW_Status__c, 'Ana is on the waitlist');
            Assert.areEqual(1, saved.PW_Waitlist_Position__c, 'Ana is first in line');
            Assert.areEqual('Waitlisted', result.status, 'The answer says waitlisted');
            Assert.isNull(result.ticketCode, 'A waitlist place has no ticket code');
            Assert.areEqual('PW_Event_Waitlist_Joined', sends.sent[0].templateKey, 'A waitlist email is queued');
            Assert.areEqual('1', sends.sent[0].mergeValues.get('position'), 'The email says Ana is first in line');
            Contact ben = PW_EventOnlineTestKit.person('Ben', 'Cole', 'ben.cole@example.org');
            PW_RegistrationResultDto second = service().registerMe(PW_EventOnlineTestKit.signedIn(ben.Id), booking);
            Assert.areEqual(
                2,
                PW_EventOnlineTestKit.reload(second.registrationId).PW_Waitlist_Position__c,
                'Ben is second in line'
            );
        }
    }

    @IsTest
    static void registerMeAnswersSoldOutWhenThePersonDidNotAskForTheWaitlist() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event(
                'Spring Fun Run',
                21,
                new Map<String, Object>{ 'PW_Capacity__c' => 2, 'PW_Waitlist_Enabled__c' => true }
            );
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Party_Size__c' => 2 }
            );
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_EventOnlineTestKit.assertRefused(
                ana.Id,
                PW_EventOnlineTestKit.oneTicket(run.Id, adult.Id),
                'PW_Error_Evt_Sold_Out'
            );
            Assert.areEqual(
                1,
                PW_EventOnlineTestKit.registrationsOn(run.Id).size(),
                'No Registration is created for Ana'
            );
        }
    }

    @IsTest
    static void registerMeAnswersSoldOutWhenTheTicketIsFullAndTheEventHasNoWaitlist() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event(
                'Spring Fun Run',
                21,
                new Map<String, Object>{ 'PW_Waitlist_Enabled__c' => false }
            );
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(
                run.Id,
                'Adult',
                new Map<String, Object>{ 'PW_Capacity__c' => 2 }
            );
            PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Party_Size__c' => 2, 'PW_Ticket_Type__c' => adult.Id }
            );
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_RegistrationRequestDto booking = PW_EventOnlineTestKit.oneTicket(run.Id, adult.Id);
            booking.joinWaitlist = true;
            PW_EventOnlineTestKit.assertRefused(ana.Id, booking, 'PW_Error_Evt_Sold_Out');
            Assert.areEqual(
                1,
                PW_EventOnlineTestKit.registrationsOn(run.Id).size(),
                'No Registration is created for Ana'
            );
        }
    }

    @IsTest
    static void registerMeIsRateLimitedAfterTenBookingsInAnHour() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex(
                            PW_EventRegistrationOnlineLimits.personKey(ana.Id)
                        ),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now(),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => 10
                    }
                }
            );
            PW_EventOnlineTestKit.assertRefused(
                ana.Id,
                PW_EventOnlineTestKit.oneTicket(run.Id, adult.Id),
                PW_Exception.LABEL_RATE_LIMITED
            );
            Assert.areEqual(0, PW_EventOnlineTestKit.registrationsOn(run.Id).size(), 'No Registration is created');
        }
    }

    @IsTest
    static void registerMeRefusesABookingWithNoAttendeesOrNoName() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_RegistrationRequestDto tooMany = PW_EventOnlineTestKit.oneTicket(run.Id, adult.Id);
            for (Integer i = 0; i < 20; i++) {
                tooMany.attendees.add(PW_EventOnlineTestKit.attendee('Guest', 'Number' + i, adult.Id));
            }
            PW_EventOnlineTestKit.assertRefused(
                ana.Id,
                PW_EventOnlineTestKit.request(run.Id, new List<PW_AttendeeInputDto>()),
                PW_Exception.LABEL_VALIDATION
            );
            PW_EventOnlineTestKit.assertRefused(
                ana.Id,
                PW_EventOnlineTestKit.request(
                    run.Id,
                    new List<PW_AttendeeInputDto>{ PW_EventOnlineTestKit.attendee('', 'Ruiz', adult.Id) }
                ),
                PW_Exception.LABEL_VALIDATION
            );
            PW_EventOnlineTestKit.assertRefused(ana.Id, tooMany, PW_Exception.LABEL_VALIDATION);
            PW_EventOnlineTestKit.assertRefused(ana.Id, null, PW_Exception.LABEL_VALIDATION);
            Assert.areEqual(0, PW_EventOnlineTestKit.registrationsOn(run.Id).size(), 'No Registration is created');
        }
    }

    @IsTest
    static void registerMeRefusesAFullSessionAndForeignIds() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            PW_Event_Session__c kidsDash = PW_TestDataFactoryEvents.eventSession()
                .withEvent(run.Id)
                .put('Name', 'Kids Dash')
                .put('PW_Capacity__c', 1)
                .insertOne();
            PW_Registration__c taken = PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>()
            );
            PW_TestDataFactoryEvents.attendee()
                .withRegistration(taken.Id)
                .put('PW_Session_Choices__c', String.valueOf(kidsDash.Id))
                .insertOne();
            PW_Event__c other = PW_EventOnlineTestKit.event('Book Swap');
            PW_Ticket_Type__c otherTicket = PW_EventOnlineTestKit.ticket(other.Id, 'Adult', new Map<String, Object>());
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_RegistrationRequestDto booking = PW_EventOnlineTestKit.oneTicket(run.Id, adult.Id);
            booking.attendees[0].sessionIds = new List<Id>{ kidsDash.Id };
            PW_EventOnlineTestKit.assertRefused(ana.Id, booking, 'PW_Error_Evt_Session_Full');
            PW_RegistrationRequestDto foreignSession = PW_EventOnlineTestKit.oneTicket(run.Id, adult.Id);
            foreignSession.attendees[0].sessionIds = new List<Id>{ other.Id };
            PW_EventOnlineTestKit.assertRefused(ana.Id, foreignSession, PW_Exception.LABEL_VALIDATION);
            PW_EventOnlineTestKit.assertRefused(
                ana.Id,
                PW_EventOnlineTestKit.oneTicket(run.Id, otherTicket.Id),
                PW_Exception.LABEL_VALIDATION
            );
            Assert.areEqual(
                1,
                PW_EventOnlineTestKit.registrationsOn(run.Id).size(),
                'No Registration is created for Ana'
            );
        }
    }

    @IsTest
    static void registerMeRefusesClosedSignUpsAndMinorsOnAdultTickets() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event(
                'Spring Fun Run',
                21,
                new Map<String, Object>{ 'PW_Registration_Closes__c' => Datetime.now().addDays(-1) }
            );
            PW_Ticket_Type__c runTicket = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            PW_Event__c hike = PW_EventOnlineTestKit.event('Night Hike');
            PW_Ticket_Type__c hikeTicket = PW_EventOnlineTestKit.ticket(
                hike.Id,
                'Adult',
                new Map<String, Object>{ 'PW_Minimum_Age__c' => 18 }
            );
            PW_Event__c gala = PW_EventOnlineTestKit.event(
                'Fall Gala',
                60,
                new Map<String, Object>{ 'PW_Status__c' => 'Draft' }
            );
            PW_Ticket_Type__c galaTicket = PW_EventOnlineTestKit.ticket(gala.Id, 'Adult', new Map<String, Object>());
            PW_Event__c hidden = PW_EventOnlineTestKit.event(
                'Staff Party',
                21,
                new Map<String, Object>{ 'PW_Show_On_Portal__c' => false }
            );
            PW_Ticket_Type__c hiddenTicket = PW_EventOnlineTestKit.ticket(
                hidden.Id,
                'Adult',
                new Map<String, Object>()
            );
            PW_Event__c lateSale = PW_EventOnlineTestKit.event('Late Sale');
            PW_Ticket_Type__c lateTicket = PW_EventOnlineTestKit.ticket(
                lateSale.Id,
                'Adult',
                new Map<String, Object>{ 'PW_Sales_Start__c' => Datetime.now().addDays(3) }
            );
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_EventOnlineTestKit.assertRefused(
                ana.Id,
                PW_EventOnlineTestKit.oneTicket(run.Id, runTicket.Id),
                'PW_Error_Evt_Registration_Closed'
            );
            PW_RegistrationRequestDto withMinor = PW_EventOnlineTestKit.oneTicket(hike.Id, hikeTicket.Id);
            PW_AttendeeInputDto child = PW_EventOnlineTestKit.attendee('Leo', 'Ruiz', hikeTicket.Id);
            child.minor = true;
            withMinor.attendees.add(child);
            PW_EventOnlineTestKit.assertRefused(ana.Id, withMinor, 'PW_Error_Evt_Too_Young');
            PW_EventOnlineTestKit.assertRefused(
                ana.Id,
                PW_EventOnlineTestKit.oneTicket(gala.Id, galaTicket.Id),
                'PW_Error_Evt_Registration_Closed'
            );
            PW_EventOnlineTestKit.assertRefused(
                ana.Id,
                PW_EventOnlineTestKit.oneTicket(hidden.Id, hiddenTicket.Id),
                'PW_Error_Evt_Registration_Closed'
            );
            PW_EventOnlineTestKit.assertRefused(
                ana.Id,
                PW_EventOnlineTestKit.oneTicket(lateSale.Id, lateTicket.Id),
                'PW_Error_Evt_Registration_Closed'
            );
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Registration__c WHERE PW_Registrant__c = :ana.Id WITH SYSTEM_MODE],
                'No Registration is created for Ana'
            );
        }
    }

    @IsTest
    static void registerMeNeedsAnInviteForAnInviteOnlyEvent() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c dinner = PW_EventOnlineTestKit.event(
                'Board Dinner',
                21,
                new Map<String, Object>{ 'PW_Visibility__c' => 'Invite Only' }
            );
            PW_Ticket_Type__c seat = PW_EventOnlineTestKit.ticket(dinner.Id, 'Seat', new Map<String, Object>());
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            Contact ben = PW_EventOnlineTestKit.person('Ben', 'Cole', 'ben.cole@example.org');
            PW_TestDataFactoryPrograms.invite().put('PW_Event__c', dinner.Id).put('PW_Contact__c', ben.Id).insertOne();
            PW_EventOnlineTestKit.assertRefused(
                ana.Id,
                PW_EventOnlineTestKit.oneTicket(dinner.Id, seat.Id),
                'PW_Error_Not_Found'
            );
            PW_RegistrationResultDto benBooked = service()
                .registerMe(
                    PW_EventOnlineTestKit.signedIn(ben.Id),
                    PW_EventOnlineTestKit.oneTicket(dinner.Id, seat.Id)
                );
            Assert.areEqual('Registered', benBooked.status, 'An invited person can book');
            Assert.areEqual(
                1,
                PW_EventOnlineTestKit.registrationsOn(dinner.Id).size(),
                'Only the invited person has a Registration'
            );
        }
    }

    @IsTest
    static void signedInOperationsRefuseAMissingIdentity() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            List<String> refusals = new List<String>();
            try {
                service().registerMe(null, null);
            } catch (Exception error) {
                refusals.add(PW_EventOnlineTestKit.refusal(error));
            }
            try {
                service().cancelMyRegistration(null, null);
            } catch (Exception error) {
                refusals.add(PW_EventOnlineTestKit.refusal(error));
            }
            try {
                service().listMyTickets(null);
            } catch (Exception error) {
                refusals.add(PW_EventOnlineTestKit.refusal(error));
            }
            Assert.areEqual(
                new List<String>{
                    PW_Exception.LABEL_NOT_AUTHORIZED,
                    PW_Exception.LABEL_NOT_AUTHORIZED,
                    PW_Exception.LABEL_NOT_AUTHORIZED
                },
                refusals,
                'Every signed-in operation refuses a missing identity'
            );
        }
    }

    // -------------------------------------------------------------------------------------------
    // cancelMyRegistration and listMyTickets
    // -------------------------------------------------------------------------------------------

    @IsTest
    static void cancelMovesTheWaitlistUp() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event(
                'Spring Fun Run',
                21,
                new Map<String, Object>{ 'PW_Capacity__c' => 2, 'PW_Waitlist_Enabled__c' => true }
            );
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            Contact cara = PW_EventOnlineTestKit.person('Cara', 'Diaz', 'cara.diaz@example.org');
            PW_Registration__c anaBooking = PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Registrant__c' => ana.Id }
            );
            PW_EventOnlineTestKit.registration(run.Id, 'Registered', new Map<String, Object>());
            PW_Registration__c caraBooking = PW_EventOnlineTestKit.registration(
                run.Id,
                'Waitlisted',
                new Map<String, Object>{
                    'PW_Registrant__c' => cara.Id,
                    'PW_Waitlist_Position__c' => 1,
                    'PW_Check_In_Ref__c' => null
                }
            );
            PW_Registration__c devBooking = PW_EventOnlineTestKit.registration(
                run.Id,
                'Waitlisted',
                new Map<String, Object>{ 'PW_Waitlist_Position__c' => 2, 'PW_Check_In_Ref__c' => null }
            );
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            PW_RegistrationResultDto result = service()
                .cancelMyRegistration(PW_EventOnlineTestKit.signedIn(ana.Id), anaBooking.Id);
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Test.stopTest();
            Assert.areEqual('Cancelled', result.status, 'The answer says cancelled');
            Assert.areEqual('Cancelled', PW_EventOnlineTestKit.reload(anaBooking.Id).PW_Status__c, 'Ana is cancelled');
            PW_Registration__c caraNow = PW_EventOnlineTestKit.reload(caraBooking.Id);
            Assert.areEqual('Registered', caraNow.PW_Status__c, 'Cara moved up');
            Assert.isNotNull(caraNow.PW_Check_In_Ref__c, 'Cara has a QR code');
            Assert.isNull(caraNow.PW_Waitlist_Position__c, 'Cara is no longer in line');
            Assert.areEqual(
                1,
                PW_EventOnlineTestKit.reload(devBooking.Id).PW_Waitlist_Position__c,
                'Dev is now first in line'
            );
            Map<String, Id> recipientByTemplate = new Map<String, Id>();
            for (PW_TemplatedSendDto sent : sends.sent) {
                recipientByTemplate.put(sent.templateKey, sent.contactId);
            }
            Assert.areEqual(ana.Id, recipientByTemplate.get('PW_Registration_Cancelled'), 'Ana gets the cancel email');
            Assert.areEqual(cara.Id, recipientByTemplate.get('PW_Event_Ticket'), 'Cara gets her ticket');
            Assert.isTrue(queries <= 5, 'cancelMyRegistration stays within 5 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 3, 'cancelMyRegistration stays within 3 DML statements, used ' + dml);
            PW_RegistrationResultDto again = service()
                .cancelMyRegistration(PW_EventOnlineTestKit.signedIn(ana.Id), anaBooking.Id);
            Assert.areEqual('Cancelled', again.status, 'Cancelling twice changes nothing');
        }
    }

    @IsTest
    static void cancelRefusesAnotherPersonsBooking() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_Registration__c benBooking = PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>()
            );
            try {
                service().cancelMyRegistration(PW_EventOnlineTestKit.signedIn(ana.Id), benBooking.Id);
                Assert.fail('Ana cannot cancel Ben\'s booking');
            } catch (PW_Exception error) {
                Assert.areEqual(
                    'PW_Error_Not_Found',
                    error.getLabelKey(),
                    'Another person\'s booking answers not found, so the session stays'
                );
            }
            Assert.areEqual(
                'Registered',
                PW_EventOnlineTestKit.reload(benBooking.Id).PW_Status__c,
                'Ben is still registered'
            );
            Assert.areEqual(0, sends.sent.size(), 'No email is queued');
        }
    }

    @IsTest
    static void cancelRefusesABookingThatWasRemoved() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_Registration__c gone = PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Registrant__c' => ana.Id }
            );
            Database.delete(gone, AccessLevel.SYSTEM_MODE);
            for (Id registrationId : new List<Id>{ gone.Id, null }) {
                try {
                    service().cancelMyRegistration(PW_EventOnlineTestKit.signedIn(ana.Id), registrationId);
                    Assert.fail('A removed booking cannot be cancelled');
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Not_Found', error.getLabelKey(), 'The refusal is not found');
                }
            }
        }
    }

    @IsTest
    static void listMyTicketsShowsOnlyTheVolunteersBookings() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_Location__c hall = PW_TestDataFactoryPrograms.location().put('Name', 'Riverside Hall').insertOne();
            PW_Event__c run = PW_EventOnlineTestKit.event(
                'Spring Fun Run',
                21,
                new Map<String, Object>{ 'PW_Location__c' => hall.Id }
            );
            PW_Event__c swap = PW_EventOnlineTestKit.event('Book Swap', 30, new Map<String, Object>());
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_Registration__c anaRun = PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{
                    'PW_Registrant__c' => ana.Id,
                    'PW_Party_Size__c' => 2,
                    'PW_Check_In_Ref__c' => 'K7Q2M9XA'
                }
            );
            PW_TestDataFactoryEvents.attendee().withRegistration(anaRun.Id).put('PW_Contact__c', ana.Id).insertOne();
            PW_TestDataFactoryEvents.attendee()
                .withRegistration(anaRun.Id)
                .put('PW_Guest_Name__c', 'Leo Ruiz')
                .insertOne();
            PW_EventOnlineTestKit.registration(
                swap.Id,
                'Cancelled',
                new Map<String, Object>{ 'PW_Registrant__c' => ana.Id }
            );
            PW_EventOnlineTestKit.registration(run.Id, 'Registered', new Map<String, Object>());
            Test.startTest();
            Integer before = Limits.getQueries();
            List<PW_TicketViewDto> tickets = service().listMyTickets(PW_EventOnlineTestKit.signedIn(ana.Id));
            Integer used = Limits.getQueries() - before;
            Test.stopTest();
            Assert.areEqual(2, tickets.size(), 'Ana sees her two bookings and no one else\'s');
            PW_TicketViewDto runTicket = tickets[1];
            Assert.areEqual('Spring Fun Run', runTicket.eventName, 'The later event shows second');
            Assert.areEqual('K7Q2M9XA', runTicket.ticketCode, 'The ticket carries its QR code');
            Assert.areEqual(2, runTicket.partySize, 'The ticket covers two people');
            Assert.areEqual('Riverside Hall', runTicket.locationName, 'The ticket shows the place');
            Assert.areEqual(
                new List<String>{ 'Ana Ruiz', 'Leo Ruiz' },
                runTicket.attendeeNames,
                'The ticket names the party'
            );
            Assert.areEqual('Cancelled', tickets[0].status, 'The cancelled booking shows as cancelled');
            Assert.isTrue(used <= 3, 'listMyTickets stays within 3 SOQL queries, used ' + used);
        }
    }
}
