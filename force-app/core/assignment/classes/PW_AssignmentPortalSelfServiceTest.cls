/**
 * Tests for the self-service part of PW_AssignmentPortalService (card ASG-013): the signed-in
 * person cancels their own booking and lists their schedule, and a shift lead sees the roster of the
 * shift they lead today. Eligibility, Messaging, and Waitlist are swapped for a double. The guest
 * cases run as a user with no object access, as the site guest user has.
 */
@IsTest(
    testFor='ApexClass:PW_AssignmentPortalService, ApexClass:PW_AssignmentPortalSystem, ApexClass:PW_AssignmentPortalSelector'
)
private class PW_AssignmentPortalSelfServiceTest {
    @IsTest
    static void aGuestCancelsTheirOwnShift() {
        PW_Shift__c foodSort = PW_AssignmentPortalTestKit.openShift(3, 5);
        Contact ana = PW_AssignmentPortalTestKit.person('Ana');
        PW_Assignment__c booking = PW_TestDataFactoryScheduling.assignment()
            .withShift(foodSort.Id)
            .withContact(ana.Id)
            .withStatus('Confirmed')
            .insertOne();
        PW_AssignmentResultDto answer;
        Integer queries;

        System.runAs(PW_AssignmentPortalTestKit.guestLike()) {
            Test.startTest();
            answer = PW_AssignmentPortalTestKit.service()
                .cancelMyAssignment(PW_AssignmentPortalTestKit.signedIn(ana.Id), booking.Id, 'Family event');
            queries = Limits.getQueries();
            Test.stopTest();
        }

        PW_Assignment__c saved = [
            SELECT PW_Status__c, PW_Cancel_Reason__c, PW_Cancelled_On__c
            FROM PW_Assignment__c
            WHERE Id = :booking.Id
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Cancelled', answer.status, 'the answer says cancelled');
        Assert.areEqual('Cancelled', saved.PW_Status__c, 'the booking is cancelled');
        Assert.areEqual('Family event', saved.PW_Cancel_Reason__c, 'with her reason');
        Assert.areEqual(Date.today(), saved.PW_Cancelled_On__c.date(), 'cancelled today');
        Assert.areEqual(
            'Confirmed',
            PW_AssignmentBooking.published[0].PW_Old_Status__c,
            'the event has the old status'
        );
        Assert.areEqual(
            'PW_Booking_Cancelled',
            PW_AssignmentPortalTestKit.fake.sent[0].templateKey,
            'she is told by email'
        );
        Assert.areEqual(
            new List<Id>{ foodSort.Id },
            PW_AssignmentPortalTestKit.fake.promoted,
            'the spot goes to the waitlist'
        );
        Assert.isTrue(queries <= 5, 'within 5 SOQL: ' + queries);
    }

    @IsTest
    static void cancelIsRefusedTooLateOrForSomeoneElse() {
        System.runAs(PW_AssignmentPortalTestKit.admin()) {
            Contact ana = PW_AssignmentPortalTestKit.person('Ana');
            Contact ben = PW_AssignmentPortalTestKit.person('Ben');
            Datetime soon = Datetime.now().addMinutes(90);
            PW_Shift__c early = PW_TestDataFactoryScheduling.shift()
                .withStart(soon)
                .withEnd(soon.addHours(2))
                .insertOne();
            PW_Shift__c later = PW_AssignmentPortalTestKit.openShift(3, 5);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (
                List<Object> line : new List<List<Object>>{
                    new List<Object>{ early.Id, ana.Id, 'Confirmed' },
                    new List<Object>{ later.Id, ben.Id, 'Confirmed' },
                    new List<Object>{ later.Id, ana.Id, 'Cancelled' }
                }
            ) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => line[0],
                        PW_Assignment__c.PW_Contact__c => line[1],
                        PW_Assignment__c.PW_Status__c => line[2]
                    }
                );
            }
            List<PW_Assignment__c> made = PW_TestDataFactoryScheduling.assignment().insertRows(rows);
            PW_Identity me = PW_AssignmentPortalTestKit.signedIn(ana.Id);

