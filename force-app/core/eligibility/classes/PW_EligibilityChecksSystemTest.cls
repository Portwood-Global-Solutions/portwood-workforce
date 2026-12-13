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
            Assert.areEqual('elg.action.takeCourse', reason.actionKey, 'The next step is the course');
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
}
