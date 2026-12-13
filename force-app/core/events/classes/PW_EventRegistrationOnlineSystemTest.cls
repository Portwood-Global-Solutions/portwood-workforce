/**
 * Tests for PW_EventRegistrationOnlineSystem: the portal's reads and writes work for a user with no
 * object access, like the site guest user, and stay within what the service asks for.
 */
@IsTest(testFor='ApexClass:PW_EventRegistrationOnlineSystem')
private class PW_EventRegistrationOnlineSystemTest {
    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_Event__c publishedEvent(String name) {
        return PW_TestDataFactoryEvents.event()
            .withStatus('Published')
            .withStart(Datetime.now().addDays(21))
            .withEnd(Datetime.now().addDays(21).addHours(3))
            .put('Name', name)
            .put('PW_Show_On_Portal__c', true)
            .put('PW_Visibility__c', 'Public')
            .insertOne();
    }

    private static PW_EventRegistrationOnlineSystem.PublicFilter nextYear() {
        PW_EventRegistrationOnlineSystem.PublicFilter filter = new PW_EventRegistrationOnlineSystem.PublicFilter();
        filter.fromTime = Datetime.now();
        filter.toTime = Datetime.now().addYears(1);
        filter.maxEvents = 200;
        return filter;
    }

    @IsTest
    static void aUserWithNoObjectAccessReadsPublishedEvents() {
        PW_Event__c run = publishedEvent('Spring Fun Run');
        PW_TestDataFactoryEvents.ticketType().withEvent(run.Id).put('Name', 'Adult').insertOne();
        PW_TestDataFactoryEvents.registration().withEvent(run.Id).withStatus('Registered').withPartySize(1).insertOne();
        System.runAs(guestLike()) {
            List<PW_Event__c> events = PW_EventRegistrationOnlineSystem.publicEvents(nextYear());
            Assert.areEqual(1, events.size(), 'The published event is read without object access');
            Assert.areEqual(1, events[0].PW_Ticket_Types__r.size(), 'Its ticket types come with it');
            Assert.areEqual(
                1,
                PW_EventRegistrationOnlineSystem.liveRegistrations(new Set<Id>{ run.Id }).size(),
                'Its registrations are counted'
            );
        }
    }

    @IsTest
    static void filtersNarrowThePublicList() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_Event__c run = publishedEvent('Spring Fun Run');
            publishedEvent('Book Swap');
            PW_EventRegistrationOnlineSystem.PublicFilter filter = nextYear();
            filter.searchText = 'Swap';
            Assert.areEqual(
                1,
                PW_EventRegistrationOnlineSystem.publicEvents(filter).size(),
                'Search text narrows the list'
            );
            filter = nextYear();
            filter.chapterIds = new Set<Id>{ PW_TestDataFactoryPrograms.chapter().insertOne().Id };
            Assert.areEqual(
                0,
                PW_EventRegistrationOnlineSystem.publicEvents(filter).size(),
                'A chapter with no programs lists nothing'
            );
            filter = nextYear();
            filter.programIds = new Set<Id>{
                [SELECT PW_Program__c FROM PW_Event__c WHERE Id = :run.Id WITH SYSTEM_MODE]
                .PW_Program__c
            };
            Assert.isFalse(
                PW_EventRegistrationOnlineSystem.publicEvents(filter).isEmpty(),
                'A program lists its events'
            );
        }
    }

    @IsTest
    static void aPublicBookingFindsOrAddsTheContact() {
        Contact ana = PW_TestDataFactory.contact().withEmail('ana.ruiz@example.org').insertOne();
        System.runAs(guestLike()) {
            Assert.areEqual(
                ana.Id,
                PW_EventRegistrationOnlineSystem.contactForEmail('ana.ruiz@example.org', 'Ana', 'Ruiz'),
                'A known email finds its Contact'
            );
            Id added = PW_EventRegistrationOnlineSystem.contactForEmail('noa.park@example.org', 'Noa', 'Park');
            Assert.areNotEqual(ana.Id, added, 'An unknown email adds a Contact');
        }
        Contact noa = [
            SELECT FirstName, LastName, Email
            FROM Contact
            WHERE Email = 'noa.park@example.org'
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Park', noa.LastName, 'The new Contact has the name given');
    }

    @IsTest
    static void aBookingSavesItsRegistrationAndAttendees() {
        PW_Event__c run = publishedEvent('Spring Fun Run');
        PW_Ticket_Type__c adult = PW_TestDataFactoryEvents.ticketType()
            .withEvent(run.Id)
            .put('Name', 'Adult')
            .insertOne();
        Contact ana = PW_TestDataFactory.contact().withEmail('ana.ruiz@example.org').insertOne();
        PW_RegistrationRequestDto request = new PW_RegistrationRequestDto();
        request.eventId = run.Id;
        request.attendees = new List<PW_AttendeeInputDto>();
        for (String first : new List<String>{ 'Ana', 'Leo' }) {
            PW_AttendeeInputDto person = new PW_AttendeeInputDto();
            person.firstName = first;
            person.lastName = 'Ruiz';
            person.ticketTypeId = adult.Id;
            request.attendees.add(person);
        }
        PW_EventRegistrationOnlineBooking booking = new PW_EventRegistrationOnlineBooking(run.Id, request);
        booking.setRegistrant(ana.Id);
        booking.registration.PW_Status__c = 'Registered';
        System.runAs(guestLike()) {
            PW_EventRegistrationOnlineSystem.saveBooking(booking);
            List<PW_Registration__c> saved = PW_EventRegistrationOnlineSystem.registrationsFor(ana.Id, 10);
            Assert.areEqual(1, saved.size(), 'The booking is saved without object access');
            Assert.areEqual(2, saved[0].PW_Attendees__r.size(), 'Both attendees are saved');
            PW_EventRegistrationOnlineSystem.updateRegistrations(
                new List<PW_Registration__c>{ new PW_Registration__c(Id = saved[0].Id, PW_Status__c = 'Cancelled') }
            );
            Assert.areEqual(
                'Cancelled',
                PW_EventRegistrationOnlineSystem.registrationsById(new Set<Id>{ saved[0].Id })[0].PW_Status__c,
                'A change is saved without object access'
            );
            Assert.isFalse(PW_EventRegistrationOnlineSystem.isInvited(run.Id, ana.Id), 'Ana has no invite');
        }
    }
}
