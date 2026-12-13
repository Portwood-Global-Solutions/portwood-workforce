/**
 * Tests for PW_AssignmentPortalService (card ASG-002): a signed-in person claims a shift for
 * themselves or for the members of their group or household. Eligibility and Messaging are swapped
 * for a double. The guest cases run as a user with no object access, as the site guest user has.
 */
@IsTest(testFor='ApexClass:PW_AssignmentPortalService, ApexClass:PW_AssignmentPortalSystem')
private class PW_AssignmentPortalServiceTest {
    private static List<PW_Assignment__c> bookings(Id shiftId) {
        return [
            SELECT PW_Contact__c, PW_Status__c, PW_Source__c, PW_Volunteer_Group__c, PW_Waitlist_Position__c
            FROM PW_Assignment__c
            WHERE PW_Shift__c = :shiftId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Id
        ];
    }

    private static String refusal(PW_Identity identity, Id shiftId, List<Id> members) {
        try {
            if (members == null) {
                PW_AssignmentPortalTestKit.service().claimShift(identity, shiftId);
            } else {
                PW_AssignmentPortalTestKit.service().claimShiftForMembers(identity, shiftId, members);
            }
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void aGuestClaimsAnOpenShiftAndThenJoinsALine() {
        PW_Shift__c open = PW_AssignmentPortalTestKit.openShift(3, 1);
        PW_AssignmentPortalTestKit.bookOn(open.Id, PW_AssignmentPortalTestKit.person('Dee').Id);
        PW_Shift__c full = PW_AssignmentPortalTestKit.openShift(1, 2);
        PW_AssignmentPortalTestKit.bookOn(full.Id, PW_AssignmentPortalTestKit.person('Eve').Id);
        Contact ana = PW_AssignmentPortalTestKit.person('Ana');
        User guest = PW_AssignmentPortalTestKit.guestLike();
        PW_AssignmentResultDto confirmed;
        PW_AssignmentResultDto waiting;
        Integer queries;

        System.runAs(guest) {
            Test.startTest();
            confirmed = PW_AssignmentPortalTestKit.service()
                .claimShift(PW_AssignmentPortalTestKit.signedIn(ana.Id), open.Id);
            queries = Limits.getQueries();
            waiting = PW_AssignmentPortalTestKit.service()
                .claimShift(PW_AssignmentPortalTestKit.signedIn(ana.Id), full.Id);
            Test.stopTest();
        }

        Assert.areEqual('Confirmed', confirmed.status, 'Ana gets the open spot');
        PW_Assignment__c saved = bookings(open.Id)[1];
        Assert.areEqual(confirmed.assignmentId, saved.Id, 'her booking is saved');
        Assert.areEqual('Portal', saved.PW_Source__c, 'booked on the portal');
        Assert.areEqual('Waitlisted', waiting.status, 'the full shift puts her in line');
        Assert.areEqual(1, waiting.waitlistPosition, 'first in line');
        Assert.areEqual(
            'PW_Shift_Confirmation',
            PW_AssignmentPortalTestKit.fake.sent[0].templateKey,
            'she is confirmed by email'
        );
        Assert.areEqual(ana.Id, PW_AssignmentPortalTestKit.fake.sent[0].contactId, 'the email goes to Ana');
        Assert.areEqual(
            'PW_Waitlist_Joined',
            PW_AssignmentPortalTestKit.fake.sent[1].templateKey,
            'and told she is in line'
        );
        Assert.areEqual(2, PW_AssignmentBooking.published.size(), 'one event per booking');
        Assert.isTrue(queries <= 12, 'within 12 SOQL: ' + queries);
    }

    @IsTest
    static void claimingTwiceKeepsTheFirstBooking() {
        System.runAs(PW_AssignmentPortalTestKit.admin()) {
            PW_Shift__c open = PW_AssignmentPortalTestKit.openShift(3, 1);
            Contact ana = PW_AssignmentPortalTestKit.person('Ana');
            PW_AssignmentResultDto first = PW_AssignmentPortalTestKit.service()
                .claimShift(PW_AssignmentPortalTestKit.signedIn(ana.Id), open.Id);
            PW_AssignmentResultDto second = PW_AssignmentPortalTestKit.service()
                .claimShift(PW_AssignmentPortalTestKit.signedIn(ana.Id), open.Id);

            Assert.areEqual(first.assignmentId, second.assignmentId, 'the same booking');
            Assert.areEqual(1, bookings(open.Id).size(), 'no second booking');
        }
    }

    @IsTest
    static void claimIsRefusedWithThePlainReason() {
        System.runAs(PW_AssignmentPortalTestKit.admin()) {
            Contact ana = PW_AssignmentPortalTestKit.person('Ana');
            PW_Identity me = PW_AssignmentPortalTestKit.signedIn(ana.Id);
            PW_Shift__c open = PW_AssignmentPortalTestKit.openShift(3, 1);
            PW_Shift__c invited = PW_TestDataFactoryScheduling.shift()
                .put('PW_Visibility__c', 'Invite Only')
                .insertOne();
            PW_Shift__c started = PW_AssignmentPortalTestKit.openShift(3, 0);
            PW_Shift__c cancelled = PW_TestDataFactoryScheduling.shift().withStatus('Cancelled').insertOne();
            PW_Shift__c gone = PW_AssignmentPortalTestKit.openShift(3, 1);
            delete gone;

            PW_AssignmentPortalTestKit.fake.blocked.put(ana.Id, 'MissingWaiver');
            Assert.areEqual('PW_Error_Asg_Not_Eligible', refusal(me, open.Id, null), 'missing a waiver');
            PW_AssignmentPortalTestKit.fake.blocked.clear();
            Assert.areEqual('PW_Error_Not_Found', refusal(me, gone.Id, null), 'a deleted shift');
            Assert.areEqual('PW_Error_Not_Found', refusal(me, null, null), 'no shift');
            Assert.areEqual('PW_Error_Not_Authorized', refusal(me, ana.Id, null), 'an Id that is not a shift');
            Assert.areEqual('PW_Error_Not_Authorized', refusal(me, invited.Id, null), 'an invite-only shift');
            Assert.areEqual('PW_Error_Asg_Not_Eligible', refusal(me, started.Id, null), 'a shift that started');
            Assert.areEqual('PW_Error_Asg_Not_Eligible', refusal(me, cancelled.Id, null), 'a cancelled shift');
            Assert.areEqual('PW_Error_Not_Authorized', refusal(null, open.Id, null), 'no session');
            PW_Identity kiosk = new PW_Identity(ana.Id, PW_Identity.MODE_KIOSK, null);
            Assert.areEqual('PW_Error_Not_Authorized', refusal(kiosk, open.Id, null), 'a kiosk session');
            Assert.areEqual(0, bookings(open.Id).size(), 'nothing is booked');
        }
    }

    @IsTest
    static void claimIsRefusedForAShiftAtTheSameTime() {
        System.runAs(PW_AssignmentPortalTestKit.admin()) {
            Contact ana = PW_AssignmentPortalTestKit.person('Ana');
            Datetime nine = Datetime.newInstance(Date.today().addDays(1), Time.newInstance(9, 0, 0, 0));
            PW_Shift__c morning = PW_TestDataFactoryScheduling.shift()
                .withStart(nine)
                .withEnd(nine.addHours(3))
                .insertOne();
            PW_AssignmentPortalTestKit.bookOn(morning.Id, ana.Id);
            PW_Shift__c sorting = PW_TestDataFactoryScheduling.shift()
                .withStart(nine.addHours(1))
                .withEnd(nine.addHours(4))
                .insertOne();

            Assert.areEqual(
                'PW_Error_Asg_Overlap',
                refusal(PW_AssignmentPortalTestKit.signedIn(ana.Id), sorting.Id, null),
                'she is busy then'
            );
            Assert.areEqual(0, bookings(sorting.Id).size(), 'not booked');
        }
    }

    @IsTest
    static void aFullShiftWithNoWaitlistIsRefused() {
        System.runAs(PW_AssignmentPortalTestKit.admin()) {
            PW_Shift__c full = PW_AssignmentPortalTestKit.openShift(1, 1);
            PW_AssignmentPortalTestKit.bookOn(full.Id, PW_AssignmentPortalTestKit.person('Dee').Id);
            PW_AssignmentBooking.waitlistsOnOverride = false;

            Assert.areEqual(
                'PW_Error_Asg_Not_Eligible',
                refusal(
                    PW_AssignmentPortalTestKit.signedIn(PW_AssignmentPortalTestKit.person('Ana').Id),
                    full.Id,
                    null
                ),
                'full'
            );
            Assert.areEqual(1, bookings(full.Id).size(), 'only Dee');
        }
    }

    @IsTest
    static void aGroupLeaderBooksTheirMembers() {
        Contact ana = PW_AssignmentPortalTestKit.person('Ana');
        Contact luis = PW_AssignmentPortalTestKit.person('Luis');
        Contact mia = PW_AssignmentPortalTestKit.person('Mia');
        PW_Volunteer_Group__c family = PW_TestDataFactoryPeople.volunteerGroup().withLeader(ana.Id).insertOne();
        PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(family.Id).withContact(luis.Id).insertOne();
        PW_TestDataFactoryPeople.groupMember()
            .withVolunteerGroup(family.Id)
            .withContact(mia.Id)
            .put('PW_Member_Type__c', 'Minor')
            .insertOne();
        PW_Shift__c park = PW_AssignmentPortalTestKit.openShift(10, 1);
        List<PW_AssignmentResultDto> results;
        Integer queries;

        System.runAs(PW_AssignmentPortalTestKit.guestLike()) {
            Test.startTest();
            results = PW_AssignmentPortalTestKit.service()
                .claimShiftForMembers(
                    PW_AssignmentPortalTestKit.signedIn(ana.Id),
                    park.Id,
                    new List<Id>{ luis.Id, mia.Id }
                );
            queries = Limits.getQueries();
            Test.stopTest();
        }

        Assert.areEqual(2, results.size(), 'one result per member');
        Assert.areEqual(luis.Id, results[0].contactId, 'in the order asked');
        Assert.areEqual('Confirmed', results[1].status, 'Mia is booked');
        for (PW_Assignment__c row : bookings(park.Id)) {
            Assert.areEqual(family.Id, row.PW_Volunteer_Group__c, 'booked through the family');
            Assert.areEqual('Portal', row.PW_Source__c, 'on the portal');
        }
        Assert.areEqual(2, PW_AssignmentPortalTestKit.fake.sent.size(), 'each member is emailed');
        Assert.isTrue(queries <= 14, 'within 14 SOQL: ' + queries);
    }

    @IsTest
    static void aHouseholdManagerBooksTheFamily() {
        System.runAs(PW_AssignmentPortalTestKit.admin()) {
            Account home = PW_TestDataFactory.account().put('PW_Is_Household__c', true).insertOne();
            Contact ana = PW_TestDataFactory.contact()
                .put('LastName', 'Ana')
                .put('AccountId', home.Id)
                .put('PW_Manages_Household__c', true)
                .insertOne();
            Contact ben = PW_TestDataFactory.contact().put('LastName', 'Ben').put('AccountId', home.Id).insertOne();
            PW_Shift__c park = PW_AssignmentPortalTestKit.openShift(10, 1);

            List<PW_AssignmentResultDto> results = PW_AssignmentPortalTestKit.service()
                .claimShiftForMembers(
                    PW_AssignmentPortalTestKit.signedIn(ana.Id),
                    park.Id,
                    new List<Id>{ ana.Id, ben.Id }
                );

            Assert.areEqual('Confirmed', results[0].status, 'Ana books herself');
            Assert.areEqual('Confirmed', results[1].status, 'and Ben');
            Assert.isNull(bookings(park.Id)[1].PW_Volunteer_Group__c, 'a household is not a group');
        }
    }

    @IsTest
    static void aLeaderCannotBookSomeoneOutsideTheirGroup() {
        System.runAs(PW_AssignmentPortalTestKit.admin()) {
            Contact ana = PW_AssignmentPortalTestKit.person('Ana');
            Contact luis = PW_AssignmentPortalTestKit.person('Luis');
            Contact zoe = PW_AssignmentPortalTestKit.person('Zoe');
            PW_Volunteer_Group__c family = PW_TestDataFactoryPeople.volunteerGroup().withLeader(ana.Id).insertOne();
            PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(family.Id).withContact(luis.Id).insertOne();
            PW_Shift__c park = PW_AssignmentPortalTestKit.openShift(10, 1);
            PW_Identity me = PW_AssignmentPortalTestKit.signedIn(ana.Id);
            List<Id> tooMany = new List<Id>();
            for (Integer i = 0; i < 51; i++) {
                tooMany.add(luis.Id);
            }

            Assert.areEqual(
                'PW_Error_Asg_Not_Your_Member',
                refusal(me, park.Id, new List<Id>{ luis.Id, zoe.Id }),
                'Zoe is not in the family'
            );
            Assert.areEqual(
                'PW_Error_Asg_Not_Your_Member',
                refusal(me, park.Id, new List<Id>{ park.Id }),
                'not a person'
            );
            Assert.areEqual('PW_Error_Validation', refusal(me, park.Id, new List<Id>()), 'nobody');
            Assert.areEqual('PW_Error_Validation', refusal(me, park.Id, tooMany), 'more than 50');
            Assert.areEqual(0, bookings(park.Id).size(), 'nobody is booked');
        }
    }

    @IsTest
    static void aMemberWhoCannotGoComesBackWithTheReason() {
        System.runAs(PW_AssignmentPortalTestKit.admin()) {
            Contact ana = PW_AssignmentPortalTestKit.person('Ana');
            Contact mia = PW_AssignmentPortalTestKit.person('Mia');
            PW_Volunteer_Group__c family = PW_TestDataFactoryPeople.volunteerGroup().withLeader(ana.Id).insertOne();
            PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(family.Id).withContact(mia.Id).insertOne();
            PW_Shift__c warehouse = PW_AssignmentPortalTestKit.openShift(10, 1);
            PW_AssignmentPortalTestKit.fake.blocked.put(mia.Id, 'BelowMinimumAge');

            List<PW_AssignmentResultDto> results = PW_AssignmentPortalTestKit.service()
                .claimShiftForMembers(
                    PW_AssignmentPortalTestKit.signedIn(ana.Id),
                    warehouse.Id,
                    new List<Id>{ mia.Id }
                );

            Assert.isNull(results[0].assignmentId, 'Mia is not booked');
            Assert.areEqual('BelowMinimumAge', results[0].reasons[0].code, 'and the reason says why');
            Assert.areEqual(0, bookings(warehouse.Id).size(), 'nothing saved');
        }
    }

    @IsTest
    static void tenMembersInOneCall() {
        Contact ana = PW_AssignmentPortalTestKit.person('Ana');
        List<Id> members = team(ana.Id, PW_AssignmentPortalService.MAX_GROUP_SIGN_UP);
        PW_Shift__c blitz = PW_AssignmentPortalTestKit.openShift(6, 1);
        Integer queries;
        Integer cpu;

        System.runAs(PW_AssignmentPortalTestKit.guestLike()) {
            Test.startTest();
            PW_AssignmentPortalTestKit.service()
                .claimShiftForMembers(PW_AssignmentPortalTestKit.signedIn(ana.Id), blitz.Id, members);
            queries = Limits.getQueries();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }

        List<PW_Assignment__c> saved = bookings(blitz.Id);
        Assert.areEqual(10, saved.size(), 'everyone is booked');
        Assert.areEqual(4, saved[9].PW_Waitlist_Position__c, 'the last four wait in line');
        Assert.isTrue(queries <= 14, 'within 14 SOQL: ' + queries);
        Assert.isTrue(cpu <= 2500, 'within 2500 ms CPU: ' + cpu);
    }

    @IsTest
    static void elevenMembersAreTooManyForOneSignUp() {
        Contact ana = PW_AssignmentPortalTestKit.person('Ana');
        List<Id> members = team(ana.Id, PW_AssignmentPortalService.MAX_GROUP_SIGN_UP + 1);
        PW_Shift__c blitz = PW_AssignmentPortalTestKit.openShift(40, 1);

        System.runAs(PW_AssignmentPortalTestKit.guestLike()) {
            Assert.areEqual(
                'PW_Error_Asg_Too_Many_Members',
                refusal(PW_AssignmentPortalTestKit.signedIn(ana.Id), blitz.Id, members),
                'eleven people'
            );
            List<Id> twice = new List<Id>(members);
            twice.remove(0);
            twice.addAll(twice);
            Assert.areEqual(20, twice.size(), 'twenty Ids');
            PW_AssignmentPortalTestKit.service()
                .claimShiftForMembers(PW_AssignmentPortalTestKit.signedIn(ana.Id), blitz.Id, twice);
        }

        Assert.areEqual(10, bookings(blitz.Id).size(), 'ten different people count as ten');
    }

    // A group led by the leader, with this many members.
    private static List<Id> team(Id leaderId, Integer size) {
        PW_Volunteer_Group__c team = PW_TestDataFactoryPeople.volunteerGroup().withLeader(leaderId).insertOne();
        List<Id> members = new List<Id>();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact member : PW_TestDataFactory.createContacts(size)) {
            members.add(member.Id);
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Group_Member__c.PW_Volunteer_Group__c => team.Id,
                    PW_Group_Member__c.PW_Contact__c => member.Id
                }
            );
        }
        PW_TestDataFactoryPeople.groupMember().insertRows(rows);
        return members;
    }

    @IsTest
    static void theOtherPortalOperationsRefuseBadInput() {
        System.runAs(PW_AssignmentPortalTestKit.admin()) {
            PW_Identity me = PW_AssignmentPortalTestKit.signedIn(PW_AssignmentPortalTestKit.person('Ana').Id);
            List<String> labels = new List<String>();
            try {
                PW_AssignmentPortalTestKit.service().cancelMyAssignment(me, null, null);
            } catch (PW_Exception error) {
                labels.add(error.getLabelKey());
            }
            try {
                PW_AssignmentPortalTestKit.service().listMySchedule(me, null);
            } catch (PW_Exception error) {
                labels.add(error.getLabelKey());
            }
            try {
                PW_AssignmentPortalTestKit.service().listLedRoster(me, null);
            } catch (PW_Exception error) {
                labels.add(error.getLabelKey());
            }
            Assert.areEqual(
                new List<String>{ 'PW_Error_Not_Found', 'PW_Error_Validation', 'PW_Error_Not_Authorized' },
                labels,
                'no booking, no range, and a lead roster without the lead scope are refused'
            );
        }
    }
}
