/**
 * Tests for PW_EventRegistrationOnlineService against the EVT-003 scenarios in
 * score/acceptance/evt.feature for public pages, public bookings, and filling freed spots, and the
 * EVT-010 scenarios for the place in line and the sold-out answer.
 * Signed-in bookings, cancelling, and My Tickets are in PW_EventRegistrationOnlineSignedInTest.
 * Messaging and the payments slot are test doubles.
 */
@IsTest(
    testFor='ApexClass:PW_EventRegistrationOnlineService, ApexClass:PW_EventRegistrationOnlineInputs, ApexClass:PW_EventRegistrationOnlineRules, ApexClass:PW_EventRegistrationOnlineUsage, ApexClass:PW_EventRegistrationOnlineViews, ApexClass:PW_EventRegistrationOnlineNotices, ApexClass:PW_EventRegistrationOnlineWaitlist, ApexClass:PW_EventRegistrationOnlineBooking, ApexClass:PW_EventRegistrationOnlineDemand, ApexClass:PW_EventRegistrationOnlineLimits'
)
private class PW_EventRegistrationOnlineServiceTest {
    private static PW_EventRegistrationOnlineService service() {
        return new PW_EventRegistrationOnlineService();
    }

    // -------------------------------------------------------------------------------------------
    // listPublicEvents and getPublicEvent
    // -------------------------------------------------------------------------------------------

