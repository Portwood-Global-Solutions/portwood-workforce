/**
 * Tests for shift and event reminders: Messaging.sendReminders and PW_ReminderJob (MSG-007).
 */
@IsTest(testFor='ApexClass:PW_ReminderJob')
private class PW_ReminderJobTest {
    private static User runner() {
        // Tests do not spend the org's real daily email allowance.
        PW_MessagingSendsService.capacityOverride = 5000;
        return new User(Id = UserInfo.getUserId());
    }

    private static Map<SObjectField, Object> person(String firstName, Boolean remindersOn) {
        return new Map<SObjectField, Object>{
            Contact.FirstName => firstName,
            Contact.LastName => 'Reed',
            Contact.Email => firstName.toLowerCase() + '@example.org',
            Contact.PW_Reminders_Enabled__c => remindersOn,
            Contact.PW_Quiet_Start_Hour__c => 0,
            Contact.PW_Quiet_End_Hour__c => 0
        };
    }

    private static PW_Shift__c shiftIn(Integer hours) {
        Datetime startsAt = Datetime.now().addHours(hours);
        return PW_TestDataFactoryScheduling.shift().withStart(startsAt).withEnd(startsAt.addHours(3)).insertOne();
    }

    private static Map<SObjectField, Object> booking(Id shiftId, Id contactId, String status) {
        return new Map<SObjectField, Object>{
            PW_Assignment__c.PW_Shift__c => shiftId,
            PW_Assignment__c.PW_Contact__c => contactId,
            PW_Assignment__c.PW_Status__c => status
        };
    }

    private static List<PW_Message__c> remindersFor(Id relatedId) {
        return [
            SELECT PW_Contact__c, PW_Template_Name__c
            FROM PW_Message__c
            WHERE PW_Related_Record_Id__c = :relatedId
            WITH SYSTEM_MODE
        ];
    }

    private static Integer send(Datetime asOf) {
        return PW_MessagingServices.broadcasts().sendReminders(asOf);
    }

