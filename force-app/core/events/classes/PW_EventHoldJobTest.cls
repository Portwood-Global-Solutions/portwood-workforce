/**
 * Tests for PW_EventHoldJob against the EVT-011 scenarios "An unpaid held seat goes to the next
 * person" and "The hourly hold job fills a free spot someone is waiting for" in
 * score/acceptance/evt.feature, for the events it picks, and for releasing and refilling
 * 200 expired holds in one run. Messaging and the payments slot are test doubles.
 */
@IsTest(
    testFor='ApexClass:PW_EventHoldJob, ApexClass:PW_EventRegistrationOnlineSelector, ApexClass:PW_EventRegistrationOnlineHolds'
)
private class PW_EventHoldJobTest {
    @IsTest
    static void anUnpaidHeldSeatGoesToTheNextPerson() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c run = event('Spring Fun Run', 'Published');
            Contact cara = PW_EventOnlineTestKit.person('Cara', 'Diaz', 'cara.diaz@example.org');
            Contact dev = PW_EventOnlineTestKit.person('Dev', 'Shah', 'dev.shah@example.org');
            PW_Registration__c caraBooking = hold(run.Id, new Map<String, Object>{ 'PW_Registrant__c' => cara.Id });
            PW_Registration__c devBooking = PW_EventOnlineTestKit.registration(
                run.Id,
                'Waitlisted',
                new Map<String, Object>{
                    'PW_Registrant__c' => dev.Id,
                    'PW_Waitlist_Position__c' => 1,
                    'PW_Amount_Due__c' => 25.00,
                    'PW_Check_In_Ref__c' => null
                }
            );
            Test.startTest();
            Integer moved = PW_EventHoldJob.run();
            Test.stopTest();
            Assert.areEqual(1, moved, 'Dev moved up');
            PW_Registration__c caraNow = row(caraBooking.Id);
            Assert.areEqual('Cancelled', caraNow.PW_Status__c, 'Cara\'s hold is released');
            Assert.areEqual('Expired', caraNow.PW_Payment_Status__c, 'Cara\'s payment expired');
            PW_Registration__c devNow = row(devBooking.Id);
            Assert.areEqual('Registered', devNow.PW_Status__c, 'Dev has the seat');
            Assert.areEqual('Pending', devNow.PW_Payment_Status__c, 'Dev\'s seat is held for payment');
            Assert.areEqual(new List<Id>{ devBooking.Id }, PW_EventOnlineTestKit.paymentsAsked, 'Dev is asked to pay');
            Map<String, Id> recipientByTemplate = new Map<String, Id>();
            for (PW_TemplatedSendDto sent : sends.sent) {
                recipientByTemplate.put(sent.templateKey, sent.contactId);
            }
            Assert.areEqual(cara.Id, recipientByTemplate.get('PW_Event_Hold_Expired'), 'Cara is told her hold ended');
            Assert.areEqual(dev.Id, recipientByTemplate.get('PW_Event_Seat_Held'), 'Dev is told his seat is held');
        }
    }

    @IsTest
    static void theHourlyJobFillsAFreeSpotSomeoneIsWaitingFor() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            PW_Event__c swap = PW_TestDataFactoryEvents.event()
                .withStatus('Published')
                .withStart(Datetime.now().addDays(21))
                .withEnd(Datetime.now().addDays(21).addHours(4))
                .put('Name', 'Book Swap')
                .put('PW_Capacity__c', 5)
                .put('PW_Waitlist_Enabled__c', true)
                .insertOne();
            PW_EventOnlineTestKit.registration(
                swap.Id,
                'Registered',
                new Map<String, Object>{ 'PW_Party_Size__c' => 4 }
            );
            Contact eli = PW_EventOnlineTestKit.person('Eli', 'Brooks', 'eli.brooks@example.org');
            PW_Registration__c eliBooking = PW_EventOnlineTestKit.registration(
                swap.Id,
                'Waitlisted',
                new Map<String, Object>{
                    'PW_Registrant__c' => eli.Id,
                    'PW_Waitlist_Position__c' => 1,
                    'PW_Check_In_Ref__c' => null
                }
            );
            Test.startTest();
            Integer moved = PW_EventHoldJob.run();
            Test.stopTest();
            PW_Registration__c eliNow = PW_EventOnlineTestKit.reload(eliBooking.Id);
            Assert.areEqual(1, moved, 'Eli moved up');
            Assert.areEqual('Registered', eliNow.PW_Status__c, 'Eli has the free spot');
            Assert.isNull(eliNow.PW_Waitlist_Position__c, 'Eli is no longer in line');
            Assert.areEqual('PW_Event_Ticket', sends.sent[0].templateKey, 'Eli gets his ticket');
            Assert.areEqual(eli.Id, sends.sent[0].contactId, 'The ticket goes to Eli');
        }
    }
    @IsTest
    static void theJobPicksExpiredHoldsThenEventsWithPeopleWaiting() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_Event__c expired = event('Expired Hold', 'Published');
            hold(expired.Id, new Map<String, Object>());
            PW_Event__c paid = event('Paid In Time', 'Published');
            PW_Registration__c paidBooking = hold(paid.Id, new Map<String, Object>{ 'PW_Payment_Status__c' => 'Paid' });
            PW_Event__c current = event('Hold Still Open', 'Published');
            hold(current.Id, new Map<String, Object>{ 'PW_Hold_Expires__c' => Datetime.now().addHours(5) });
            PW_Event__c line = event('People Waiting', 'Published');
            PW_EventOnlineTestKit.registration(
                line.Id,
                'Waitlisted',
                new Map<String, Object>{ 'PW_Waitlist_Position__c' => 1, 'PW_Check_In_Ref__c' => null }
            );
            PW_Event__c draft = event('Draft Event', 'Draft');
            hold(draft.Id, new Map<String, Object>());
            List<Id> picked = new PW_EventRegistrationOnlineSelector().selectEventsToFill(200);
            Assert.areEqual(
                new List<Id>{ expired.Id, line.Id },
                picked,
                'Expired holds come first, then events where someone waits'
            );
            Assert.areEqual(
                new List<Id>{ expired.Id },
                new PW_EventRegistrationOnlineSelector().selectEventsToFill(1),
                'The limit keeps expired holds first'
            );
            PW_EventHoldJob.run();
            PW_Registration__c paidNow = PW_EventOnlineTestKit.reload(paidBooking.Id);
            Assert.areEqual('Registered', paidNow.PW_Status__c, 'A seat paid in time is never released');
        }
    }

    @IsTest
    static void theJobJoinsTheCatalogAndRunsEveryHour() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            Assert.areEqual(0, PW_EventHoldJob.run(), 'With no event to fill the job does nothing');
            PW_Event__c run = event('Spring Fun Run', 'Published');
            PW_Registration__c caraBooking = hold(run.Id, new Map<String, Object>());
            PW_EventHoldJob job = new PW_EventHoldJob();
            Assert.areEqual('0 5 * * * ?', job.cronExpression(), 'The job runs every hour at five past');
            Set<String> catalog = new Set<String>();
            for (PW_JobCatalog.Entry entry : PW_JobCatalog.entries()) {
                catalog.add(entry.className);
            }
            Assert.isTrue(catalog.contains('PW_EventHoldJob'), 'The job joins the catalog');
            Test.startTest();
            System.schedule('Portwood: PW_EventHoldJob test', job.cronExpression(), job);
            Test.stopTest();
            Assert.areEqual(
                'Cancelled',
                PW_EventOnlineTestKit.reload(caraBooking.Id).PW_Status__c,
                'The scheduled run released the expired hold'
            );
        }
    }

    @IsTest
    static void theJobLogsARefusalAndTriesAgainNextHour() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.useFakes();
            PW_ServiceRegistry.setOverride(
                'PW_EventRegistrationOnlineService',
                new PW_EventRegistrationOnlineServiceStub()
            );
            PW_Event__c run = event('Spring Fun Run', 'Published');
            PW_Registration__c caraBooking = hold(run.Id, new Map<String, Object>());
            Test.startTest();
            Integer moved = PW_EventHoldJob.run();
            Test.stopTest();
            Test.getEventBus().deliver();
            Assert.areEqual(0, moved, 'Nothing moved');
            Assert.areEqual(
                'Registered',
                PW_EventOnlineTestKit.reload(caraBooking.Id).PW_Status__c,
                'The hold waits for the next run'
            );
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Error_Log__c WHERE PW_Source__c = 'PW_EventHoldJob' WITH SYSTEM_MODE],
                'The refusal is logged'
            );
        }
    }

    private static PW_Registration__c row(Id registrationId) {
        return [
            SELECT PW_Status__c, PW_Payment_Status__c, PW_Hold_Expires__c, PW_Waitlist_Position__c
            FROM PW_Registration__c
            WHERE Id = :registrationId
            WITH SYSTEM_MODE
        ];
    }

    private static PW_Event__c event(String name, String status) {
        return PW_TestDataFactoryEvents.event()
            .withStatus(status)
            .withStart(Datetime.now().addDays(21))
            .withEnd(Datetime.now().addDays(21).addHours(4))
            .put('Name', name)
            .put('PW_Capacity__c', 1)
            .put('PW_Waitlist_Enabled__c', true)
            .insertOne();
    }

    // A held paid seat, unpaid, whose hold ended an hour ago, unless extra says otherwise.
    private static PW_Registration__c hold(Id eventId, Map<String, Object> extra) {
        Map<String, Object> values = new Map<String, Object>{
            'PW_Amount_Due__c' => 25.00,
            'PW_Payment_Status__c' => 'Pending',
            'PW_Hold_Expires__c' => Datetime.now().addHours(-1)
        };
        values.putAll(extra);
        return PW_EventOnlineTestKit.registration(eventId, 'Registered', values);
    }

    @IsTest
    static void promoteReleasesAndRefills200ExpiredHoldsWithinBudget() {
        System.runAs(PW_EventOnlineTestKit.runner()) {
            PW_EventOnlineTestKit.FakeSends sends = PW_EventOnlineTestKit.useFakes();
            List<PW_Event__c> events = PW_TestDataFactoryEvents.event()
                .withStatus('Published')
                .put('PW_Capacity__c', 2)
                .put('PW_Waitlist_Enabled__c', true)
                .insertMany(100);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            List<Id> eventIds = new List<Id>();
            for (PW_Event__c each : events) {
                eventIds.add(each.Id);
                for (Integer seat = 0; seat < 2; seat++) {
                    rows.add(expiredHold(each.Id));
                    rows.add(
                        new Map<SObjectField, Object>{
                            PW_Registration__c.PW_Event__c => each.Id,
                            PW_Registration__c.PW_Status__c => 'Waitlisted',
                            PW_Registration__c.PW_Waitlist_Position__c => seat + 1,
                            PW_Registration__c.PW_Party_Size__c => 1,
                            PW_Registration__c.PW_Amount_Due__c => 25.00,
                            PW_Registration__c.PW_Check_In_Ref__c => null
                        }
                    );
                }
            }
            PW_TestDataFactoryEvents.registration().insertRows(rows);
            Test.startTest();
            Integer moved = PW_EventRegistrationServices.online().promoteEventWaitlists(eventIds);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();
            Assert.areEqual(200, moved, 'Each of the 200 released seats went to the next person');
            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM PW_Registration__c
                    WHERE PW_Event__c IN :eventIds AND PW_Status__c = 'Cancelled' AND PW_Payment_Status__c = 'Expired'
                    WITH SYSTEM_MODE
                ],
                'All 200 unpaid holds are released'
            );
            Assert.areEqual(200, PW_EventOnlineTestKit.paymentsAsked.size(), 'One checkout request per new hold');
            Assert.areEqual(400, sends.sent.size(), 'A hold-ended and a seat-held email for each seat');
            Assert.isTrue(queries <= 9, 'promoteEventWaitlists stays within 9 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 5, 'promoteEventWaitlists stays within 5 DML statements, used ' + dml);
            Assert.isTrue(cpu <= 4000, 'promoteEventWaitlists stays within 4000 ms of CPU, used ' + cpu);
        }
    }

    private static Map<SObjectField, Object> expiredHold(Id eventId) {
        return new Map<SObjectField, Object>{
            PW_Registration__c.PW_Event__c => eventId,
            PW_Registration__c.PW_Status__c => 'Registered',
            PW_Registration__c.PW_Party_Size__c => 1,
            PW_Registration__c.PW_Amount_Due__c => 25.00,
            PW_Registration__c.PW_Payment_Status__c => 'Pending',
            PW_Registration__c.PW_Hold_Expires__c => Datetime.now().addHours(-1)
        };
    }
}