    @IsTest
    static void listPublicEventsShowsOnlyUpcomingPublicEvents() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_EventOnlineTestKit.event('Fall Gala', 60, new Map<String, Object>{ 'PW_Status__c' => 'Draft' });
            PW_EventOnlineTestKit.event(
                'Board Dinner',
                21,
                new Map<String, Object>{ 'PW_Visibility__c' => 'Invite Only' }
            );
            PW_TestDataFactoryEvents.event()
                .withStatus('Published')
                .withStart(Datetime.now().addDays(-10).addHours(-4))
                .withEnd(Datetime.now().addDays(-10))
                .put('Name', 'Old Picnic')
                .put('PW_Visibility__c', 'Public')
                .insertOne();
            PW_PublicEventQueryDto query = new PW_PublicEventQueryDto();
            query.range = new PW_DateRangeDto();
            query.range.startDate = Date.today();
            query.range.endDate = Date.today().addDays(90);
            Test.startTest();
            Integer before = Limits.getQueries();
            List<PW_PublicEventViewDto> events = service().listPublicEvents(query);
            Integer used = Limits.getQueries() - before;
            Test.stopTest();
            Assert.areEqual(1, events.size(), 'Only the upcoming public published event is listed');
            Assert.areEqual('Spring Fun Run', events[0].name, 'The listed event is Spring Fun Run');
            Assert.isTrue(
                events[0].shareUrl.endsWith('#/events/' + events[0].eventId),
                'The share link opens the event page'
            );
            Assert.isTrue(used <= 4, 'listPublicEvents stays within 4 SOQL queries, used ' + used);
            Assert.isFalse(JSON.serialize(events).contains('PW_'), 'No field of a record leaks into the answer');
        }
    }

    @IsTest
    static void listPublicEventsFiltersByProgramAndSearchText() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_EventOnlineTestKit.event('Book Swap');
            PW_PublicEventQueryDto query = new PW_PublicEventQueryDto();
            query.programIds = new List<Id>{
                [SELECT PW_Program__c FROM PW_Event__c WHERE Id = :run.Id WITH SYSTEM_MODE]
                .PW_Program__c
            };
            query.chapterIds = new List<Id>();
            query.searchText = 'Fun';
            List<PW_PublicEventViewDto> events = service().listPublicEvents(query);
            Assert.areEqual(1, events.size(), 'Only the event whose name matches is listed');
            Assert.areEqual(run.Id, events[0].eventId, 'The matching event is Spring Fun Run');
            Assert.areEqual(2, service().listPublicEvents(null).size(), 'No filters list every upcoming public event');
        }
    }

    @IsTest
    static void listPublicEventsRefusesSearchTextThatIsTooLong() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_PublicEventQueryDto query = new PW_PublicEventQueryDto();
            query.searchText = 'x'.repeat(81);
            try {
                service().listPublicEvents(query);
                Assert.fail('Search text over 80 characters is refused');
            } catch (PW_Exception error) {
                Assert.areEqual(
                    PW_Exception.LABEL_VALIDATION,
                    error.getLabelKey(),
                    'The refusal is a validation error'
                );
            }
        }
    }

    @IsTest
    static void getPublicEventShowsSpotsLeftAndActiveTicketsOnly() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_Event__c run = PW_EventOnlineTestKit.event(
                'Spring Fun Run',
                21,
                new Map<String, Object>{ 'PW_Capacity__c' => 150 }
            );
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            PW_Ticket_Type__c supporter = PW_EventOnlineTestKit.ticket(
                run.Id,
                'Supporter',
                new Map<String, Object>{ 'PW_Price__c' => 25.00, 'PW_Capacity__c' => 50 }
            );
            PW_EventOnlineTestKit.ticket(run.Id, 'Staff Comp', new Map<String, Object>{ 'PW_Active__c' => false });
            PW_TestDataFactoryEvents.eventSession()
                .withEvent(run.Id)
                .put('Name', '5K Run')
                .put('PW_Capacity__c', 100)
                .insertOne();
            PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Party_Size__c' => 90, 'PW_Ticket_Type__c' => adult.Id }
            );
            PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Party_Size__c' => 50, 'PW_Ticket_Type__c' => supporter.Id }
            );
            Test.startTest();
            Integer before = Limits.getQueries();
            PW_PublicEventViewDto page = service().getPublicEvent(run.Id);
            Integer used = Limits.getQueries() - before;
            Test.stopTest();
            Assert.areEqual('Spring Fun Run', page.name, 'The page shows the event name');
            Assert.areEqual(10, page.spotsLeft, '150 spots less 140 registered leaves 10');
            Assert.areEqual(2, page.ticketTypes.size(), 'Only active ticket types show');
            Assert.areEqual('Supporter', page.ticketTypes[1].name, 'Tickets show in price order');
            Assert.areEqual(0, page.ticketTypes[1].spotsLeft, 'The Supporter ticket is sold out');
            Assert.isNull(page.ticketTypes[0].spotsLeft, 'A ticket with no capacity has no limit');
            Assert.areEqual(100, page.sessions[0].spotsLeft, 'The session has all its spots');
            Assert.isTrue(used <= 4, 'getPublicEvent stays within 4 SOQL queries, used ' + used);
        }
    }

    @IsTest
    static void getPublicEventRefusesADraft() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_Event__c gala = PW_EventOnlineTestKit.event(
                'Fall Gala',
                60,
                new Map<String, Object>{ 'PW_Status__c' => 'Draft' }
            );
            for (Id eventId : new List<Id>{ gala.Id, null }) {
                try {
                    service().getPublicEvent(eventId);
                    Assert.fail('A draft or missing event page is refused');
                } catch (PW_Exception error) {
                    Assert.areEqual(
                        'PW_Error_Evt_Not_Published',
                        error.getLabelKey(),
                        'The refusal says the event is not published'
                    );
                }
            }
        }
    }

    // -------------------------------------------------------------------------------------------
    // registerPublic
    // -------------------------------------------------------------------------------------------

    @IsTest
    static void registerPublicGivesKnownAndUnknownEmailsTheSameAnswer() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            Test.startTest();
            PW_SubmitResultDto known = service()
                .registerPublic(PW_EventOnlineTestKit.publicBooking(run.Id, adult.Id, 'Ana.Ruiz@example.org '));
            PW_RegistrationRequestDto newcomer = PW_EventOnlineTestKit.publicBooking(
                run.Id,
                adult.Id,
                'new.person@example.org'
            );
            newcomer.firstName = 'Noa';
            newcomer.lastName = 'Park';
            PW_SubmitResultDto unknown = service().registerPublic(newcomer);
            Test.stopTest();
            Assert.areEqual(
                JSON.serialize(known),
                JSON.serialize(unknown),
                'Known and unknown emails get the same answer'
            );
            Assert.isTrue(known.accepted, 'The booking is accepted');
            Assert.areEqual(
                PW_EventRegistrationOnlineService.CHECK_EMAIL_KEY,
                known.messageKey,
                'The answer says to check email'
            );
            List<PW_Registration__c> saved = PW_EventOnlineTestKit.registrationsOn(run.Id);
            Assert.areEqual(2, saved.size(), 'Each booking saved a Registration');
            Assert.areEqual(ana.Id, saved[0].PW_Registrant__c, 'Ana booked under her own Contact');
            Assert.areEqual('Portal', saved[0].PW_Source__c, 'The booking came from the portal');
            Assert.areEqual('Registered', saved[0].PW_Status__c, 'Ana is registered');
            Assert.isNotNull(saved[0].PW_Check_In_Ref__c, 'Ana has a QR code');
            Assert.areEqual('Noa Park', saved[1].PW_Registrant__r.Name, 'A new Contact was added for the new email');
            Assert.areEqual(2, sends.sent.size(), 'A ticket email is queued for each person');
            Assert.areEqual('PW_Event_Ticket', sends.sent[0].templateKey, 'The email is the event ticket');
            Assert.areEqual(
                saved[0].PW_Check_In_Ref__c,
                sends.sent[0].mergeValues.get('ticketNumber'),
                'The email carries the QR code'
            );
        }
    }

    @IsTest
    static void aRefusedEmailNeverUndoesTheBooking() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_EventOnlineTestKit.sendsFail = true;
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            PW_SubmitResultDto answer = service()
                .registerPublic(PW_EventOnlineTestKit.publicBooking(run.Id, adult.Id, 'noa.park@example.org'));
            Assert.isTrue(answer.accepted, 'The booking is accepted');
            Assert.areEqual(1, PW_EventOnlineTestKit.registrationsOn(run.Id).size(), 'The booking stands');
        }
    }

    @IsTest
    static void registerPublicAsksForPaymentForAPaidTicket() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c supporter = PW_EventOnlineTestKit.ticket(
                run.Id,
                'Supporter',
                new Map<String, Object>{ 'PW_Price__c' => 25.00 }
            );
            PW_SubmitResultDto answer = service()
                .registerPublic(PW_EventOnlineTestKit.publicBooking(run.Id, supporter.Id, 'noa.park@example.org'));
            Assert.isTrue(answer.accepted, 'The paid booking is accepted');
            PW_Registration__c saved = PW_EventOnlineTestKit.registrationsOn(run.Id)[0];
            Assert.areEqual(25.00, saved.PW_Amount_Due__c, 'The booking owes the ticket price');
            Assert.areEqual('Pending', saved.PW_Payment_Status__c, 'Payment is pending');
            Assert.areEqual(
                new List<Id>{ saved.Id },
                PW_EventOnlineTestKit.paymentsAsked,
                'A checkout request was made for the Registration'
            );
            Assert.areEqual(0, sends.sent.size(), 'The ticket waits for the payment');
        }
    }

    @IsTest
    static void registerPublicUndoesTheBookingWhenCheckoutFails() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_EventOnlineTestKit.paymentsFail = true;
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c supporter = PW_EventOnlineTestKit.ticket(
                run.Id,
                'Supporter',
                new Map<String, Object>{ 'PW_Price__c' => 25.00 }
            );
            try {
                service()
                    .registerPublic(PW_EventOnlineTestKit.publicBooking(run.Id, supporter.Id, 'noa.park@example.org'));
                Assert.fail('A failed checkout request fails the booking');
            } catch (PW_Exception error) {
                Assert.areEqual(
                    'PW_Error_Prv_Slot_Not_Ready',
                    error.getLabelKey(),
                    'The payments slot error comes back'
                );
            }
            Assert.areEqual(0, PW_EventOnlineTestKit.registrationsOn(run.Id).size(), 'No Registration is left behind');
        }
    }

    @IsTest
    static void registerPublicRefusesClosedSignUps() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event(
                'Spring Fun Run',
                21,
                new Map<String, Object>{ 'PW_Registration_Closes__c' => Datetime.now().addDays(-1) }
            );
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            PW_Event__c hidden = PW_EventOnlineTestKit.event(
                'Board Dinner',
                21,
                new Map<String, Object>{ 'PW_Visibility__c' => 'Volunteers Only' }
            );
            PW_Ticket_Type__c dinner = PW_EventOnlineTestKit.ticket(hidden.Id, 'Adult', new Map<String, Object>());
            for (
                PW_RegistrationRequestDto booking : new List<PW_RegistrationRequestDto>{
                    PW_EventOnlineTestKit.publicBooking(run.Id, adult.Id, 'noa.park@example.org'),
                    PW_EventOnlineTestKit.publicBooking(hidden.Id, dinner.Id, 'noa.park@example.org')
                }
            ) {
                try {
                    service().registerPublic(booking);
                    Assert.fail('A closed or not public event takes no public booking');
                } catch (PW_Exception error) {
                    Assert.areEqual(
                        'PW_Error_Evt_Registration_Closed',
                        error.getLabelKey(),
                        'The refusal says sign-ups are closed'
                    );
                }
            }
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM Contact WHERE Email = 'noa.park@example.org' WITH SYSTEM_MODE],
                'No Contact is added'
            );
            Assert.areEqual(0, sends.sent.size(), 'No email is queued');
        }
    }

    @IsTest
    static void registerPublicRefusesAMinorOnAnAdultTicket() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(
                run.Id,
                'Adult',
                new Map<String, Object>{ 'PW_Minimum_Age__c' => 18 }
            );
            PW_RegistrationRequestDto booking = PW_EventOnlineTestKit.publicBooking(
                run.Id,
                adult.Id,
                'noa.park@example.org'
            );
            PW_AttendeeInputDto child = PW_EventOnlineTestKit.attendee('Leo', 'Park', adult.Id);
            child.minor = true;
            booking.attendees.add(child);
            try {
                service().registerPublic(booking);
                Assert.fail('A minor cannot take an adults-only ticket');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Evt_Too_Young', error.getLabelKey(), 'The refusal says someone is too young');
            }
            Assert.areEqual(0, PW_EventOnlineTestKit.registrationsOn(run.Id).size(), 'No Registration is created');
        }
    }

    @IsTest
    static void registerPublicIsRateLimitedPerEmail() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            PW_TestDataFactory.createRateLimitBuckets(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Rate_Limit_Bucket__c.PW_Bucket_Digest__c => PW_Digest.sha256Hex(
                            PW_EventRegistrationOnlineLimits.emailKey('noa.park@example.org')
                        ),
                        PW_Rate_Limit_Bucket__c.PW_Window_Start__c => Datetime.now(),
                        PW_Rate_Limit_Bucket__c.PW_Count__c => 30
                    }
                }
            );
            try {
                service().registerPublic(PW_EventOnlineTestKit.publicBooking(run.Id, adult.Id, 'noa.park@example.org'));
                Assert.fail('The 31st booking from one email in an hour is refused');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_Exception.LABEL_RATE_LIMITED, error.getLabelKey(), 'The refusal is the rate limit');
            }
            Assert.areEqual(0, PW_EventOnlineTestKit.registrationsOn(run.Id).size(), 'No Registration is created');
        }
    }

    @IsTest
    static void registerPublicRefusesAMissingOrBadEmail() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event('Spring Fun Run');
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            PW_RegistrationRequestDto longName = PW_EventOnlineTestKit.publicBooking(
                run.Id,
                adult.Id,
                'noa.park@example.org'
            );
            longName.firstName = 'x'.repeat(41);
            for (
                PW_RegistrationRequestDto booking : new List<PW_RegistrationRequestDto>{
                    PW_EventOnlineTestKit.publicBooking(run.Id, adult.Id, 'not-an-email'),
                    PW_EventOnlineTestKit.publicBooking(run.Id, adult.Id, null),
                    longName
                }
            ) {
                try {
                    service().registerPublic(booking);
                    Assert.fail('A booking without a good email or with a long name is refused');
                } catch (PW_Exception error) {
                    Assert.areEqual(
                        PW_Exception.LABEL_VALIDATION,
                        error.getLabelKey(),
                        'The refusal is a validation error'
                    );
                }
            }
            Assert.areEqual(0, PW_EventOnlineTestKit.registrationsOn(run.Id).size(), 'No Registration is created');
        }
    }

    // -------------------------------------------------------------------------------------------
    // promoteEventWaitlists
    // -------------------------------------------------------------------------------------------

    @IsTest
    static void promoteFillsFreedSpotsFromTheWaitlist() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event(
                'Spring Fun Run',
                21,
                new Map<String, Object>{ 'PW_Capacity__c' => 3 }
            );
            PW_Event__c swap = PW_EventOnlineTestKit.event(
                'Book Swap',
                21,
                new Map<String, Object>{ 'PW_Capacity__c' => 5 }
            );
            Contact cara = PW_EventOnlineTestKit.person('Cara', 'Diaz', 'cara.diaz@example.org');
            PW_EventOnlineTestKit.registration(
                run.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Party_Size__c' => 2 }
            );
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
            PW_EventOnlineTestKit.registration(
                swap.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Party_Size__c' => 5 }
            );
            PW_Registration__c eliBooking = PW_EventOnlineTestKit.registration(
                swap.Id,
                'Waitlisted',
                new Map<String, Object>{ 'PW_Waitlist_Position__c' => 1, 'PW_Check_In_Ref__c' => null }
            );
            Integer promoted = service().promoteEventWaitlists(new List<Id>{ run.Id, swap.Id });
            Assert.areEqual(1, promoted, 'One registration moved up');
            Assert.areEqual('Registered', PW_EventOnlineTestKit.reload(caraBooking.Id).PW_Status__c, 'Cara moved up');
            Assert.isNotNull(PW_EventOnlineTestKit.reload(caraBooking.Id).PW_Check_In_Ref__c, 'Cara has a QR code');
            Assert.areEqual(
                1,
                PW_EventOnlineTestKit.reload(devBooking.Id).PW_Waitlist_Position__c,
                'Dev is now first in line'
            );
            Assert.areEqual(
                'Waitlisted',
                PW_EventOnlineTestKit.reload(eliBooking.Id).PW_Status__c,
                'Eli is still waiting'
            );
            Assert.areEqual(1, sends.sent.size(), 'One ticket email is queued');
            Assert.areEqual(cara.Id, sends.sent[0].contactId, 'The ticket goes to Cara');
            Assert.areEqual(
                0,
                service().promoteEventWaitlists(new List<Id>{ swap.Id }),
                'A full event moves nobody up'
            );
            Assert.areEqual(0, service().promoteEventWaitlists(null), 'No events move nobody up');
        }
    }

    @IsTest
    static void promoteFillsFreedSpotsOn200EventsInOneCall() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            List<PW_Event__c> events = PW_TestDataFactoryEvents.event()
                .withStatus('Published')
                .put('PW_Capacity__c', 1)
                .insertMany(200);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            List<Id> eventIds = new List<Id>();
            for (PW_Event__c each : events) {
                eventIds.add(each.Id);
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Registration__c.PW_Event__c => each.Id,
                        PW_Registration__c.PW_Status__c => 'Waitlisted',
                        PW_Registration__c.PW_Waitlist_Position__c => 1,
                        PW_Registration__c.PW_Party_Size__c => 1
                    }
                );
            }
            PW_TestDataFactoryEvents.registration().insertRows(rows);
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            Integer cpuBefore = Limits.getCpuTime();
            Integer promoted = service().promoteEventWaitlists(eventIds);
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Integer cpu = Limits.getCpuTime() - cpuBefore;
            Test.stopTest();
            Assert.areEqual(200, promoted, 'Every waitlisted registration moved up');
            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM PW_Registration__c
                    WHERE PW_Event__c IN :eventIds AND PW_Status__c = 'Registered'
                    WITH SYSTEM_MODE
                ],
                'All 200 registrations are registered'
            );
            Assert.isTrue(queries <= 5, 'promoteEventWaitlists stays within 5 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 2, 'promoteEventWaitlists stays within 2 DML statements, used ' + dml);
            Assert.isTrue(cpu <= 3000, 'promoteEventWaitlists stays within 3000 ms of CPU, used ' + cpu);
        }
    }

    @IsTest
    static void promoteRefusesMoreThan200Events() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            List<Id> eventIds = new List<Id>();
            String prefix = PW_Event__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
            for (Integer i = 0; i < 201; i++) {
                eventIds.add(Id.valueOf(prefix + String.valueOf(i).leftPad(12, '0')));
            }
            try {
                service().promoteEventWaitlists(eventIds);
                Assert.fail('More than 200 events are refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'The refusal is too many');
            }
        }
    }

    @IsTest
    static void ticketCodesUseOnlyClearLettersAndDigits() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            String code = PW_EventRegistrationOnlineRules.newTicketCode();
            Assert.isTrue(
                Pattern.matches('[A-HJ-NP-Z2-9]{8}', code),
                'A ticket code is 8 easy-to-read characters: ' + code
            );
        }
    }

    /**
     * Records the templated sends instead of sending them.
     */

    // -------------------------------------------------------------------------------------------
    // EVT-010: the place in line and the sold-out answer
    // -------------------------------------------------------------------------------------------

    @IsTest
    static void registerMeAnswersThePlaceInLine() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = fullEvent('Spring Fun Run');
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            PW_EventOnlineTestKit.registration(
                run.Id,
                'Waitlisted',
                new Map<String, Object>{ 'PW_Waitlist_Position__c' => 1, 'PW_Check_In_Ref__c' => null }
            );
            PW_Event__c swap = PW_EventOnlineTestKit.event('Book Swap');
            PW_Ticket_Type__c seat = PW_EventOnlineTestKit.ticket(swap.Id, 'Seat', new Map<String, Object>());
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_RegistrationRequestDto booking = PW_EventOnlineTestKit.oneTicket(run.Id, adult.Id);
            booking.joinWaitlist = true;
            PW_RegistrationResultDto waiting = service().registerMe(PW_EventOnlineTestKit.signedIn(ana.Id), booking);
            PW_RegistrationResultDto booked = service()
                .registerMe(PW_EventOnlineTestKit.signedIn(ana.Id), PW_EventOnlineTestKit.oneTicket(swap.Id, seat.Id));
            PW_RegistrationResultDto cancelled = service()
                .cancelMyRegistration(PW_EventOnlineTestKit.signedIn(ana.Id), waiting.registrationId);
            Assert.areEqual('Waitlisted', waiting.status, 'Ana joined the waitlist');
            Assert.areEqual(2, waiting.waitlistPosition, 'Ana is second in line');
            Assert.areEqual('Registered', booked.status, 'Ana booked the Book Swap');
            Assert.isNull(booked.waitlistPosition, 'A booking has no place in line');
            Assert.areEqual('Cancelled', cancelled.status, 'Ana left the waitlist');
            Assert.isNull(cancelled.waitlistPosition, 'A cancelled booking has no place in line');
        }
    }

    @IsTest
    static void registerMeGivesTheNextPlaceAfter200PeopleWithinBudget() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = fullEvent('Spring Fun Run');
            PW_Ticket_Type__c adult = PW_EventOnlineTestKit.ticket(run.Id, 'Adult', new Map<String, Object>());
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer place = 1; place <= 200; place++) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Registration__c.PW_Waitlist_Position__c => place,
                        PW_Registration__c.PW_Check_In_Ref__c => null
                    }
                );
            }
            PW_TestDataFactoryEvents.registration()
                .withEvent(run.Id)
                .withStatus('Waitlisted')
                .withPartySize(1)
                .insertRows(rows);
            Contact ana = PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            PW_RegistrationRequestDto booking = PW_EventOnlineTestKit.oneTicket(run.Id, adult.Id);
            booking.joinWaitlist = true;
            Test.startTest();
            PW_RegistrationResultDto waiting = service().registerMe(PW_EventOnlineTestKit.signedIn(ana.Id), booking);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(201, waiting.waitlistPosition, 'Ana is behind the 200 people already waiting');
            Assert.isTrue(queries <= 9, 'registerMe stays within 9 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 5, 'registerMe stays within 5 DML statements, used ' + dml);
        }
    }

    @IsTest
    static void registerPublicRefusesASoldOutTicketTheSameForEveryEmail() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = PW_EventOnlineTestKit.event(
                'Spring Fun Run',
                21,
                new Map<String, Object>{ 'PW_Waitlist_Enabled__c' => true }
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
            PW_EventOnlineTestKit.person('Ana', 'Ruiz', 'ana.ruiz@example.org');
            List<String> answers = new List<String>();
            for (String email : new List<String>{ 'noa.park@example.org', 'ana.ruiz@example.org' }) {
                try {
                    service().registerPublic(PW_EventOnlineTestKit.publicBooking(run.Id, adult.Id, email));
                    Assert.fail('A sold-out ticket is refused for ' + email);
                } catch (PW_Exception error) {
                    answers.add(error.getLabelKey() + ' ' + error.getMessage());
                }
            }
            Assert.isTrue(answers[0].startsWith('PW_Error_Evt_Sold_Out'), 'The refusal is sold out: ' + answers[0]);
            Assert.areEqual(answers[0], answers[1], 'Known and unknown emails get the same answer');
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM Contact WHERE Email = 'noa.park@example.org' WITH SYSTEM_MODE],
                'No Contact is added for the new email'
            );
            Assert.areEqual(1, PW_EventOnlineTestKit.registrationsOn(run.Id).size(), 'No Registration is created');
            Assert.areEqual(0, sends.sent.size(), 'No email is queued');
        }
    }

    // An event with room for two that two people have already booked, with a waitlist.
    private static PW_Event__c fullEvent(String name) {
        PW_Event__c event = PW_EventOnlineTestKit.event(
            name,
            21,
            new Map<String, Object>{ 'PW_Capacity__c' => 2, 'PW_Waitlist_Enabled__c' => true }
        );
        PW_EventOnlineTestKit.registration(event.Id, 'Registered', new Map<String, Object>{ 'PW_Party_Size__c' => 2 });
        return event;
    }
}