    @IsTest
    static void aShiftReminderGoesOutOnceToPeopleWhoWantIt() {
        List<Contact> people = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{ person('Ava', true), person('Ben', false), person('Cy', true) }
        );
        PW_Shift__c tomorrow = shiftIn(23);
        List<PW_Assignment__c> bookings = PW_TestDataFactoryScheduling.assignment()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    booking(tomorrow.Id, people[0].Id, 'Confirmed'),
                    booking(tomorrow.Id, people[1].Id, 'Confirmed'),
                    booking(tomorrow.Id, people[2].Id, 'Cancelled')
                }
            );
        System.runAs(runner()) {
            Assert.areEqual(1, send(Datetime.now()), 'Only Ava');
            Assert.areEqual(0, send(Datetime.now().addMinutes(30)), 'Once per lead time');

            List<PW_Message__c> forAva = remindersFor(bookings[0].Id);
            Assert.areEqual(1, forAva.size(), 'One reminder for Ava');
            Assert.areEqual('PW_Shift_Reminder', forAva[0].PW_Template_Name__c, 'The shift reminder');
            Assert.areEqual(people[0].Id, forAva[0].PW_Contact__c, 'To Ava');
            Assert.areEqual(
                1,
                [SELECT PW_Reminders_Sent__c FROM PW_Assignment__c WHERE Id = :bookings[0].Id WITH SYSTEM_MODE]
                .PW_Reminders_Sent__c,
                'Reminders Sent is 1'
            );
            Assert.isTrue(remindersFor(bookings[1].Id).isEmpty(), 'Ben turned reminders off');
            Assert.isTrue(remindersFor(bookings[2].Id).isEmpty(), 'Cy cancelled');
        }
    }

    @IsTest
    static void theSecondReminderAndEventRemindersFollowTheirLeadTimes() {
        Map<SObjectField, Object> ownLead = person('Ivy', true);
        ownLead.put(Contact.PW_Reminder_Lead_Hours__c, 5);
        List<Contact> people = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{ person('Ava', true), person('Ben', true), ownLead }
        );
        Map<SObjectField, Object> soonBooking = booking(shiftIn(2).Id, people[0].Id, 'Confirmed');
        soonBooking.put(PW_Assignment__c.PW_Reminders_Sent__c, 1);
        PW_Assignment__c soon = PW_TestDataFactoryScheduling.assignment()
            .insertRows(new List<Map<SObjectField, Object>>{ soonBooking })[0];
        PW_Event__c gala = PW_TestDataFactoryEvents.event()
            .withStart(Datetime.now().addHours(10))
            .withEnd(Datetime.now().addHours(13))
            .insertOne();
        List<PW_Registration__c> tickets = new List<PW_Registration__c>{
            PW_TestDataFactoryEvents.registration()
                .withEvent(gala.Id)
                .withRegistrant(people[1].Id)
                .withStatus('Registered')
                .insertOne(),
            PW_TestDataFactoryEvents.registration()
                .withEvent(gala.Id)
                .withRegistrant(people[2].Id)
                .withStatus('Registered')
                .insertOne()
        };
        System.runAs(runner()) {
            Assert.areEqual(2, send(null), 'Ava gets her second reminder and Ben his event reminder');
            Assert.areEqual(1, remindersFor(soon.Id).size(), 'The second shift reminder');
            List<PW_Message__c> forBen = remindersFor(tickets[0].Id);
            Assert.areEqual('PW_Event_Reminder', forBen[0].PW_Template_Name__c, 'The event reminder');
            Assert.isTrue(remindersFor(tickets[1].Id).isEmpty(), 'Ivy asked for five hours before');
            Assert.areEqual(
                2,
                [SELECT PW_Reminders_Sent__c FROM PW_Assignment__c WHERE Id = :soon.Id WITH SYSTEM_MODE]
                .PW_Reminders_Sent__c,
                'Both reminders are sent'
            );
        }
    }

    @IsTest
    static void theJobRunsEachHourAndSendsWhatIsDue() {
        Contact ava = PW_TestDataFactory.createContacts(new List<Map<SObjectField, Object>>{ person('Ava', true) })[0];
        PW_Assignment__c tomorrow = PW_TestDataFactoryScheduling.assignment()
            .insertRows(new List<Map<SObjectField, Object>>{ booking(shiftIn(23).Id, ava.Id, 'Confirmed') })[0];
        System.runAs(runner()) {
            Assert.areEqual('0 0 * * * ?', new PW_ReminderJob().cronExpression(), 'At the top of each hour');
            Boolean listed = false;
            for (PW_JobCatalog.Entry entry : PW_JobCatalog.entries()) {
                listed = listed || entry.className == 'PW_ReminderJob';
            }
            Assert.isTrue(listed, 'The job is in the job catalog');
            Test.startTest();
            new PW_ReminderJob().execute((SchedulableContext) null);
            Test.stopTest();
            Assert.areEqual(1, remindersFor(tomorrow.Id).size(), 'The due reminder is logged');
        }
    }

    @IsTest
    static void twoHundredBookingsStayWithinTheBudget() {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(person('Volunteer' + i, true));
        }
        PW_Shift__c tomorrow = shiftIn(23);
        List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
        for (Contact booked : PW_TestDataFactory.createContacts(rows)) {
            bookings.add(booking(tomorrow.Id, booked.Id, 'Confirmed'));
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(bookings);
        System.runAs(runner()) {
            Test.startTest();
            Integer sent = send(Datetime.now());
            Integer queries = Limits.getQueries();
            Integer writes = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();
            Assert.areEqual(200, sent, 'Every booking');
            Assert.isTrue(queries <= 5, 'Within 5 queries, used ' + queries);
            Assert.isTrue(writes <= 2, 'Within 2 writes, used ' + writes);
            Assert.isTrue(cpu <= 8000, 'Within 8000 ms of CPU, used ' + cpu);
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Message__c WHERE PW_Template_Name__c = 'PW_Shift_Reminder' WITH SYSTEM_MODE],
                'Each reminder is logged'
            );
        }
    }
}