            Assert.areEqual(
                'PW_Error_Asg_Too_Late_To_Cancel',
                cancelRefusal(me, made[0].Id, null),
                'starts in 90 minutes'
            );
            Assert.areEqual('PW_Error_Not_Authorized', cancelRefusal(me, made[1].Id, null), 'Ben\'s booking');
            Assert.areEqual('PW_Error_Not_Authorized', cancelRefusal(me, later.Id, null), 'not a booking');
            Assert.areEqual('PW_Error_Validation', cancelRefusal(me, made[0].Id, 'x'.repeat(256)), 'a long reason');
            Assert.areEqual(
                'Cancelled',
                PW_AssignmentPortalTestKit.service().cancelMyAssignment(me, made[2].Id, null).status,
                'already cancelled'
            );
            Assert.isTrue(PW_AssignmentBooking.published.isEmpty(), 'no event for any of these');
            Assert.areEqual(
                2,
                [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c = 'Confirmed' WITH SYSTEM_MODE],
                'both bookings are still Confirmed'
            );
        }
    }

    @IsTest
    static void aGuestListsOnlyTheirOwnSchedule() {
        Contact ana = PW_AssignmentPortalTestKit.person('Ana');
        Contact ben = PW_AssignmentPortalTestKit.person('Ben');
        PW_Shift__c three = PW_AssignmentPortalTestKit.openShift(5, 3);
        PW_Shift__c ten = PW_AssignmentPortalTestKit.openShift(5, 10);
        PW_Shift__c sixty = PW_AssignmentPortalTestKit.openShift(5, 60);
        PW_AssignmentPortalTestKit.bookOn(three.Id, ana.Id);
        PW_TestDataFactoryScheduling.assignment()
            .withShift(ten.Id)
            .withContact(ana.Id)
            .withStatus('Waitlisted')
            .insertOne();
        PW_AssignmentPortalTestKit.bookOn(sixty.Id, ana.Id);
        PW_AssignmentPortalTestKit.bookOn(three.Id, ben.Id);
        PW_DateRangeDto month = new PW_DateRangeDto();
        month.startDate = Date.today();
        month.endDate = Date.today().addDays(30);
        PW_DateRangeDto backwards = new PW_DateRangeDto();
        backwards.startDate = month.endDate;
        backwards.endDate = month.startDate;
        List<PW_AssignmentViewDto> lines;
        Integer queries;
        String refused;

        System.runAs(PW_AssignmentPortalTestKit.guestLike()) {
            PW_IAssignmentPortalService portal = PW_AssignmentPortalTestKit.service();
            Test.startTest();
            lines = portal.listMySchedule(PW_AssignmentPortalTestKit.signedIn(ana.Id), month);
            queries = Limits.getQueries();
            Test.stopTest();
            try {
                PW_AssignmentPortalTestKit.service()
                    .listMySchedule(PW_AssignmentPortalTestKit.signedIn(ana.Id), backwards);
            } catch (PW_Exception error) {
                refused = error.getLabelKey();
            }
        }

        Assert.areEqual(2, lines.size(), 'her two shifts in the month');
        Assert.areEqual(three.Id, lines[0].shiftId, 'in date order');
        Assert.areEqual('Waitlisted', lines[1].status, 'with their status');
        for (PW_AssignmentViewDto line : lines) {
            Assert.areEqual(ana.Id, line.contactId, 'no line is Ben\'s');
        }
        Assert.isTrue(queries <= 2, 'within 2 SOQL: ' + queries);
        Assert.areEqual('PW_Error_Validation', refused, 'an end before the start');
    }

    @IsTest
    static void aLeadSeesTheRosterOfTheShiftTheyLeadToday() {
        List<Contact> people = PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{ Contact.LastName => 'Lee' },
                new Map<SObjectField, Object>{ Contact.LastName => 'Ana', Contact.PW_Shifts_Completed__c => 4 },
                new Map<SObjectField, Object>{ Contact.LastName => 'Ben' },
                new Map<SObjectField, Object>{ Contact.LastName => 'Kim' }
            }
        );
        Contact lee = people[0];
        Datetime now = Datetime.now();
        PW_Shift__c foodSort = PW_TestDataFactoryScheduling.shift()
            .withStart(now)
            .withEnd(now.addMinutes(30))
            .put('PW_Lead_Contact__c', lee.Id)
            .insertOne();
        PW_Shift__c pantry = PW_TestDataFactoryScheduling.shift()
            .withStart(now)
            .withEnd(now.addMinutes(30))
            .put('PW_Lead_Contact__c', people[3].Id)
            .insertOne();
        PW_Shift__c nextWeek = PW_TestDataFactoryScheduling.shift()
            .withStart(now.addDays(7))
            .withEnd(now.addDays(7).addHours(2))
            .put('PW_Lead_Contact__c', lee.Id)
            .insertOne();
        PW_AssignmentPortalTestKit.bookOn(foodSort.Id, people[1].Id);
        PW_AssignmentPortalTestKit.bookOn(foodSort.Id, people[2].Id);
        PW_Identity lead = new PW_Identity(lee.Id, PW_Identity.MODE_LEAD, null);
        List<PW_AssignmentViewDto> lines;
        Integer queries;
        List<String> labels = new List<String>();

        System.runAs(PW_AssignmentPortalTestKit.guestLike()) {
            PW_IAssignmentPortalService portal = PW_AssignmentPortalTestKit.service();
            Test.startTest();
            lines = portal.listLedRoster(lead, foodSort.Id);
            queries = Limits.getQueries();
            Test.stopTest();
            for (Id other : new List<Id>{ pantry.Id, nextWeek.Id, lee.Id }) {
                try {
                    PW_AssignmentPortalTestKit.service().listLedRoster(lead, other);
                } catch (PW_Exception error) {
                    labels.add(error.getLabelKey());
                }
            }
        }

        Assert.areEqual(2, lines.size(), 'Ana and Ben');
        Assert.isFalse(lines[0].firstShift, 'Ana has done 4 shifts');
        Assert.isTrue(lines[1].firstShift, 'Ben has done none');
        Assert.isTrue(queries <= 4, 'within 4 SOQL: ' + queries);
        Assert.areEqual(
            new List<String>{ 'PW_Error_Hrs_Not_Your_Shift', 'PW_Error_Hrs_Not_Your_Shift', 'PW_Error_Not_Found' },
            labels,
            'someone else\'s shift and a shift next week are not the lead\'s; an Id that is not a shift is not found'
        );
    }

    private static String cancelRefusal(PW_Identity identity, Id assignmentId, String reason) {
        try {
            PW_AssignmentPortalTestKit.service().cancelMyAssignment(identity, assignmentId, reason);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }
}
