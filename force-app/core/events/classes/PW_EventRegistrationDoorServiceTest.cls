/**
 * Tests for PW_EventRegistrationDoorService, from the EVT-002 scenarios in
 * score/acceptance/evt.feature: scanning QR tickets at the door and registering walk-ups.
 */
@IsTest(testFor='ApexClass:PW_EventRegistrationDoorService')
private class PW_EventRegistrationDoorServiceTest {
    private static User eventStaff() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Event_Staff' });
    }

    private static PW_Event__c eventToday(String name) {
        return PW_TestDataFactoryEvents.event()
            .put('Name', name)
            .withStatus('Published')
            .withStart(Datetime.now().addHours(-1))
            .withEnd(Datetime.now().addHours(3))
            .insertOne();
    }

    private static PW_Registration__c ticket(Id eventId, String code, String status) {
        return PW_TestDataFactoryEvents.registration()
            .withEvent(eventId)
            .withStatus(status)
            .put('PW_Check_In_Ref__c', code)
            .insertOne();
    }

    private static PW_Ticket_Type__c adult(Id eventId, Integer capacity) {
        return PW_TestDataFactoryEvents.ticketType()
            .withEvent(eventId)
            .put('Name', 'Adult')
            .put('PW_Price__c', 0)
            .put('PW_Capacity__c', capacity)
            .insertOne();
    }

    private static PW_RegistrationRequestDto walkUp(Id eventId, Id ticketTypeId, String email) {
        PW_AttendeeInputDto maya = new PW_AttendeeInputDto();
        maya.firstName = 'Maya';
        maya.lastName = 'Lopez';
        maya.ticketTypeId = ticketTypeId;
        maya.minor = false;
        PW_RegistrationRequestDto request = new PW_RegistrationRequestDto();
        request.eventId = eventId;
        request.attendees = new List<PW_AttendeeInputDto>{ maya };
        request.email = email;
        request.firstName = 'Maya';
        request.lastName = 'Lopez';
        request.joinWaitlist = false;
        return request;
    }

    private static PW_Registration__c reread(Id registrationId) {
        return [
            SELECT
                PW_Status__c,
                PW_Source__c,
                PW_Party_Size__c,
                PW_Registrant__c,
                PW_Registrant__r.Name,
                PW_Registrant__r.Email,
                (SELECT PW_Checked_In_At__c, PW_Ticket_Type__c, PW_Contact__c FROM PW_Attendees__r)
            FROM PW_Registration__c
            WHERE Id = :registrationId
            WITH SYSTEM_MODE
        ];
    }

    private static String labelKeyOf(Exception error) {
        return error instanceof PW_Exception ? ((PW_Exception) error).getLabelKey() : error.getTypeName();
    }

    @IsTest
    static void scanTicketAdmitsTheWholeParty() {
        System.runAs(eventStaff()) {
            PW_Event__c run = eventToday('Spring Fun Run');
            Contact ana = PW_TestDataFactory.contact().put('FirstName', 'Ana').put('LastName', 'Ruiz').insertOne();
            PW_Registration__c registration = PW_TestDataFactoryEvents.registration()
                .withEvent(run.Id)
                .withRegistrant(ana.Id)
                .withPartySize(2)
                .put('PW_Check_In_Ref__c', 'K7Q2M9XA')
                .insertOne();
            PW_TestDataFactoryEvents.attendee().withRegistration(registration.Id).insertMany(2);
            Test.startTest();
            PW_ScanResultDto result = new PW_EventRegistrationDoorService().scanTicket(run.Id, 'k7q2m9xa ');
            Assert.isTrue(Limits.getQueries() <= 3, 'Scanning stays within 3 queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'Scanning stays within 2 DML statements');
            Test.stopTest();
            Assert.areEqual('Admitted', result.outcome, 'The ticket is good');
            Assert.areEqual('events.scan.admitted', result.messageKey, 'The scanner shows the admitted label');
            Assert.areEqual('Ana Ruiz', result.partyName, 'The scanner shows the party');
            Assert.areEqual(2, result.partySize, 'The scanner shows the party size');
            Assert.areEqual(registration.Id, result.registrationId, 'The answer names the registration');
            PW_Registration__c after = reread(registration.Id);
            Assert.areEqual('Attended', after.PW_Status__c, 'The registration is attended');
            for (PW_Attendee__c attendee : after.PW_Attendees__r) {
                Assert.isNotNull(attendee.PW_Checked_In_At__c, 'Each attendee is checked in');
            }
            PW_ScanResultDto again = new PW_EventRegistrationDoorService().scanTicket(run.Id, 'K7Q2M9XA');
            Assert.areEqual('AlreadyAdmitted', again.outcome, 'A second scan says already admitted');
            Assert.areEqual('events.scan.alreadyAdmitted', again.messageKey, 'The scanner says so');
        }
    }

    @IsTest
    static void scanTicketTurnsAwayWrongCancelledAndUnknownTickets() {
        System.runAs(eventStaff()) {
            PW_Event__c run = eventToday('Spring Fun Run');
            PW_Event__c swap = eventToday('Book Swap');
            PW_Registration__c book = ticket(swap.Id, 'BOOK0001', 'Registered');
            PW_Registration__c cancelled = ticket(run.Id, 'RUN00002', 'Cancelled');
            List<String> outcomes = new List<String>();
            List<String> keys = new List<String>();
            for (String code : new List<String>{ 'BOOK0001', 'RUN00002', 'NOPE9999' }) {
                PW_ScanResultDto result = new PW_EventRegistrationDoorService().scanTicket(run.Id, code);
                outcomes.add(result.outcome);
                keys.add(result.messageKey);
            }
            Assert.areEqual(new List<String>{ 'WrongEvent', 'Cancelled', 'NotFound' }, outcomes, 'None is admitted');
            Assert.areEqual(
                new List<String>{ 'events.scan.wrongEvent', 'events.scan.cancelled', 'events.scan.notFound' },
                keys,
                'Each outcome has its label'
            );
            Assert.areEqual('Registered', reread(book.Id).PW_Status__c, 'The other event ticket is unchanged');
            Assert.areEqual('Cancelled', reread(cancelled.Id).PW_Status__c, 'The cancelled ticket is unchanged');
        }
    }

    @IsTest
    static void scanTicketRefusesABlankOrLongCode() {
        System.runAs(eventStaff()) {
            PW_Event__c run = eventToday('Spring Fun Run');
            Integer refused = 0;
            for (String code : new List<String>{ ' ', 'A'.repeat(65), null }) {
                try {
                    new PW_EventRegistrationDoorService().scanTicket(run.Id, code);
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'The code is refused');
                    refused++;
                }
            }
            Assert.areEqual(3, refused, 'Every bad code is refused');
        }
    }

    @IsTest
    static void scanTicketRunsInUserMode() {
        PW_Registration__c registration;
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(una) {
            PW_Event__c run = eventToday('Spring Fun Run');
            registration = ticket(run.Id, 'K7Q2M9XA', 'Registered');
            PW_TestDataFactoryEvents.attendee().withRegistration(registration.Id).insertOne();
            try {
                new PW_EventRegistrationDoorService().scanTicket(run.Id, 'K7Q2M9XA');
                Assert.fail('A user without event access is refused');
            } catch (Exception error) {
                Assert.isNotNull(error.getMessage(), 'The user-mode read refuses the call');
            }
        }
        PW_Registration__c after = reread(registration.Id);
        Assert.areEqual('Registered', after.PW_Status__c, 'The registration is unchanged');
        Assert.isNull(after.PW_Attendees__r[0].PW_Checked_In_At__c, 'No one is checked in');
    }

    @IsTest
    static void scanTicketWith200RegistrationsAdmitsOnlyTheOneScanned() {
        System.runAs(eventStaff()) {
            PW_Event__c run = eventToday('Spring Fun Run');
            List<PW_Registration__c> registrations = PW_TestDataFactoryEvents.registration()
                .withEvent(run.Id)
                .insertMany(200);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (PW_Registration__c registration : registrations) {
                rows.add(new Map<SObjectField, Object>{ PW_Attendee__c.PW_Registration__c => registration.Id });
            }
            PW_TestDataFactoryEvents.attendee().insertRows(rows);
            PW_Registration__c chosen = [
                SELECT Id, PW_Check_In_Ref__c
                FROM PW_Registration__c
                WHERE Id = :registrations[136].Id
                WITH SYSTEM_MODE
            ];
            Test.startTest();
            PW_ScanResultDto result = new PW_EventRegistrationDoorService()
                .scanTicket(run.Id, chosen.PW_Check_In_Ref__c);
            Assert.isTrue(Limits.getQueries() <= 3, 'Scanning stays within 3 queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'Scanning stays within 2 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 500, 'Scanning stays within 500 ms of CPU');
            Test.stopTest();
            Assert.areEqual('Admitted', result.outcome, 'The scanned ticket is admitted');
            Assert.areEqual(chosen.Id, result.registrationId, 'The answer names the scanned registration');
            Assert.areEqual(
                1,
                [
                    SELECT COUNT()
                    FROM PW_Registration__c
                    WHERE PW_Event__c = :run.Id AND PW_Status__c = 'Attended'
                    WITH SYSTEM_MODE
                    LIMIT 201
                ],
                'Only the scanned registration is attended'
            );
        }
    }

    @IsTest
    static void registerWalkUpMakesTheContactRegistrationAndAttendee() {
        System.runAs(eventStaff()) {
            PW_Event__c run = eventToday('Spring Fun Run');
            PW_Ticket_Type__c ticketType = adult(run.Id, 10);
            Test.startTest();
            PW_RegistrationResultDto result = new PW_EventRegistrationDoorService()
                .registerWalkUp(walkUp(run.Id, ticketType.Id, 'maya.lopez@example.org'));
            Assert.isTrue(Limits.getQueries() <= 6, 'A walk-up stays within 6 queries');
            Assert.isTrue(Limits.getDmlStatements() <= 3, 'A walk-up stays within 3 DML statements');
            Test.stopTest();
            Assert.areEqual('Registered', result.status, 'Maya is registered');
            Assert.isNotNull(result.ticketCode, 'Maya gets a ticket code');
            Assert.isFalse(result.paymentRequired, 'A free ticket needs no payment');
            PW_Registration__c saved = reread(result.registrationId);
            Assert.areEqual('Walk-Up', saved.PW_Source__c, 'The source is Walk-Up');
            Assert.areEqual(1, saved.PW_Party_Size__c, 'The party is one person');
            Assert.areEqual('Maya Lopez', saved.PW_Registrant__r.Name, 'A Contact is made for Maya');
            Assert.areEqual('maya.lopez@example.org', saved.PW_Registrant__r.Email, 'with her email');
            Assert.areEqual(1, saved.PW_Attendees__r.size(), 'Maya is the one attendee');
            Assert.areEqual(ticketType.Id, saved.PW_Attendees__r[0].PW_Ticket_Type__c, 'on an Adult ticket');
            Assert.areEqual(saved.PW_Registrant__c, saved.PW_Attendees__r[0].PW_Contact__c, 'The attendee is Maya');
        }
    }

    @IsTest
    static void registerWalkUpUsesTheKnownContact() {
        System.runAs(eventStaff()) {
            PW_Event__c run = eventToday('Spring Fun Run');
            PW_Ticket_Type__c ticketType = adult(run.Id, null);
            Contact ana = PW_TestDataFactory.contact()
                .put('FirstName', 'Ana')
                .put('LastName', 'Ruiz')
                .put('Email', 'ana.ruiz@example.org')
                .insertOne();
            Integer contactsBefore = [SELECT COUNT() FROM Contact WITH SYSTEM_MODE LIMIT 1000];
            PW_RegistrationRequestDto request = walkUp(run.Id, ticketType.Id, 'ana.ruiz@example.org');
            request.firstName = 'Ana';
            request.lastName = 'Ruiz';
            PW_RegistrationResultDto result = new PW_EventRegistrationDoorService().registerWalkUp(request);
            Assert.areEqual(
                contactsBefore,
                [SELECT COUNT() FROM Contact WITH SYSTEM_MODE LIMIT 1000],
                'No new Contact'
            );
            Assert.areEqual(ana.Id, reread(result.registrationId).PW_Registrant__c, 'Ana is the registrant');
        }
    }

    @IsTest
    static void registerWalkUpIsRefusedWhenSoldOut() {
        System.runAs(eventStaff()) {
            PW_Event__c run = eventToday('Spring Fun Run');
            PW_Ticket_Type__c ticketType = adult(run.Id, 2);
            PW_TestDataFactoryEvents.registration()
                .withEvent(run.Id)
                .put('PW_Ticket_Type__c', ticketType.Id)
                .insertMany(2);
            Integer contactsBefore = [SELECT COUNT() FROM Contact WITH SYSTEM_MODE LIMIT 1000];
            try {
                new PW_EventRegistrationDoorService()
                    .registerWalkUp(walkUp(run.Id, ticketType.Id, 'maya.lopez@example.org'));
                Assert.fail('A sold-out ticket is refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Evt_Sold_Out', error.getLabelKey(), 'The answer says sold out');
            }
            Assert.areEqual(
                contactsBefore,
                [SELECT COUNT() FROM Contact WITH SYSTEM_MODE LIMIT 1000],
                'No Contact is made'
            );
            Assert.areEqual(
                2,
                [SELECT COUNT() FROM PW_Registration__c WHERE PW_Event__c = :run.Id WITH SYSTEM_MODE LIMIT 10],
                'No Registration is made'
            );
            PW_RegistrationRequestDto waitlist = walkUp(run.Id, ticketType.Id, null);
            waitlist.joinWaitlist = true;
            PW_RegistrationResultDto result = new PW_EventRegistrationDoorService().registerWalkUp(waitlist);
            Assert.areEqual('Waitlisted', result.status, 'A walk-up may join the waitlist instead');
            Assert.isNull(result.ticketCode, 'A waitlist place has no ticket yet');
        }
    }

    @IsTest
    static void registerWalkUpRefusesBadAnswers() {
        System.runAs(eventStaff()) {
            PW_Event__c run = eventToday('Spring Fun Run');
            PW_Ticket_Type__c ticketType = adult(run.Id, null);
            PW_Ticket_Type__c otherTicket = adult(eventToday('Book Swap').Id, null);
            PW_Event__c draft = PW_TestDataFactoryEvents.event().insertOne();
            PW_RegistrationRequestDto empty = walkUp(run.Id, ticketType.Id, null);
            empty.attendees = new List<PW_AttendeeInputDto>();
            empty.lastName = null;
            PW_RegistrationRequestDto badEmail = walkUp(run.Id, ticketType.Id, 'not an email');
            PW_RegistrationRequestDto wrongTicket = walkUp(run.Id, otherTicket.Id, null);
            PW_RegistrationRequestDto notOpen = walkUp(draft.Id, ticketType.Id, null);
            List<String> keys = new List<String>();
            for (
                PW_RegistrationRequestDto request : new List<PW_RegistrationRequestDto>{
                    empty,
                    badEmail,
                    wrongTicket,
                    notOpen,
                    null
                }
            ) {
                try {
                    new PW_EventRegistrationDoorService().registerWalkUp(request);
                } catch (Exception error) {
                    keys.add(labelKeyOf(error));
                }
            }
            Assert.areEqual(5, keys.size(), 'Every bad walk-up is refused');
            Assert.areEqual(new Set<String>{ 'PW_Error_Validation' }, new Set<String>(keys), 'as a validation error');
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Registration__c WHERE PW_Event__c = :run.Id WITH SYSTEM_MODE LIMIT 10],
                'No Registration is made'
            );
        }
    }

    @IsTest
    static void ticketCodesAreTenUnambiguousCharacters() {
        System.runAs(eventStaff()) {
            Set<String> codes = new Set<String>();
            for (Integer i = 0; i < 50; i++) {
                String code = PW_EventRegistrationDoorService.newTicketCode();
                Assert.isTrue(
                    Pattern.matches('[A-HJ-NP-Z2-9]{10}', code),
                    'A code uses only clear characters: ' + code
                );
                codes.add(code);
            }
            Assert.areEqual(50, codes.size(), 'Codes do not repeat');
        }
    }
}
