/**
 * Tests for the Setup part of EventRegistration: saving, publishing, and listing events, and the
 * Campaign Member sync. Records come from PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_EventRegistrationSetupService, ApexClass:PW_EventRegistrationSetupSelector')
private class PW_EventRegistrationSetupServiceTest {
    private static final Datetime DAY = Datetime.newInstance(Date.today().addDays(21), Time.newInstance(9, 0, 0, 0));

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_EventRegistrationSetupService service() {
        return new PW_EventRegistrationSetupService();
    }

    private static PW_EventDraftDto draft(Id programId) {
        PW_EventDraftDto draft = new PW_EventDraftDto();
        draft.programId = programId;
        draft.name = 'Spring Fun Run';
        draft.eventType = 'Attendee';
        draft.startsAt = DAY;
        draft.endsAt = DAY.addHours(4);
        draft.capacity = 150;
        draft.registrationCloses = DAY.addHours(-16);
        draft.sessions = new List<PW_SessionDraftDto>{ session('5K Run', 0, 90), session('Kids Dash', 120, 30) };
        draft.sessions[0].capacity = 100;
        draft.sessions[1].capacity = 40;
        draft.ticketTypes = new List<PW_TicketTypeDraftDto>{ ticket('Adult', 0, null), ticket('Supporter', 25, 50) };
        return draft;
    }

    private static PW_SessionDraftDto session(String name, Integer startMinute, Integer minutes) {
        PW_SessionDraftDto row = new PW_SessionDraftDto();
        row.name = name;
        row.startsAt = DAY.addMinutes(startMinute);
        row.endsAt = DAY.addMinutes(startMinute + minutes);
        return row;
    }

    private static PW_TicketTypeDraftDto ticket(String name, Decimal price, Integer capacity) {
        PW_TicketTypeDraftDto row = new PW_TicketTypeDraftDto();
        row.name = name;
        row.price = price;
        row.capacity = capacity;
        row.requiresWaiver = false;
        return row;
    }

    private static String refusalOf(PW_EventDraftDto input) {
        try {
            service().saveEventDraft(input);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static String publishRefusal(Id eventId) {
        try {
            service().publishEvent(eventId);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static Integer eventCount() {
        return [SELECT COUNT() FROM PW_Event__c WITH SYSTEM_MODE LIMIT 1000];
    }

    private static PW_Event__c draftEvent(Decimal price) {
        PW_Event__c event = PW_TestDataFactoryEvents.event().withStart(DAY).withEnd(DAY.addHours(4)).insertOne();
        if (price != null) {
            PW_TestDataFactoryEvents.ticketType().withEvent(event.Id).put('PW_Price__c', price).insertOne();
        }
        return event;
    }

    private static Campaign campaign() {
        return (Campaign) new PW_TestDataFactoryEngine(Campaign.SObjectType)
            .byPattern('Name', 'Spring Fun Run {n}')
            .insertRecords(1)[0];
    }

    @IsTest
    static void savesTheWizardAnswersAndUpdatesOnTheSecondSave() {
        System.runAs(coordinator()) {
            PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Location__c hall = PW_TestDataFactoryPrograms.location().put('Name', 'Riverside Hall').insertOne();
            PW_EventDraftDto input = draft(program.Id);
            input.locationId = hall.Id;
            Test.startTest();
            PW_EventViewDto view = service().saveEventDraft(input);
            Assert.isTrue(Limits.getQueries() <= 5 && Limits.getDmlStatements() <= 3, 'Save stays within its budget');
            Test.stopTest();

            PW_Event__c saved = [
                SELECT
                    Name,
                    PW_Status__c,
                    PW_Event_Type__c,
                    PW_Capacity__c,
                    PW_Program__c,
                    (SELECT Name, PW_Capacity__c FROM PW_Sessions__r ORDER BY Name),
                    (SELECT Name, PW_Price__c, PW_Capacity__c FROM PW_Ticket_Types__r ORDER BY Name)
                FROM PW_Event__c
                WHERE Id = :view.eventId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Draft', saved.PW_Status__c, 'A new event is a draft');
            Assert.areEqual('Attendee', saved.PW_Event_Type__c, 'The type is saved');
            Assert.areEqual(150, saved.PW_Capacity__c, 'The capacity is saved');
            Assert.areEqual(program.Id, saved.PW_Program__c, 'The event is under the program');
            Assert.areEqual(2, saved.PW_Sessions__r.size(), 'Two sessions are saved');
            Assert.areEqual(100, saved.PW_Sessions__r[0].PW_Capacity__c, 'Session capacity is saved');
            Assert.areEqual(25, saved.PW_Ticket_Types__r[1].PW_Price__c, 'The ticket price is saved');
            Assert.areEqual(50, saved.PW_Ticket_Types__r[1].PW_Capacity__c, 'The ticket capacity is saved');
            Assert.areEqual('Draft', view.status, 'The answer is a draft');
            Assert.areEqual('Riverside Hall', view.locationName, 'The answer names the place');
            Assert.areEqual(0, view.registered + view.waitlisted + view.checkedIn, 'No one has registered');
            Assert.isNull(view.publicUrl, 'A draft has no public page');

            input.eventId = view.eventId;
            input.name = 'Spring Fun Run 2027';
            input.sessions = new List<PW_SessionDraftDto>{ session('5K Run', 0, 90) };
            input.sessions[0].capacity = 80;
            input.sessions[0].sessionId = saved.PW_Sessions__r[0].Id;
            input.ticketTypes = new List<PW_TicketTypeDraftDto>{ ticket('Adult', 0, null) };
            input.ticketTypes[0].ticketTypeId = saved.PW_Ticket_Types__r[0].Id;
            service().saveEventDraft(input);

            Assert.areEqual(1, eventCount(), 'The second save creates no second event');
            PW_Event__c updated = [
                SELECT
                    Name,
                    (SELECT PW_Capacity__c FROM PW_Sessions__r),
                    (SELECT PW_Active__c FROM PW_Ticket_Types__r WHERE PW_Active__c = TRUE)
                FROM PW_Event__c
                WHERE Id = :view.eventId
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Spring Fun Run 2027', updated.Name, 'The name is updated');
            Assert.areEqual(1, updated.PW_Sessions__r.size(), 'A dropped session is removed');
            Assert.areEqual(80, updated.PW_Sessions__r[0].PW_Capacity__c, 'A kept session is updated');
            Assert.areEqual(1, updated.PW_Ticket_Types__r.size(), 'A dropped ticket type is turned off');
        }
    }

    @IsTest
    static void refusesTimesThatEndBeforeTheyStart() {
        System.runAs(coordinator()) {
            PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
            PW_EventDraftDto backwards = draft(program.Id);
            backwards.endsAt = DAY.addHours(-4);
            Assert.areEqual('PW_Error_Shf_Ends_Before_Start', refusalOf(backwards), 'The event ends before it starts');
            PW_EventDraftDto badSession = draft(program.Id);
            badSession.sessions[0].endsAt = badSession.sessions[0].startsAt.addMinutes(-90);
            Assert.areEqual('PW_Error_Shf_Ends_Before_Start', refusalOf(badSession), 'A session ends before it starts');
            Assert.areEqual(0, eventCount(), 'No event is created');
        }
    }

    @IsTest
    static void refusesMissingOrOutOfRangeAnswers() {
        System.runAs(coordinator()) {
            PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
            PW_EventDraftDto blank = draft(program.Id);
            blank.name = ' ';
            PW_EventDraftDto negative = draft(program.Id);
            negative.ticketTypes[0].price = -5;
            PW_EventDraftDto badLink = draft(program.Id);
            badLink.virtualLink = 'ftp://example.org';
            PW_EventDraftDto badSession = draft(program.Id);
            badSession.sessions[0].room = 'R'.repeat(81);
            PW_EventDraftDto badPlace = draft(program.Id);
            badPlace.locationId = program.Id;
            PW_EventDraftDto foreignTicket = draft(program.Id);
            foreignTicket.ticketTypes[0].ticketTypeId = [
                SELECT Id
                FROM PW_Ticket_Type__c
                WHERE PW_Event__c = :draftEvent(0).Id
                WITH SYSTEM_MODE
            ]
            .Id;
            for (
                PW_EventDraftDto input : new List<PW_EventDraftDto>{
                    null,
                    blank,
                    negative,
                    badLink,
                    badSession,
                    badPlace,
                    draft(null)
                }
            ) {
                Assert.areEqual('PW_Error_Validation', refusalOf(input), 'The answers are refused');
            }
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(foreignTicket),
                'A new event cannot claim a ticket of another event'
            );
            Assert.areEqual(1, eventCount(), 'Only the other event exists');
        }
    }

    @IsTest
    static void refusesAUserWithNoPortwoodAccess() {
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
        System.runAs(outsider) {
            Assert.areEqual('PW_Error_Not_Authorized', refusalOf(draft(program.Id)), 'Saving is refused');
            try {
                service().listEvents(new PW_EventQueryDto());
                Assert.fail('Listing is refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Not_Authorized', error.getLabelKey(), 'Listing is refused the same way');
            }
        }
        Assert.areEqual(0, eventCount(), 'Nothing is created');
    }

    @IsTest
    static void publishesAnEventAndSetsUpItsCampaign() {
        System.runAs(admin()) {
            Campaign drive = campaign();
            PW_Event__c event = draftEvent(0);
            Database.update(new PW_Event__c(Id = event.Id, PW_Campaign__c = drive.Id), AccessLevel.SYSTEM_MODE);
            Test.startTest();
            PW_EventViewDto view = service().publishEvent(event.Id);
            Assert.isTrue(
                Limits.getQueries() <= 5 && Limits.getDmlStatements() <= 3,
                'Publish stays within its budget'
            );
            Test.stopTest();

            Assert.areEqual('Published', view.status, 'The answer is published');
            Assert.isTrue(view.publicUrl.endsWith('#/events/' + event.Id), 'The public page is the portal event page');
            Assert.areEqual(
                'Published',
                [SELECT PW_Status__c FROM PW_Event__c WHERE Id = :event.Id WITH SYSTEM_MODE].PW_Status__c,
                'Saved'
            );
            Assert.isTrue(
                [SELECT IsActive FROM Campaign WHERE Id = :drive.Id WITH SYSTEM_MODE].IsActive,
                'The Campaign is turned on'
            );
            Map<String, Boolean> responded = new Map<String, Boolean>();
            for (CampaignMemberStatus status : [
                SELECT Label, HasResponded
                FROM CampaignMemberStatus
                WHERE CampaignId = :drive.Id
                WITH SYSTEM_MODE
            ]) {
                responded.put(status.Label, status.HasResponded);
            }
            Assert.isTrue(
                responded.keySet()
                    .containsAll(new Set<String>{ 'Registered', 'Waitlisted', 'Attended', 'No Show', 'Cancelled' }),
                'Every status'
            );
            Assert.isTrue(responded.get('Attended'), 'Attended counts as responded');
            Assert.isFalse(responded.get('Registered'), 'Registered does not');
            service().publishEvent(event.Id);
            Assert.areEqual(
                responded.size(),
                [SELECT COUNT() FROM CampaignMemberStatus WHERE CampaignId = :drive.Id WITH SYSTEM_MODE],
                'No duplicates'
            );
        }
    }

    @IsTest
    static void refusesToPublishWithoutTicketsOrForARemovedEvent() {
        System.runAs(coordinator()) {
            PW_Event__c event = draftEvent(null);
            Assert.areEqual('PW_Error_Evt_No_Tickets', publishRefusal(event.Id), 'A ticket type is needed');
            Assert.areEqual(
                'Draft',
                [SELECT PW_Status__c FROM PW_Event__c WHERE Id = :event.Id WITH SYSTEM_MODE].PW_Status__c,
                'Still a draft'
            );
            Database.delete(event, AccessLevel.SYSTEM_MODE);
            Assert.areEqual('PW_Error_Not_Found', publishRefusal(event.Id), 'A removed event is not found');
            Assert.areEqual('PW_Error_Not_Found', publishRefusal(null), 'No Id is not found');
        }
    }

    @IsTest
    static void aPaidTicketNeedsTheReadyPaymentsSlot() {
        PaymentSlot slot = new PaymentSlot();
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsSlotsService', slot);
        System.runAs(coordinator()) {
            PW_Event__c event = draftEvent(25);
            Assert.areEqual('PW_Error_Prv_Slot_Not_Ready', publishRefusal(event.Id), 'The slot is not ready');
            Assert.areEqual(
                'Draft',
                [SELECT PW_Status__c FROM PW_Event__c WHERE Id = :event.Id WITH SYSTEM_MODE].PW_Status__c,
                'Still a draft'
            );
            slot.ready = true;
            Assert.areEqual('Published', service().publishEvent(event.Id).status, 'A ready slot lets it publish');
        }
    }

    @IsTest
    static void listsEventsWithRegistrationCounts() {
        System.runAs(coordinator()) {
            PW_Location__c hall = PW_TestDataFactoryPrograms.location().put('Name', 'Riverside Hall').insertOne();
            PW_Event__c run = PW_TestDataFactoryEvents.event()
                .withStart(DAY)
                .withEnd(DAY.addHours(4))
                .withStatus('Published')
                .put('PW_Location__c', hall.Id)
                .put('PW_Capacity__c', 150)
                .put('Name', 'Spring Fun Run')
                .insertOne();
            PW_TestDataFactoryEvents.event()
                .withProgram(run.PW_Program__c)
                .withStart(DAY.addDays(39))
                .withEnd(DAY.addDays(39).addHours(2))
                .put('Name', 'Fall Gala')
                .insertOne();
            PW_TestDataFactoryEvents.event()
                .withStatus('Published')
                .withStart(DAY.addDays(-421))
                .withEnd(DAY.addDays(-421).addHours(2))
                .put('Name', 'Old Picnic')
                .insertOne();
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (
                String status : new List<String>{
                    'Registered',
                    'Registered',
                    'Registered',
                    'Waitlisted',
                    'Waitlisted',
                    'Attended',
                    'Cancelled'
                }
            ) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Registration__c.PW_Event__c => run.Id,
                        PW_Registration__c.PW_Status__c => status
                    }
                );
            }
            PW_TestDataFactoryEvents.registration().insertRows(rows);

            PW_EventQueryDto query = new PW_EventQueryDto();
            query.range = new PW_DateRangeDto();
            query.range.startDate = Date.today();
            query.range.endDate = Date.today().addDays(90);
            query.statuses = new List<String>{ 'Draft', 'Published' };
            Test.startTest();
            List<PW_EventViewDto> views = service().listEvents(query);
            Assert.isTrue(Limits.getQueries() <= 3, 'Listing stays within 3 queries');
            Test.stopTest();

            Assert.areEqual(2, views.size(), 'The two coming events, not the old one');
            Assert.areEqual('Spring Fun Run', views[0].name, 'Soonest first');
            Assert.areEqual('Fall Gala', views[1].name, 'Then the gala');
            Assert.areEqual(4, views[0].registered, 'Registered and attended count');
            Assert.areEqual(2, views[0].waitlisted, 'Waitlisted count');
            Assert.areEqual(1, views[0].checkedIn, 'Attended count');
            Assert.areEqual(150, views[0].capacity, 'Capacity');
            Assert.areEqual('Riverside Hall', views[0].locationName, 'Place');

            query.programIds = new List<Id>{ run.PW_Program__c };
            query.chapterId = PW_TestDataFactoryPrograms.chapter().insertOne().Id;
            Assert.areEqual(0, service().listEvents(query).size(), 'The chapter filter applies');
        }
    }

    @IsTest
    static void refusesABadListQuery() {
        System.runAs(coordinator()) {
            PW_EventQueryDto backwards = new PW_EventQueryDto();
            backwards.range = new PW_DateRangeDto();
            backwards.range.startDate = Date.today().addDays(30);
            backwards.range.endDate = Date.today().addDays(10);
            for (PW_EventQueryDto query : new List<PW_EventQueryDto>{ null, new PW_EventQueryDto(), backwards }) {
                try {
                    service().listEvents(query);
                    Assert.fail('The query is refused');
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'A validation error');
                }
            }
        }
    }

    @IsTest
    static void campaignMemberSyncIsNotBuiltYet() {
        System.runAs(admin()) {
            try {
                service().syncCampaignMembers(new List<Id>());
                Assert.fail('The sync is not built in the first slice');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Not_Implemented', error.getLabelKey(), 'It answers not built yet');
            }
        }
    }

    /** A payments slot double whose readiness the test sets. */
    private class PaymentSlot implements PW_IProviderSlotsSlotsService {
        Boolean ready = false;

        /**
         * Answers a ready donation slot and the payment slot as set.
         * @return the slot statuses
         */
        public List<PW_SlotStatusDto> getSlotStatuses() {
            PW_SlotStatusDto other = new PW_SlotStatusDto();
            other.slot = 'Donation';
            other.ready = true;
            PW_SlotStatusDto payment = new PW_SlotStatusDto();
            payment.slot = 'Payment';
            payment.ready = ready;
            return new List<PW_SlotStatusDto>{ other, payment };
        }

        /**
         * Not used.
         * @param input unused
         * @return null
         */
        public PW_SlotStatusDto configureSlot(PW_SlotConfigInputDto input) {
            return null;
        }

        /**
         * Not used.
         * @param slot unused
         * @return null
         */
        public PW_SlotStatusDto sendTestRequest(String slot) {
            return null;
        }

        /**
         * Not used.
         * @param gifts unused
         * @return null
         */
        public List<PW_RecordResultDto> recordGifts(List<PW_GiftInputDto> gifts) {
            return null;
        }

        /**
         * Not used.
         * @return null
         */
        public String getGiveLink() {
            return null;
        }
    }
}
