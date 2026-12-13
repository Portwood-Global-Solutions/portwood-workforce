/**
 * Tests for the portal operations of the Core part of the Placements service (My Commitments and
 * logging hours): PLC-001 in score/tasks/plc.yaml and its scenarios in score/acceptance/plc.feature.
 */
@IsTest(testFor='ApexClass:PW_PlacementsCoreSystem, ApexClass:PW_PlacementsCoreService')
private class PW_PlacementsCoreSystemTest {
    private static Id mentorId;

    private static User portalCaller() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_IPlacementsCoreService service() {
        return PW_PlacementsServices.core();
    }

    private static PW_Identity volunteer(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static Contact person(String firstName, String lastName) {
        return PW_TestDataFactoryPeople.contact().put('FirstName', firstName).put('LastName', lastName).insertOne();
    }

    private static void mentor() {
        PW_Program__c program = PW_TestDataFactoryPrograms.program().put('Name', 'Youth Mentoring').insertOne();
        mentorId = PW_TestDataFactoryPrograms.role().withProgram(program.Id).put('Name', 'Mentor').insertOne().Id;
    }

    private static PW_Placement__c placement(Contact who, String status) {
        return PW_TestDataFactoryScheduling.placement()
            .withContact(who.Id)
            .withRole(mentorId)
            .put('PW_Status__c', status)
            .put('PW_Schedule__c', 'Tuesdays 4 to 6 pm')
            .put('PW_Start_Date__c', Date.today().addMonths(-1))
            .insertOne();
    }

    private static PW_PlacementHoursInputDto entry(Id placementId, Decimal hours) {
        PW_PlacementHoursInputDto result = new PW_PlacementHoursInputDto();
        result.placementId = placementId;
        result.entryDate = Date.today().addDays(-1);
        result.hours = hours;
        result.description = 'Homework help';
        return result;
    }

    private static Integer entryCount() {
        return [SELECT COUNT() FROM PW_Time_Entry__c WITH SYSTEM_MODE LIMIT 2000];
    }

    private static String refusal(PW_Identity identity, PW_PlacementHoursInputDto hours) {
        try {
            service().logMyPlacementHours(identity, hours);
            return 'saved';
        } catch (PW_Exception refused) {
            return refused.getLabelKey();
        }
    }

    @IsTest
    static void listMyCommitmentsShowsOnlyThePersonsOwn() {
        mentor();
        Contact ava = person('Ava', 'Reed');
        placement(ava, 'Active');
        placement(person('Ben', 'Ortiz'), 'Active');
        List<PW_PlacementViewDto> mine;
        System.runAs(portalCaller()) {
            Test.startTest();
            mine = service().listMyCommitments(volunteer(ava.Id));
            Assert.isTrue(Limits.getQueries() <= 2, 'listMyCommitments stays within 2 queries');
            Test.stopTest();
        }
        Assert.areEqual(1, mine.size(), 'Only Ava\'s placement');
        Assert.areEqual('Mentor', mine[0].roleName, 'The role');
        Assert.areEqual('Tuesdays 4 to 6 pm', mine[0].scheduleText, 'The schedule');
        Assert.areEqual(ava.Id, mine[0].contactId, 'Ava\'s own');
    }

    @IsTest
    static void logMyPlacementHoursSavesPendingHours() {
        mentor();
        Contact ava = person('Ava', 'Reed');
        PW_Placement__c avas = placement(ava, 'Active');
        PW_TimeEntryViewDto view;
        System.runAs(portalCaller()) {
            Test.startTest();
            view = service().logMyPlacementHours(volunteer(ava.Id), entry(avas.Id, 3));
            Assert.isTrue(Limits.getQueries() <= 2, 'logMyPlacementHours stays within 2 queries');
            Test.stopTest();
        }
        Assert.areEqual(3, view.hours, 'The hours');
        Assert.areEqual('Pending', view.status, 'Hours wait for the supervisor');
        Assert.areEqual('Placement', view.source, 'The hours came from a placement');
        Assert.areEqual('Youth Mentoring', view.programName, 'The role\'s program');
        PW_Time_Entry__c saved = [
            SELECT PW_Contact__c, PW_Placement__c, PW_Date__c, PW_Hours__c, PW_Description__c, PW_Status__c
            FROM PW_Time_Entry__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(ava.Id, saved.PW_Contact__c, 'Person');
        Assert.areEqual(avas.Id, saved.PW_Placement__c, 'Placement');
        Assert.areEqual(Date.today().addDays(-1), saved.PW_Date__c, 'Date');
        Assert.areEqual('Homework help', saved.PW_Description__c, 'What Was Done');
        Assert.areEqual('Pending', saved.PW_Status__c, 'Status');
    }

    @IsTest
    static void logMyPlacementHoursRefusesWhatDoesNotFit() {
        mentor();
        Contact ava = person('Ava', 'Reed');
        PW_Identity me = volunteer(ava.Id);
        PW_Placement__c avas = placement(ava, 'Active');
        PW_Placement__c ended = placement(ava, 'Ended');
        PW_Placement__c lapsed = placement(ava, 'Active');
        update new PW_Placement__c(Id = lapsed.Id, PW_End_Date__c = Date.today().addDays(-10));
        PW_Placement__c bens = placement(person('Ben', 'Ortiz'), 'Active');
        PW_PlacementHoursInputDto early = entry(avas.Id, 2);
        early.entryDate = Date.today().addMonths(-2);
        PW_PlacementHoursInputDto future = entry(avas.Id, 2);
        future.entryDate = Date.today().addDays(1);
        Map<String, String> keys = new Map<String, String>();
        System.runAs(portalCaller()) {
            keys.put('ended', refusal(me, entry(ended.Id, 2)));
            keys.put('lapsed', refusal(me, entry(lapsed.Id, 2)));
            keys.put('tooHigh', refusal(me, entry(avas.Id, 25)));
            keys.put('others', refusal(me, entry(bens.Id, 2)));
            keys.put('contact', refusal(me, entry(ava.Id, 2)));
            keys.put('none', refusal(me, null));
            keys.put('zero', refusal(me, entry(avas.Id, 0)));
            keys.put('early', refusal(me, early));
            keys.put('future', refusal(me, future));
        }
        Assert.areEqual('PW_Error_Plc_Ended', keys.get('ended'), 'An ended placement');
        Assert.areEqual('PW_Error_Plc_Ended', keys.get('lapsed'), 'A placement past its end');
        Assert.areEqual('PW_Error_Hrs_Hours_Too_High', keys.get('tooHigh'), 'More than a day');
        Assert.areEqual('PW_Error_Not_Found', keys.get('others'), 'Someone else\'s placement');
        Assert.areEqual('PW_Error_Not_Found', keys.get('contact'), 'An Id that is not a placement');
        Assert.areEqual('PW_Error_Not_Found', keys.get('none'), 'No entry');
        Assert.areEqual('PW_Error_Validation', keys.get('zero'), 'No hours');
        Assert.areEqual('PW_Error_Validation', keys.get('early'), 'A day before the start');
        Assert.areEqual('PW_Error_Validation', keys.get('future'), 'A day still to come');
        Assert.areEqual(0, entryCount(), 'No Time Entry is saved');
    }

    @IsTest
    static void aSessionWithoutTheSelfScopeIsRefusedBeforeAnyQuery() {
        mentor();
        Contact ava = person('Ava', 'Reed');
        PW_Placement__c avas = placement(ava, 'Active');
        PW_Identity kiosk = new PW_Identity(ava.Id, PW_Identity.MODE_KIOSK, null);
        User caller = portalCaller();
        String listing;
        System.runAs(caller) {
            Test.startTest();
            Assert.areEqual('PW_Error_Not_Authorized', refusal(kiosk, entry(avas.Id, 2)), 'A kiosk session');
            Assert.areEqual('PW_Error_Not_Authorized', refusal(null, entry(avas.Id, 2)), 'No session');
            try {
                service().listMyCommitments(null);
            } catch (PW_Exception refused) {
                listing = refused.getLabelKey();
            }
            Assert.areEqual(0, Limits.getQueries(), 'No query ran');
            Test.stopTest();
        }
        Assert.areEqual('PW_Error_Not_Authorized', listing, 'No session for My Commitments');
        Assert.areEqual(0, entryCount(), 'No Time Entry is saved');
    }

    @IsTest
    static void markThankedSetsThankedOn() {
        mentor();
        PW_Placement__c avas = placement(person('Ava', 'Reed'), 'Ended');
        System.runAs(portalCaller()) {
            new PW_PlacementsCoreSystem().markThanked(avas.Id);
        }
        Assert.isNotNull(
            [SELECT PW_Thanked_On__c FROM PW_Placement__c WHERE Id = :avas.Id WITH SYSTEM_MODE].PW_Thanked_On__c,
            'Thanked On is set'
        );
    }
}
