/**
 * Tests for the portal path: Eligibility.checkMyEligibility (score/acceptance/elg.feature, ELG-001
 * @guest) and PW_EligibilityChecksSystem, which reads in system mode, so a running user with no
 * object access (as the site guest user has) still gets the signed-in person's answer.
 */
@IsTest(testFor='ApexClass:PW_EligibilityChecksSystem, ApexClass:PW_EligibilityChecksService')
private class PW_EligibilityChecksSystemTest {
    private static PW_IEligibilityChecksService service() {
        return new PW_EligibilityChecksService();
    }

    private static User outsider() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static String refusal(PW_Identity identity, Id shiftId) {
        try {
            service().checkMyEligibility(identity, new List<Id>{ shiftId });
            return 'none';
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
    }

    @IsTest
    static void readsInSystemModeForAUserWithoutAccess() {
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().insertOne();
        System.runAs(outsider()) {
            List<SObject> rows = new PW_EligibilityChecksSystem()
                .read(
                    PW_EligibilityChecksSelector.Query.SHIFTS,
                    new Map<String, Object>{ 'shiftIds' => new Set<Id>{ shift.Id } }
                );
            Assert.areEqual(1, rows.size(), 'The shift asked about is read');
            Assert.areEqual(shift.Id, rows[0].Id, 'Only the shift asked about');
        }
    }

    @IsTest
    static void tellsTheSignedInPersonWhatToDo() {
        PW_Role__c sorter = PW_EligibilityTestData.role(null);
        PW_Role__c forkliftCrew = PW_EligibilityTestData.role(null);
        PW_Waiver_Template__c generalWaiver = PW_EligibilityTestData.waiverTemplate();
        PW_Course__c forklift = PW_TestDataFactoryTraining.course().insertOne();
        PW_EligibilityTestData.requireOn(
            sorter.Id,
            new Map<String, Object>{ 'PW_Waiver_Template__c' => generalWaiver.Id }
        );
        PW_EligibilityTestData.requireOn(
            forkliftCrew.Id,
            new Map<String, Object>{ 'PW_Requirement_Type__c' => 'Training', 'PW_Course__c' => forklift.Id }
        );
        PW_Shift__c foodSort = PW_EligibilityTestData.shiftTomorrow(sorter.Id, 9, 5);
        PW_Shift__c crew = PW_EligibilityTestData.shiftTomorrow(forkliftCrew.Id, 13, 5);
        Contact ana = PW_EligibilityTestData.person(30);
        PW_EligibilityTestData.signWaiver(ana.Id, generalWaiver.Id, 'Self');
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();
        PW_Identity identity = new PW_Identity(ana.Id, PW_Identity.MODE_MAGIC_LINK, null);

        System.runAs(outsider()) {
            Test.startTest();
            List<PW_EligibilityResultDto> results = service()
                .checkMyEligibility(identity, new List<Id>{ foodSort.Id, crew.Id });
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(2, results.size(), 'One result per shift');
            Assert.isTrue(queries <= 10, 'Within 10 queries, used ' + queries);
            Assert.areEqual(ana.Id, results[0].contactId, 'About Ana');
            Assert.areEqual(ana.Id, results[1].contactId, 'About Ana');
            Assert.isTrue(results[0].eligible, 'Ana may take Saturday Food Sort');
            Assert.isFalse(results[1].eligible, 'Ana may not take Forklift Crew');
            PW_EligibilityReasonDto reason = results[1].reasons[0];
            Assert.areEqual('MissingTraining', reason.code, 'Ana needs the course');
            Assert.areEqual('takeCourse', reason.actionKey, 'The next step is the course');
            Assert.areEqual('#/requirements', reason.actionUrl, 'A link to start it');
        }
    }

    @IsTest
    static void anInviteOnlyShiftWithoutAnInviteIsAnUnknownShift() {
        PW_Shift__c retreat = PW_TestDataFactoryScheduling.shift().put('PW_Visibility__c', 'Invite Only').insertOne();
        PW_Role__c privateRole = (PW_Role__c) PW_TestDataFactoryPrograms.role()
            .put('PW_Visibility__c', 'Invite Only')
            .insertOne();
        PW_Shift__c invitedShift = PW_TestDataFactoryScheduling.shift().withRole(privateRole.Id).insertOne();
        Contact ana = PW_EligibilityTestData.person(30);
        PW_TestDataFactoryPrograms.invite().put('PW_Contact__c', ana.Id).put('PW_Role__c', privateRole.Id).insertOne();
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();
        PW_Identity identity = new PW_Identity(ana.Id, PW_Identity.MODE_MAGIC_LINK, null);

        System.runAs(outsider()) {
            Assert.areEqual(
                'PW_Error_Elg_Unknown_Shift',
                refusal(identity, retreat.Id),
                'Answered as an unknown shift'
            );
            List<PW_EligibilityResultDto> invited = service()
                .checkMyEligibility(identity, new List<Id>{ invitedShift.Id });
            Assert.areEqual(1, invited.size(), 'An invite to the role opens its shifts');
        }
    }

    @IsTest
    static void onlyTheSignedInPersonMayAsk() {
        PW_Shift__c open = PW_TestDataFactoryScheduling.shift().insertOne();
        Contact ana = PW_EligibilityTestData.person(30);
        System.runAs(outsider()) {
            Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, refusal(null, open.Id), 'No identity');
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                refusal(new PW_Identity(ana.Id, PW_Identity.MODE_KIOSK, null), open.Id),
                'A kiosk session without the self scope'
            );
        }
    }

    @IsTest
    static void checksAResolvedPersonForAGuestCaller() {
        PW_Role__c sorter = PW_EligibilityTestData.role(null);
        PW_Waiver_Template__c generalWaiver = PW_EligibilityTestData.waiverTemplate();
        PW_EligibilityTestData.requireOn(
            sorter.Id,
            new Map<String, Object>{ 'PW_Waiver_Template__c' => generalWaiver.Id }
        );
        PW_Shift__c foodSort = PW_EligibilityTestData.shiftTomorrow(sorter.Id, 9, 5);
        Contact ana = PW_EligibilityTestData.person(30);
        Contact ben = PW_EligibilityTestData.person(30);
        PW_EligibilityTestData.signWaiver(ana.Id, generalWaiver.Id, 'Self');
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();

        System.runAs(outsider()) {
            List<PW_EligibilityResultDto> forAna = PW_EligibilityChecksSystem.checkForContact(
                ana.Id,
                new List<Id>{ foodSort.Id }
            );
            List<PW_EligibilityResultDto> forBen = PW_EligibilityChecksSystem.checkForContact(
                ben.Id,
                new List<Id>{ foodSort.Id }
            );
            Assert.isTrue(forAna[0].eligible, 'Ana signed the waiver');
            Assert.areEqual(
                new List<String>{ 'MissingWaiver' },
                PW_EligibilityTestData.codes(forBen[0]),
                'Ben did not'
            );
            Assert.areEqual(ben.Id, forBen[0].contactId, 'Only about the person passed in');
            try {
                PW_EligibilityChecksSystem.checkForContact(foodSort.Id, new List<Id>{ foodSort.Id });
                Assert.fail('Only a Contact may be checked');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'Refused as not authorized');
            }
        }
    }

    @IsTest
    static void checksAWholeGroupInOneBudgetAndClosesWhatAMemberMayNotSee() {
        PW_Role__c sorter = PW_EligibilityTestData.role(null);
        PW_Shift__c open = PW_EligibilityTestData.shiftTomorrow(sorter.Id, 9, 300);
        PW_Shift__c retreat = PW_TestDataFactoryScheduling.shift()
            .withRole(sorter.Id)
            .withStart(PW_EligibilityTestData.tomorrowAt(13))
            .withEnd(PW_EligibilityTestData.tomorrowAt(16))
            .put('PW_Visibility__c', 'Invite Only')
            .insertOne();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    Contact.PW_Volunteer_Status__c => 'Active',
                    Contact.Birthdate => Date.today().addYears(-30)
                }
            );
        }
        List<Contact> members = PW_TestDataFactory.createContacts(rows);
        List<Map<SObjectField, Object>> invites = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < 100; i++) {
            invites.add(
                new Map<SObjectField, Object>{
                    PW_Invite__c.PW_Contact__c => members[i].Id,
                    PW_Invite__c.PW_Shift__c => retreat.Id
                }
            );
        }
        PW_TestDataFactoryPrograms.invite().insertRows(invites);
        Set<Id> memberIds = new Map<Id, Contact>(members).keySet();
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();

        System.runAs(outsider()) {
            Test.startTest();
            Map<Id, List<PW_EligibilityResultDto>> byMember = PW_EligibilityChecksSystem.checkForContacts(
                memberIds,
                new Set<Id>{ open.Id, retreat.Id }
            );
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, byMember.size(), 'Every member');
            Assert.isTrue(queries <= 10, 'Within 10 queries, used ' + queries);
            Assert.isTrue(cpu <= 2000, 'Within 2000 ms of CPU, used ' + cpu);
            Map<Id, PW_EligibilityResultDto> invited = byShift(byMember.get(members[0].Id));
            Map<Id, PW_EligibilityResultDto> notInvited = byShift(byMember.get(members[199].Id));
            Assert.isTrue(invited.get(open.Id).eligible, 'An open shift');
            Assert.isTrue(invited.get(retreat.Id).eligible, 'Invited to the retreat');
            Assert.isTrue(notInvited.get(open.Id).eligible, 'The open shift is still fine');
            Assert.isFalse(notInvited.get(retreat.Id).eligible, 'Not invited, so not eligible');
            Assert.areEqual(
                new List<String>{ 'ShiftClosed' },
                PW_EligibilityTestData.codes(notInvited.get(retreat.Id)),
                'Only that the shift is closed to them'
            );
        }
    }

    @IsTest
    static void aGroupCheckNeedsResolvedPeople() {
        PW_Shift__c open = PW_TestDataFactoryScheduling.shift().insertOne();
        System.runAs(outsider()) {
            for (Set<Id> people : new List<Set<Id>>{ null, new Set<Id>(), new Set<Id>{ open.Id } }) {
                try {
                    PW_EligibilityChecksSystem.checkForContacts(people, new Set<Id>{ open.Id });
                    Assert.fail('Refused: ' + people);
                } catch (PW_Exception error) {
                    Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'Not authorized');
                }
            }
        }
    }

    private static Map<Id, PW_EligibilityResultDto> byShift(List<PW_EligibilityResultDto> results) {
        Map<Id, PW_EligibilityResultDto> found = new Map<Id, PW_EligibilityResultDto>();
        for (PW_EligibilityResultDto result : results) {
            found.put(result.shiftId, result);
        }
        return found;
    }
}
