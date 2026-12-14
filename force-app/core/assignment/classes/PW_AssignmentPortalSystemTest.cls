/**
 * Tests for PW_AssignmentPortalSystem: who a signed-in person may book, and which bookings matter
 * to a new booking, read in system mode for a user with no object access.
 */
@IsTest(testFor='ApexClass:PW_AssignmentPortalSystem')
private class PW_AssignmentPortalSystemTest {
    @IsTest
    static void aLeaderMayBookTheirGroupAndNoOneElse() {
        Contact lee = PW_TestDataFactory.contact().put('LastName', 'Lee').insertOne();
        Contact kim = PW_TestDataFactory.contact().put('LastName', 'Kim').insertOne();
        Contact sam = PW_TestDataFactory.contact().put('LastName', 'Sam').insertOne();
        Contact outsider = PW_TestDataFactory.contact().put('LastName', 'Out').insertOne();
        PW_Volunteer_Group__c team = PW_TestDataFactoryPeople.volunteerGroup().insertOne();
        PW_TestDataFactoryPeople.groupMember()
            .withVolunteerGroup(team.Id)
            .withContact(lee.Id)
            .put('PW_Member_Type__c', 'Leader')
            .insertOne();
        PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(team.Id).withContact(kim.Id).insertOne();
        PW_TestDataFactoryPeople.groupMember().withVolunteerGroup(team.Id).withContact(sam.Id).insertOne();
        Map<Id, Id> allowed;

        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            allowed = new PW_AssignmentPortalSystem().bookableBy(lee.Id, new Set<Id>{ kim.Id, outsider.Id });
        }

        Assert.areEqual(team.Id, allowed.get(kim.Id), 'Kim is booked through the team');
        Assert.isTrue(allowed.containsKey(lee.Id), 'Lee may book herself');
        Assert.isFalse(allowed.containsKey(outsider.Id), 'the outsider is not hers to book');
        Assert.isFalse(allowed.containsKey(sam.Id), 'only the people asked for are returned');
    }

    @IsTest
    static void readsTheBookingsAroundAShift() {
        Contact ana = PW_TestDataFactory.contact().put('LastName', 'Ana').insertOne();
        Datetime nine = Datetime.now().addDays(1);
        PW_Shift__c target = PW_TestDataFactoryScheduling.shift().withStart(nine).withEnd(nine.addHours(3)).insertOne();
        PW_Shift__c sameTime = PW_TestDataFactoryScheduling.shift()
            .withStart(nine.addHours(1))
            .withEnd(nine.addHours(2))
            .insertOne();
        PW_Shift__c later = PW_TestDataFactoryScheduling.shift()
            .withStart(nine.addDays(1))
            .withEnd(nine.addDays(1).addHours(2))
            .insertOne();
        PW_TestDataFactoryScheduling.assignment()
            .withShift(sameTime.Id)
            .withContact(ana.Id)
            .withStatus('Confirmed')
            .insertOne();
        PW_TestDataFactoryScheduling.assignment()
            .withShift(later.Id)
            .withContact(ana.Id)
            .withStatus('Confirmed')
            .insertOne();
        PW_TestDataFactoryScheduling.assignment().withShift(target.Id).withStatus('Waitlisted').insertOne();
        List<PW_Assignment__c> rows;
        PW_Shift__c locked;

        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            PW_AssignmentPortalSystem data = new PW_AssignmentPortalSystem();
            locked = data.shiftToBook(target.Id);
            rows = data.bookingsAround(locked, new Set<Id>{ ana.Id });
        }

        Assert.areEqual(target.Id, locked.Id, 'the shift is read');
        Assert.areEqual(2, rows.size(), 'the line on the shift and her booking at the same time, not the later one');
    }

    @IsTest
    static void checksEveryoneInOneEligibilityCall() {
        List<Contact> people = PW_TestDataFactory.createContacts(50);
        Set<Id> contactIds = new Map<Id, Contact>(people).keySet();
        Datetime nine = Datetime.now().addDays(2);
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().withStart(nine).withEnd(nine.addHours(3)).insertOne();
        Map<Id, PW_EligibilityResultDto> answers;
        Map<Id, PW_EligibilityResultDto> none;
        Integer queries;

        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            Test.startTest();
            answers = new PW_AssignmentPortalSystem().eligibility(contactIds, shift.Id);
            queries = Limits.getQueries();
            none = new PW_AssignmentPortalSystem().eligibility(new Set<Id>(), shift.Id);
            Test.stopTest();
        }

        Assert.areEqual(50, answers.size(), 'one answer per person');
        Assert.areEqual(shift.Id, answers.get(people[0].Id).shiftId, 'about the shift asked for');
        Assert.isNotNull(answers.get(people[49].Id).eligible, 'with a yes or no');
        Assert.isTrue(queries <= 10, 'fifty people cost ' + queries + ' SOQL');
        Assert.isTrue(none.isEmpty(), 'nobody to check asks nothing');
    }
}
