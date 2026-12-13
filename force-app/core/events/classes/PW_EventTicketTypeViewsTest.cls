/**
 * EventView.ticketTypes (EVT-009): each active ticket type with its price and the seats it has left,
 * in saveEventDraft, publishEvent, and listEvents.
 */
@IsTest(
    testFor='ApexClass:PW_EventTicketTypeViews, ApexClass:PW_EventRegistrationSetupService, ApexClass:PW_EventRegistrationSetupSelector'
)
private class PW_EventTicketTypeViewsTest {
    private static final Datetime DAY = Datetime.newInstance(Date.today().addDays(21), Time.newInstance(9, 0, 0, 0));

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_EventRegistrationSetupService service() {
        return new PW_EventRegistrationSetupService();
    }

    private static PW_EventDraftDto draft(Id programId) {
        PW_TicketTypeDraftDto general = new PW_TicketTypeDraftDto();
        general.name = 'General';
        general.price = 0;
        general.capacity = 60;
        general.requiresWaiver = false;
        PW_EventDraftDto answers = new PW_EventDraftDto();
        answers.programId = programId;
        answers.name = 'Book Swap';
        answers.eventType = 'Attendee';
        answers.startsAt = DAY;
        answers.endsAt = DAY.addHours(2);
        answers.sessions = new List<PW_SessionDraftDto>();
        answers.ticketTypes = new List<PW_TicketTypeDraftDto>{ general };
        return answers;
    }

