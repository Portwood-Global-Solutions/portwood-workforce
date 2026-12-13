/**
 * Tests for PW_AssignmentPortalService (card ASG-002): a signed-in person claims a shift for
 * themselves or for the members of their group or household. Eligibility and Messaging are swapped
 * for a double. The guest cases run as a user with no object access, as the site guest user has.
 */
@IsTest(testFor='ApexClass:PW_AssignmentPortalService, ApexClass:PW_AssignmentPortalSystem')
private class PW_AssignmentPortalServiceTest {
    private static Fake fake = new Fake();

    private static PW_IAssignmentPortalService service() {
        PW_ServiceRegistry.setOverride('PW_EligibilityChecksService', fake);
        PW_AssignmentPortalSystem.checks = fake;
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', fake);
        return PW_AssignmentServices.portal();
    }

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static PW_Shift__c openShift(Integer capacity, Integer daysAhead) {
        Datetime startsAt = Datetime.now().addDays(daysAhead);
        return PW_TestDataFactoryScheduling.shift()
            .withCapacity(capacity)
            .withStart(startsAt)
            .withEnd(startsAt.addHours(3))
            .insertOne();
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactory.contact().put('LastName', lastName).insertOne();
    }

    private static void bookOn(Id shiftId, Id contactId) {
        PW_TestDataFactoryScheduling.assignment()
            .withShift(shiftId)
            .withContact(contactId)
            .withStatus('Confirmed')
            .insertOne();
    }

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
                service().claimShift(identity, shiftId);
            } else {
                service().claimShiftForMembers(identity, shiftId, members);
            }
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void aGuestClaimsAnOpenShiftAndThenJoinsALine() {
        PW_Shift__c open = openShift(3, 1);
        bookOn(open.Id, person('Dee').Id);
        PW_Shift__c full = openShift(1, 2);
        bookOn(full.Id, person('Eve').Id);
        Contact ana = person('Ana');
        User guest = guestLike();
        PW_AssignmentResultDto confirmed;
        PW_AssignmentResultDto waiting;
        Integer queries;

        System.runAs(guest) {
            Test.startTest();
            confirmed = service().claimShift(signedIn(ana.Id), open.Id);
            queries = Limits.getQueries();
            waiting = service().claimShift(signedIn(ana.Id), full.Id);
            Test.stopTest();
        }

        Assert.areEqual('Confirmed', confirmed.status, 'Ana gets the open spot');
        PW_Assignment__c saved = bookings(open.Id)[1];
        Assert.areEqual(confirmed.assignmentId, saved.Id, 'her booking is saved');
        Assert.areEqual('Portal', saved.PW_Source__c, 'booked on the portal');
        Assert.areEqual('Waitlisted', waiting.status, 'the full shift puts her in line');
        Assert.areEqual(1, waiting.waitlistPosition, 'first in line');
        Assert.areEqual('PW_Shift_Confirmation', fake.sent[0].templateKey, 'she is confirmed by email');
        Assert.areEqual(ana.Id, fake.sent[0].contactId, 'the email goes to Ana');
        Assert.areEqual('PW_Waitlist_Joined', fake.sent[1].templateKey, 'and told she is in line');
        Assert.areEqual(2, PW_AssignmentBooking.published.size(), 'one event per booking');
        Assert.isTrue(queries <= 12, 'within 12 SOQL: ' + queries);
    }

    @IsTest
    static void claimingTwiceKeepsTheFirstBooking() {
        System.runAs(admin()) {
            PW_Shift__c open = openShift(3, 1);
            Contact ana = person('Ana');
            PW_AssignmentResultDto first = service().claimShift(signedIn(ana.Id), open.Id);
            PW_AssignmentResultDto second = service().claimShift(signedIn(ana.Id), open.Id);

            Assert.areEqual(first.assignmentId, second.assignmentId, 'the same booking');
            Assert.areEqual(1, bookings(open.Id).size(), 'no second booking');
        }
    }

    @IsTest
    static void claimIsRefusedWithThePlainReason() {
        System.runAs(admin()) {
            Contact ana = person('Ana');
            PW_Identity me = signedIn(ana.Id);
            PW_Shift__c open = openShift(3, 1);
            PW_Shift__c invited = PW_TestDataFactoryScheduling.shift()
                .put('PW_Visibility__c', 'Invite Only')
                .insertOne();
            PW_Shift__c started = openShift(3, 0);
            PW_Shift__c cancelled = PW_TestDataFactoryScheduling.shift().withStatus('Cancelled').insertOne();
            PW_Shift__c gone = openShift(3, 1);
            delete gone;

            fake.blocked.put(ana.Id, 'MissingWaiver');
            Assert.areEqual('PW_Error_Asg_Not_Eligible', refusal(me, open.Id, null), 'missing a waiver');
            fake.blocked.clear();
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
        System.runAs(admin()) {
            Contact ana = person('Ana');
            Datetime nine = Datetime.newInstance(Date.today().addDays(1), Time.newInstance(9, 0, 0, 0));
            PW_Shift__c morning = PW_TestDataFactoryScheduling.shift()
                .withStart(nine)
                .withEnd(nine.addHours(3))
                .insertOne();
            bookOn(morning.Id, ana.Id);
            PW_Shift__c sorting = PW_TestDataFactoryScheduling.shift()
                .withStart(nine.addHours(1))
                .withEnd(nine.addHours(4))
                .insertOne();

            Assert.areEqual('PW_Error_Asg_Overlap', refusal(signedIn(ana.Id), sorting.Id, null), 'she is busy then');
            Assert.areEqual(0, bookings(sorting.Id).size(), 'not booked');
        }
    }

    @IsTest
    static void aFullShiftWithNoWaitlistIsRefused() {
        System.runAs(admin()) {
            PW_Shift__c full = openShift(1, 1);
            bookOn(full.Id, person('Dee').Id);
            PW_AssignmentBooking.waitlistsOnOverride = false;

            Assert.areEqual('PW_Error_Asg_Not_Eligible', refusal(signedIn(person('Ana').Id), full.Id, null), 'full');
            Assert.areEqual(1, bookings(full.Id).size(), 'only Dee');
        }
    }

    @IsTest
    static void aGroupLeaderBooksTheirMembers() {
        Contact ana = person('Ana');
        Contact luis = person('Luis');
        Contact mia = person('Mia');
        PW_Volunteer_Group__c family = PW_TestDataFactoryPeople.volunteerGroup().withLeader(ana.Id).insertOne();
        PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(family.Id).withContact(luis.Id).insertOne();
        PW_TestDataFactoryPeople.groupMember()
            .withVolunteerGroup(family.Id)
            .withContact(mia.Id)
            .put('PW_Member_Type__c', 'Minor')
            .insertOne();
        PW_Shift__c park = openShift(10, 1);
        List<PW_AssignmentResultDto> results;
        Integer queries;

        System.runAs(guestLike()) {
            Test.startTest();
            results = service().claimShiftForMembers(signedIn(ana.Id), park.Id, new List<Id>{ luis.Id, mia.Id });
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
        Assert.areEqual(2, fake.sent.size(), 'each member is emailed');
        Assert.isTrue(queries <= 14, 'within 14 SOQL: ' + queries);
    }

    @IsTest
    static void aHouseholdManagerBooksTheFamily() {
        System.runAs(admin()) {
            Account home = PW_TestDataFactory.account().put('PW_Is_Household__c', true).insertOne();
            Contact ana = PW_TestDataFactory.contact()
                .put('LastName', 'Ana')
                .put('AccountId', home.Id)
                .put('PW_Manages_Household__c', true)
                .insertOne();
            Contact ben = PW_TestDataFactory.contact().put('LastName', 'Ben').put('AccountId', home.Id).insertOne();
            PW_Shift__c park = openShift(10, 1);

            List<PW_AssignmentResultDto> results = service()
                .claimShiftForMembers(signedIn(ana.Id), park.Id, new List<Id>{ ana.Id, ben.Id });

            Assert.areEqual('Confirmed', results[0].status, 'Ana books herself');
            Assert.areEqual('Confirmed', results[1].status, 'and Ben');
            Assert.isNull(bookings(park.Id)[1].PW_Volunteer_Group__c, 'a household is not a group');
        }
    }

    @IsTest
    static void aLeaderCannotBookSomeoneOutsideTheirGroup() {
        System.runAs(admin()) {
            Contact ana = person('Ana');
            Contact luis = person('Luis');
            Contact zoe = person('Zoe');
            PW_Volunteer_Group__c family = PW_TestDataFactoryPeople.volunteerGroup().withLeader(ana.Id).insertOne();
            PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(family.Id).withContact(luis.Id).insertOne();
            PW_Shift__c park = openShift(10, 1);
            PW_Identity me = signedIn(ana.Id);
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
        System.runAs(admin()) {
            Contact ana = person('Ana');
            Contact mia = person('Mia');
            PW_Volunteer_Group__c family = PW_TestDataFactoryPeople.volunteerGroup().withLeader(ana.Id).insertOne();
            PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(family.Id).withContact(mia.Id).insertOne();
            PW_Shift__c warehouse = openShift(10, 1);
            fake.blocked.put(mia.Id, 'BelowMinimumAge');

            List<PW_AssignmentResultDto> results = service()
                .claimShiftForMembers(signedIn(ana.Id), warehouse.Id, new List<Id>{ mia.Id });

            Assert.isNull(results[0].assignmentId, 'Mia is not booked');
            Assert.areEqual('BelowMinimumAge', results[0].reasons[0].code, 'and the reason says why');
            Assert.areEqual(0, bookings(warehouse.Id).size(), 'nothing saved');
        }
    }

    @IsTest
    static void tenMembersInOneCall() {
        Contact ana = person('Ana');
        List<Id> members = team(ana.Id, PW_AssignmentPortalService.MAX_GROUP_SIGN_UP);
        PW_Shift__c blitz = openShift(6, 1);
        Integer queries;
        Integer cpu;

        System.runAs(guestLike()) {
            Test.startTest();
            service().claimShiftForMembers(signedIn(ana.Id), blitz.Id, members);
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
        Contact ana = person('Ana');
        List<Id> members = team(ana.Id, PW_AssignmentPortalService.MAX_GROUP_SIGN_UP + 1);
        PW_Shift__c blitz = openShift(40, 1);

        System.runAs(guestLike()) {
            Assert.areEqual(
                'PW_Error_Asg_Too_Many_Members',
                refusal(signedIn(ana.Id), blitz.Id, members),
                'eleven people'
            );
            List<Id> twice = new List<Id>(members);
            twice.remove(0);
            twice.addAll(twice);
            Assert.areEqual(20, twice.size(), 'twenty Ids');
            service().claimShiftForMembers(signedIn(ana.Id), blitz.Id, twice);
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
    static void theOtherPortalOperationsAreNotBuiltYet() {
        System.runAs(admin()) {
            PW_Identity me = signedIn(person('Ana').Id);
            List<String> labels = new List<String>();
            try {
                service().cancelMyAssignment(me, null, null);
            } catch (PW_Exception error) {
                labels.add(error.getLabelKey());
            }
            try {
                service().listMySchedule(me, null);
            } catch (PW_Exception error) {
                labels.add(error.getLabelKey());
            }
            try {
                service().listLedRoster(me, null);
            } catch (PW_Exception error) {
                labels.add(error.getLabelKey());
            }
            Assert.areEqual(
                new List<String>{ 'PW_Error_Not_Implemented', 'PW_Error_Not_Implemented', 'PW_Error_Not_Authorized' },
                labels,
                'cancel and schedule are not built; the lead roster needs the lead scope'
            );
        }
    }

    /**
     * Stands in for Eligibility and Messaging: everyone may go unless blocked; emails are kept.
     */
    private class Fake implements PW_IEligibilityChecksService, PW_IMessagingSendsService, PW_AssignmentPortalSystem.Checks {
        final Map<Id, String> blocked = new Map<Id, String>();
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Answers one person on the first shift.
         * @param contactId the person
         * @param shiftIds the shifts
         * @return the answer
         */
        public List<PW_EligibilityResultDto> forContact(Id contactId, List<Id> shiftIds) {
            return checkEligibility(new List<Id>{ contactId }, shiftIds);
        }

        /**
         * Answers each person from the blocked map.
         * @param contactIds the people
         * @param shiftIds the shifts
         * @return one answer per person
         */
        public List<PW_EligibilityResultDto> checkEligibility(List<Id> contactIds, List<Id> shiftIds) {
            List<PW_EligibilityResultDto> answers = new List<PW_EligibilityResultDto>();
            for (Id who : contactIds) {
                PW_EligibilityReasonDto why = new PW_EligibilityReasonDto();
                why.code = blocked.get(who);
                why.blocking = true;
                PW_EligibilityResultDto answer = new PW_EligibilityResultDto();
                answer.contactId = who;
                answer.shiftId = shiftIds[0];
                answer.eligible = why.code == null;
                answer.reasons = answer.eligible
                    ? new List<PW_EligibilityReasonDto>()
                    : new List<PW_EligibilityReasonDto>{ why };
                answers.add(answer);
            }
            return answers;
        }

        /**
         * Keeps the emails.
         * @param sends the emails
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used.
         * @param contactIds not used
         * @param roleIds not used
         * @return null
         */
        public List<PW_EligibilityResultDto> checkRoleClearance(List<Id> contactIds, List<Id> roleIds) {
            return null;
        }

        /**
         * Not used.
         * @param identity not used
         * @param shiftIds not used
         * @return null
         */
        public List<PW_EligibilityResultDto> checkMyEligibility(PW_Identity identity, List<Id> shiftIds) {
            return null;
        }

        /**
         * Not used.
         * @param asOf not used
         * @return null
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return null;
        }
    }
}