    private static User eventStaff() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Event_Staff' });
    }

    private static PW_TestDataFactoryEvents.TicketTypeBuilder ticketType(Id eventId, String name) {
        return PW_TestDataFactoryEvents.ticketType().withEvent(eventId).put('Name', name).put('PW_Active__c', true);
    }

    private static void book(PW_Ticket_Type__c ticket, List<String> statuses, List<Decimal> partySizes) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < statuses.size(); index++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Registration__c.PW_Event__c => ticket.PW_Event__c,
                    PW_Registration__c.PW_Ticket_Type__c => ticket.Id,
                    PW_Registration__c.PW_Status__c => statuses[index],
                    PW_Registration__c.PW_Party_Size__c => partySizes[index]
                }
            );
        }
        PW_TestDataFactoryEvents.registration().insertRows(rows);
    }

    private static PW_EventQueryDto today() {
        PW_EventQueryDto query = new PW_EventQueryDto();
        query.range = new PW_DateRangeDto();
        query.range.startDate = Date.today();
        query.range.endDate = Date.today();
        return query;
    }

    @IsTest
    static void staffSeeEachTicketTypeWithTheSeatsItHasLeft() {
        User staff = eventStaff();
        Datetime noon = Datetime.newInstance(Date.today(), Time.newInstance(12, 0, 0, 0));
        PW_Event__c run;
        System.runAs(admin()) {
            run = PW_TestDataFactoryEvents.event()
                .withStart(noon)
                .withEnd(noon.addHours(2))
                .withStatus('Published')
                .put('Name', 'Spring Fun Run')
                .insertOne();
            PW_Ticket_Type__c adult = ticketType(run.Id, 'Adult')
                .put('PW_Price__c', 0)
                .put('PW_Capacity__c', 50)
                .insertOne();
            ticketType(run.Id, 'Supporter').put('PW_Price__c', 25.00).insertOne();
            PW_Ticket_Type__c comp = ticketType(run.Id, 'Staff Comp').put('PW_Price__c', 0).insertOne();
            Database.update(new PW_Ticket_Type__c(Id = comp.Id, PW_Active__c = false), AccessLevel.SYSTEM_MODE);
            List<String> statuses = new List<String>();
            List<Decimal> sizes = new List<Decimal>();
            for (Integer index = 0; index < 10; index++) {
                statuses.add('Registered');
                sizes.add(null);
            }
            statuses.addAll(new List<String>{ 'Registered', 'Cancelled', 'Waitlisted' });
            sizes.addAll(new List<Decimal>{ 2, 3, 1 });
            book(adult, statuses, sizes);
        }
        System.runAs(staff) {
            Test.startTest();
            List<PW_EventViewDto> views = service().listEvents(today());
            Assert.isTrue(Limits.getQueries() <= 4, 'Listing stays within 4 queries');
            Test.stopTest();

            Assert.areEqual(1, views.size(), 'Today has one event');
            List<PW_EventTicketTypeViewDto> tickets = views[0].ticketTypes;
            Assert.areEqual(2, tickets.size(), 'Only active ticket types, so not Staff Comp');
            Assert.areEqual('Adult', tickets[0].name, 'The free ticket comes first');
            Assert.isTrue(tickets[0].price == 0, 'Adult is free');
            Assert.areEqual(38, tickets[0].remaining, '50 less 12 seats taken');
            Assert.areEqual('Supporter', tickets[1].name, 'Then the paid ticket');
            Assert.isTrue(tickets[1].price == 25.00, 'Supporter costs 25');
            Assert.isNull(tickets[1].remaining, 'No capacity, so no count of seats left');
        }
    }

    @IsTest
    static void aSoldOutTicketTypeHasNoSeatsLeftAndSaveAndPublishAnswerTicketTypes() {
        System.runAs(admin()) {
            PW_Event__c event = PW_TestDataFactoryEvents.event().withStart(DAY).withEnd(DAY.addHours(4)).insertOne();
            PW_Ticket_Type__c small = ticketType(event.Id, 'Small Group')
                .put('PW_Price__c', 0)
                .put('PW_Capacity__c', 2)
                .insertOne();
            book(small, new List<String>{ 'Attended', 'Registered' }, new List<Decimal>{ 2, 1 });

            Test.startTest();
            PW_EventViewDto published = service().publishEvent(event.Id);
            PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
            PW_EventViewDto saved = service().saveEventDraft(draft(program.Id));
            Test.stopTest();

            Assert.areEqual(1, published.ticketTypes.size(), 'Publish answers the ticket type');
            Assert.areEqual(0, published.ticketTypes[0].remaining, 'Over-booked still shows 0, never less');
            Assert.areEqual(1, saved.ticketTypes.size(), 'Save answers the ticket type it saved');
            Assert.areEqual(60, saved.ticketTypes[0].remaining, 'A new ticket type has every seat left');
            Assert.isNotNull(saved.ticketTypes[0].ticketTypeId, 'Each saved ticket type has its Id');
        }
    }

    @IsTest
    static void listsTwoHundredEventsWithThreeTicketTypesEachWithinFourQueries() {
        Datetime noon = Datetime.newInstance(Date.today(), Time.newInstance(12, 0, 0, 0));
        System.runAs(admin()) {
            PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
            List<Map<SObjectField, Object>> eventRows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < 200; index++) {
                eventRows.add(
                    new Map<SObjectField, Object>{
                        PW_Event__c.PW_Program__c => program.Id,
                        PW_Event__c.PW_Start__c => noon,
                        PW_Event__c.PW_End__c => noon.addHours(1),
                        PW_Event__c.PW_Status__c => 'Published'
                    }
                );
            }
            List<PW_Event__c> events = PW_TestDataFactoryEvents.event().insertRows(eventRows);
            List<Map<SObjectField, Object>> ticketRows = new List<Map<SObjectField, Object>>();
            for (PW_Event__c event : events) {
                for (Integer price = 0; price < 3; price++) {
                    ticketRows.add(
                        new Map<SObjectField, Object>{
                            PW_Ticket_Type__c.PW_Event__c => event.Id,
                            PW_Ticket_Type__c.PW_Price__c => price,
                            PW_Ticket_Type__c.PW_Capacity__c => 10,
                            PW_Ticket_Type__c.PW_Active__c => true
                        }
                    );
                }
            }
            PW_TestDataFactoryEvents.ticketType().insertRows(ticketRows);

            Test.startTest();
            List<PW_EventViewDto> views = service().listEvents(today());
            Assert.isTrue(Limits.getQueries() <= 4, 'Listing 200 events stays within 4 queries');
            Test.stopTest();

            Assert.areEqual(200, views.size(), 'Every event');
            for (PW_EventViewDto view : views) {
                Assert.areEqual(3, view.ticketTypes.size(), 'Three ticket types each');
                Assert.areEqual(10, view.ticketTypes[2].remaining, 'Nothing booked yet');
            }
        }
    }
}
