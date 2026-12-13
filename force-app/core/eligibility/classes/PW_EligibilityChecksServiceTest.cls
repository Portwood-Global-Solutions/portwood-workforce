/**
 * Tests for Eligibility.checkEligibility and checkRoleClearance (score/acceptance/elg.feature,
 * ELG-001), and the built-in checks they run. The portal's checkMyEligibility is tested in
 * PW_EligibilityChecksSystemTest, and the 200-person budgets in PW_EligibilityChecksBulkTest.
 */
@IsTest(
    testFor='ApexClass:PW_EligibilityChecksService, ApexClass:PW_EligibilityFacts, ApexClass:PW_AgeEligibilityCheck, ApexClass:PW_WaiverEligibilityCheck, ApexClass:PW_QualificationEligibilityCheck, ApexClass:PW_BackgroundEligibilityCheck, ApexClass:PW_SkillEligibilityCheck, ApexClass:PW_OverlapEligibilityCheck, ApexClass:PW_StatusEligibilityCheck'
)
private class PW_EligibilityChecksServiceTest {
    private static PW_IEligibilityChecksService service() {
        return new PW_EligibilityChecksService();
    }

    private static List<String> codes(PW_EligibilityResultDto result) {
        return PW_EligibilityTestData.codes(result);
    }

    private static PW_EligibilityResultDto checkOne(Id contactId, Id shiftId) {
        return service().checkEligibility(new List<Id>{ contactId }, new List<Id>{ shiftId })[0];
    }

    private static String refusal(List<Id> contactIds, List<Id> shiftIds) {
        try {
            service().checkEligibility(contactIds, shiftIds);
            return 'none';
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
    }

    private static List<Id> fakeIds(Schema.SObjectType objectType, Integer count) {
        String prefix = objectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
        List<Id> ids = new List<Id>();
        for (Integer index = 1; index <= count; index++) {
            ids.add(Id.valueOf(prefix + String.valueOf(index).leftPad(12, '0')));
        }
        return ids;
    }

    @IsTest
    static void listsEveryReasonInOrder() {
        User staff = PW_EligibilityTestData.coordinator();
        PW_EligibilityTestData.peopleOwnerId = staff.Id;
        PW_Role__c sorter = PW_EligibilityTestData.role(16);
        PW_Waiver_Template__c generalWaiver = PW_EligibilityTestData.waiverTemplate();
        PW_Course__c forklift = PW_TestDataFactoryTraining.course().insertOne();
        PW_Requirement__c waiverNeed = PW_EligibilityTestData.requireOn(
            sorter.Id,
            new Map<String, Object>{ 'PW_Waiver_Template__c' => generalWaiver.Id }
        );
        PW_Requirement__c courseNeed = PW_EligibilityTestData.requireOn(
            sorter.Id,
            new Map<String, Object>{ 'PW_Requirement_Type__c' => 'Training', 'PW_Course__c' => forklift.Id }
        );
        PW_Shift__c foodSort = PW_EligibilityTestData.shiftTomorrow(sorter.Id, 9, 1);
        PW_Shift__c laterShift = PW_EligibilityTestData.shiftTomorrow(sorter.Id, 10, 5);
        List<Contact> people = new List<Contact>{
            PW_EligibilityTestData.person(30),
            PW_EligibilityTestData.person(15),
            PW_EligibilityTestData.person(40)
        };
        for (Contact ready : new List<Contact>{ people[0], people[2] }) {
            PW_EligibilityTestData.signWaiver(ready.Id, generalWaiver.Id, 'Self');
            PW_EligibilityTestData.giveCredential(ready.Id, new Map<String, Object>{ 'PW_Course__c' => forklift.Id });
        }
        PW_EligibilityTestData.giveCredential(
            people[1].Id,
            new Map<String, Object>{ 'PW_Course__c' => forklift.Id, 'PW_Status__c' => 'Expired' }
        );
        PW_TestDataFactoryScheduling.assignment().withShift(laterShift.Id).withContact(people[2].Id).insertOne();
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();

        System.runAs(staff) {
            Test.startTest();
            List<PW_EligibilityResultDto> results = service()
                .checkEligibility(
                    new List<Id>{ people[0].Id, people[1].Id, people[2].Id },
                    new List<Id>{ foodSort.Id }
                );
            Integer queries = Limits.getQueries();
            Integer writes = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(3, results.size(), 'One result per person and shift');
            Assert.isTrue(queries <= 10, 'Within 10 queries, used ' + queries);
            Assert.areEqual(0, writes, 'Nothing is written');
            Assert.isTrue(
                results[0].eligible && results[0].reasons.isEmpty(),
                'Ana may take the shift: ' + codes(results[0])
            );
            Assert.isFalse(results[1].eligible, 'Ben may not');
            Assert.areEqual(
                new List<String>{ 'BelowMinimumAge', 'MissingWaiver', 'ExpiredCredential' },
                codes(results[1]),
                'Every reason, in check order'
            );
            for (PW_EligibilityReasonDto reason : results[1].reasons) {
                Assert.isTrue(
                    reason.blocking && String.isNotBlank(reason.messageKey),
                    'Each reason blocks and has a messageKey'
                );
            }
            Assert.areEqual(
                waiverNeed.Id,
                results[1].reasons[1].requirementId,
                'The waiver reason names its requirement'
            );
            Assert.areEqual(
                courseNeed.Id,
                results[1].reasons[2].requirementId,
                'The credential reason names its requirement'
            );
            Assert.areEqual(
                'elg.action.signWaiver',
                results[1].reasons[1].actionKey,
                'The waiver reason has a next step'
            );
            Assert.areEqual(
                'elg.action.renewCredential',
                results[1].reasons[2].actionKey,
                'The credential reason has a next step'
            );
            Assert.areEqual(new List<String>{ 'Overlap' }, codes(results[2]), 'Cal is booked elsewhere then');
            Assert.isFalse(results[2].eligible, 'An overlap blocks');
        }
    }

    @IsTest
    static void doNotPlaceAndAFullShiftAreBothReasons() {
        PW_Shift__c full = PW_EligibilityTestData.shiftTomorrow(PW_EligibilityTestData.role(null).Id, 9, 1);
        PW_TestDataFactoryScheduling.assignment().withShift(full.Id).withStatus('Confirmed').insertOne();
        Contact dee = PW_TestDataFactory.contact().withVolunteerStatus('Do Not Place').insertOne();
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();

        System.runAs(PW_EligibilityTestData.runner()) {
            PW_EligibilityResultDto result = checkOne(dee.Id, full.Id);
            Assert.isFalse(result.eligible, 'Dee may not take the shift');
            Assert.areEqual(
                new List<String>{ 'DoNotPlace', 'CapacityFull' },
                codes(result),
                'Both reasons, status first'
            );
            Assert.isTrue(result.reasons[0].blocking, 'Do Not Place blocks');
            Assert.isFalse(result.reasons[1].blocking, 'A full shift still allows the waitlist');
            Assert.areEqual(
                'elg.reason.doNotPlace',
                result.reasons[0].messageKey,
                'The message key is the catalog key'
            );
        }
    }

    @IsTest
    static void aMinorWhoseWaiverNeedsAGuardianIsToldSo() {
        PW_Role__c sorter = PW_EligibilityTestData.role(null);
        PW_Waiver_Template__c generalWaiver = PW_EligibilityTestData.guardianWaiverTemplate();
        PW_EligibilityTestData.requireOn(
            sorter.Id,
            new Map<String, Object>{ 'PW_Waiver_Template__c' => generalWaiver.Id }
        );
        PW_Shift__c tomorrow = PW_EligibilityTestData.shiftTomorrow(sorter.Id, 9, 5);
        List<Contact> people = new List<Contact>{
            PW_EligibilityTestData.person(15),
            PW_EligibilityTestData.person(15),
            PW_EligibilityTestData.person(30)
        };
        PW_EligibilityTestData.signWaiver(people[0].Id, generalWaiver.Id, 'Self');
        PW_EligibilityTestData.signWaiver(people[1].Id, generalWaiver.Id, 'Guardian');
        PW_EligibilityTestData.signWaiver(people[2].Id, generalWaiver.Id, 'Self');
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();

        System.runAs(PW_EligibilityTestData.runner()) {
            List<PW_EligibilityResultDto> results = service()
                .checkEligibility(
                    new List<Id>{ people[0].Id, people[1].Id, people[2].Id },
                    new List<Id>{ tomorrow.Id }
                );
            Assert.areEqual(new List<String>{ 'GuardianRequired' }, codes(results[0]), 'Mia signed for herself');
            Assert.isFalse(results[0].eligible, 'A missing guardian signature blocks');
            Assert.isTrue(results[1].eligible, 'A guardian signed for Leo');
            Assert.isTrue(results[2].eligible, 'An adult may sign for herself');
        }
    }

    @IsTest
    static void anInactiveCheckIsSkipped() {
        PW_Role__c translator = PW_EligibilityTestData.role(null);
        PW_Skill__c spanish = PW_TestDataFactoryPeople.skill().insertOne();
        PW_EligibilityTestData.requireOn(
            translator.Id,
            new Map<String, Object>{ 'PW_Requirement_Type__c' => 'Skill', 'PW_Skill__c' => spanish.Id }
        );
        PW_Shift__c tomorrow = PW_EligibilityTestData.shiftTomorrow(translator.Id, 9, 5);
        Contact ana = PW_EligibilityTestData.person(30);
        Contact ben = PW_EligibilityTestData.person(30);
        PW_TestDataFactoryPeople.volunteerSkill().withContact(ben.Id).withSkill(spanish.Id).insertOne();
        List<PW_Eligibility_Check__mdt> checks = PW_EligibilityTestData.builtInChecks();
        PW_EligibilityChecksService.checksOverride = checks;

        System.runAs(PW_EligibilityTestData.runner()) {
            List<PW_EligibilityResultDto> active = service()
                .checkEligibility(new List<Id>{ ana.Id, ben.Id }, new List<Id>{ tomorrow.Id });
            Assert.areEqual(new List<String>{ 'MissingSkill' }, codes(active[0]), 'With Skills on, Ana lacks Spanish');
            Assert.isTrue(active[1].eligible, 'Ben speaks Spanish');

            checks[5].PW_Active__c = false;
            PW_EligibilityResultDto skipped = checkOne(ana.Id, tomorrow.Id);
            Assert.isTrue(skipped.eligible, 'With Skills off, Ana may take the shift');
            Assert.isFalse(codes(skipped).contains('MissingSkill'), 'No MissingSkill reason');
        }
    }

    @IsTest
    static void roleClearanceIgnoresDatesAndCapacity() {
        User staff = PW_EligibilityTestData.coordinator();
        PW_EligibilityTestData.peopleOwnerId = staff.Id;
        PW_Role__c mentor = PW_EligibilityTestData.role(null);
        PW_Role__c greeter = PW_EligibilityTestData.role(null);
        PW_Course__c childSafety = PW_TestDataFactoryTraining.course().insertOne();
        PW_EligibilityTestData.requireOn(
            mentor.Id,
            new Map<String, Object>{ 'PW_Requirement_Type__c' => 'Background Check' }
        );
        PW_EligibilityTestData.requireOn(
            mentor.Id,
            new Map<String, Object>{ 'PW_Requirement_Type__c' => 'Training', 'PW_Course__c' => childSafety.Id }
        );
        PW_Shift__c mentorShift = PW_EligibilityTestData.shiftTomorrow(mentor.Id, 9, 1);
        List<Contact> people = new List<Contact>{
            PW_EligibilityTestData.person(30),
            PW_EligibilityTestData.person(30),
            PW_EligibilityTestData.person(30)
        };
        PW_EligibilityTestData.giveCredential(
            people[0].Id,
            new Map<String, Object>{ 'PW_Qualification_Type__c' => 'Background Check' }
        );
        PW_EligibilityTestData.giveCredential(
            people[0].Id,
            new Map<String, Object>{ 'PW_Course__c' => childSafety.Id }
        );
        PW_TestDataFactoryProviderSlots.backgroundCheck()
            .withContact(people[1].Id)
            .withStatus('Needs Review')
            .insertOne();
        PW_TestDataFactoryProviderSlots.backgroundCheck().withContact(people[2].Id).withStatus('Clear').insertOne();
        PW_EligibilityTestData.giveCredential(
            people[2].Id,
            new Map<String, Object>{ 'PW_Course__c' => childSafety.Id }
        );
        PW_TestDataFactoryScheduling.assignment().withShift(mentorShift.Id).withContact(people[0].Id).insertOne();
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();

        System.runAs(staff) {
            Test.startTest();
            List<PW_EligibilityResultDto> results = service()
                .checkRoleClearance(
                    new List<Id>{ people[0].Id, people[1].Id, people[2].Id },
                    new List<Id>{ mentor.Id, greeter.Id }
                );
            Integer queries = Limits.getQueries();
            Integer writes = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(6, results.size(), 'One result per person and role');
            Assert.isTrue(queries <= 8, 'Within 8 queries, used ' + queries);
            Assert.areEqual(0, writes, 'Nothing is written');
            Assert.isNull(results[0].shiftId, 'Role results have no shift');
            Map<String, PW_EligibilityResultDto> found = PW_EligibilityTestData.byPair(results);
            Assert.isTrue(
                found.get(people[0].Id + '|' + mentor.Id).eligible,
                'Ana is cleared to mentor, full shift or not'
            );
            Assert.isTrue(found.get(people[0].Id + '|' + greeter.Id).eligible, 'Ana is cleared to greet');
            Assert.isTrue(found.get(people[2].Id + '|' + mentor.Id).eligible, 'A Clear background check counts');
            Assert.isTrue(found.get(people[1].Id + '|' + greeter.Id).eligible, 'Ben may greet');
            Assert.areEqual(
                new List<String>{ 'MissingTraining', 'BackgroundCheckNotClear' },
                codes(found.get(people[1].Id + '|' + mentor.Id)),
                'Ben is not cleared to mentor'
            );
        }
    }

    @IsTest
    static void eachKindOfCredentialAndStatusIsJudged() {
        PW_Role__c kitchen = PW_EligibilityTestData.role(null);
        PW_Waiver_Template__c waiver = PW_EligibilityTestData.waiverTemplate();
        PW_EligibilityTestData.requireOn(kitchen.Id, new Map<String, Object>{ 'PW_Waiver_Template__c' => waiver.Id });
        PW_EligibilityTestData.requireOn(
            kitchen.Id,
            new Map<String, Object>{
                'PW_Requirement_Type__c' => 'Certification',
                'PW_Qualification_Name__c' => 'Food Handler'
            }
        );
        PW_EligibilityTestData.requireOn(
            kitchen.Id,
            new Map<String, Object>{ 'PW_Requirement_Type__c' => 'Minimum Age', 'PW_Minimum_Age__c' => 21 }
        );
        PW_Shift__c kitchenShift = PW_EligibilityTestData.shiftTomorrow(kitchen.Id, 9, 5);
        List<Contact> people = new List<Contact>{
            PW_EligibilityTestData.person(30),
            PW_EligibilityTestData.person(30),
            PW_EligibilityTestData.person(19),
            PW_TestDataFactory.contact().withAge(30).withVolunteerStatus('Applicant').insertOne()
        };
        PW_EligibilityTestData.expiredWaiver(people[1].Id, waiver.Id);
        for (Integer index : new List<Integer>{ 0, 2, 3 }) {
            PW_EligibilityTestData.signWaiver(people[index].Id, waiver.Id, 'Self');
            PW_EligibilityTestData.giveCredential(
                people[index].Id,
                new Map<String, Object>{ 'PW_Qualification_Name__c' => 'food handler' }
            );
        }
        PW_EligibilityTestData.giveCredential(
            people[1].Id,
            new Map<String, Object>{ 'PW_Qualification_Name__c' => 'Food Handler', 'PW_Status__c' => 'Pending' }
        );
        PW_TestDataFactoryScreening.volunteerScreening()
            .withContact(people[3].Id)
            .withStatus('In Progress')
            .insertOne();
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();

        System.runAs(PW_EligibilityTestData.runner()) {
            List<PW_EligibilityResultDto> results = service()
                .checkEligibility(
                    new List<Id>{ people[0].Id, people[1].Id, people[2].Id, people[3].Id },
                    new List<Id>{ kitchenShift.Id }
                );
            Assert.isTrue(results[0].eligible, 'A matching card by name counts: ' + codes(results[0]));
            Assert.areEqual(
                new List<String>{ 'ExpiredWaiver', 'MissingTraining' },
                codes(results[1]),
                'Expired waiver, pending card'
            );
            Assert.areEqual(
                new List<String>{ 'BelowMinimumAge' },
                codes(results[2]),
                'A Minimum Age requirement counts'
            );
            Assert.isNotNull(results[2].reasons[0].requirementId, 'The age reason names its requirement');
            Assert.areEqual(
                new List<String>{ 'ScreeningIncomplete' },
                codes(results[3]),
                'An applicant mid-screening waits'
            );
        }
    }

    @IsTest
    static void aClosedShiftBlocks() {
        PW_Shift__c cancelled = PW_TestDataFactoryScheduling.shift().withStatus('Cancelled').insertOne();
        Contact ana = PW_EligibilityTestData.person(30);
        PW_EligibilityChecksService.checksOverride = PW_EligibilityTestData.builtInChecks();
        System.runAs(PW_EligibilityTestData.runner()) {
            PW_EligibilityResultDto closed = checkOne(ana.Id, cancelled.Id);
            Assert.areEqual(new List<String>{ 'ShiftClosed' }, codes(closed), 'A cancelled shift is closed');
            Assert.isFalse(closed.eligible, 'A closed shift blocks');
        }
    }

    @IsTest
    static void aDeletedShiftIsUnknown() {
        PW_Shift__c gone = PW_TestDataFactoryScheduling.shift().insertOne();
        Contact ana = PW_EligibilityTestData.person(30);
        Database.delete(gone.Id, AccessLevel.SYSTEM_MODE);
        System.runAs(PW_EligibilityTestData.runner()) {
            Assert.areEqual(
                'PW_Error_Elg_Unknown_Shift',
                refusal(new List<Id>{ ana.Id }, new List<Id>{ gone.Id }),
                'Refused as an unknown shift'
            );
        }
    }

    @IsTest
    static void aBrokenCustomCheckIsRefusedAndLogged() {
        PW_Shift__c open = PW_EligibilityTestData.shiftTomorrow(PW_EligibilityTestData.role(null).Id, 9, 5);
        List<Id> people = new List<Id>{ PW_EligibilityTestData.person(30).Id };
        List<Id> shifts = new List<Id>{ open.Id };
        List<PW_Eligibility_Check__mdt> checks = PW_EligibilityTestData.builtInChecks();
        PW_Eligibility_Check__mdt localRule = PW_EligibilityTestData.check(
            'Local_Rule',
            'PW_EligibilityChecksServiceTest.BrokenCheck',
            70
        );
        checks.add(localRule);
        PW_EligibilityChecksService.checksOverride = checks;

        System.runAs(PW_EligibilityTestData.runner()) {
            Test.startTest();
            Assert.areEqual('PW_Error_Elg_Rule_Failed', refusal(people, shifts), 'A broken check stops the call');
            localRule.PW_Check_Class__c = 'PW_NoSuchEligibilityCheck';
            Assert.areEqual(
                'PW_Error_Elg_Rule_Failed',
                refusal(people, shifts),
                'A missing check class is a broken rule too'
            );
            Test.stopTest();
        }
        Test.getEventBus().deliver();
        System.runAs(PW_EligibilityTestData.runner()) {
            List<PW_Error_Log__c> logs = [
                SELECT PW_Source__c
                FROM PW_Error_Log__c
                WITH SYSTEM_MODE
                ORDER BY CreatedDate, Id
                LIMIT 10
            ];
            Assert.isFalse(logs.isEmpty(), 'The failure is logged');
            Assert.isTrue(
                logs[0].PW_Source__c.contains('PW_EligibilityChecksServiceTest.BrokenCheck'),
                'The log names the check class'
            );
        }
    }

    @IsTest
    static void aCustomCheckAddsItsOwnReasonForItsWorkerType() {
        PW_Shift__c open = PW_EligibilityTestData.shiftTomorrow(PW_EligibilityTestData.role(null).Id, 9, 5);
        Contact ana = PW_EligibilityTestData.person(30);
        PW_Eligibility_Check__mdt staffOnly = PW_EligibilityTestData.check(
            'Staff_Rule',
            'PW_EligibilityChecksServiceTest.LocalRule',
            80
        );
        staffOnly.PW_Applies_To__c = 'Staff';
        PW_Eligibility_Check__mdt advisory = PW_EligibilityTestData.check(
            'Advisory_Rule',
            'PW_EligibilityChecksServiceTest.LocalRule',
            70
        );
        advisory.PW_Blocking__c = false;
        PW_EligibilityChecksService.checksOverride = new List<PW_Eligibility_Check__mdt>{ staffOnly, advisory };

        System.runAs(PW_EligibilityTestData.runner()) {
            PW_EligibilityResultDto result = checkOne(ana.Id, open.Id);
            Assert.areEqual(new List<String>{ 'CustomRule' }, codes(result), 'Only the check for volunteers ran');
            Assert.isTrue(result.eligible, 'A check that does not block leaves the person eligible');
        }
    }

    @IsTest
    static void refusesBadInput() {
        List<Id> people = new List<Id>{ PW_EligibilityTestData.person(30).Id };
        List<Id> shifts = new List<Id>{ PW_TestDataFactoryScheduling.shift().insertOne().Id };
        System.runAs(PW_EligibilityTestData.runner()) {
            Assert.areEqual('PW_Error_Validation', refusal(new List<Id>(), shifts), 'No people');
            Assert.areEqual('PW_Error_Validation', refusal(people, null), 'No shifts');
            Assert.areEqual('PW_Error_Validation', refusal(shifts, shifts), 'A shift Id where a person belongs');
            Assert.areEqual('PW_Error_Validation', refusal(people, new List<Id>{ null }), 'A blank Id');
            Assert.areEqual('PW_Error_Too_Many', refusal(fakeIds(Contact.SObjectType, 201), shifts), '201 people');
            Assert.areEqual('PW_Error_Too_Many', refusal(people, fakeIds(PW_Shift__c.SObjectType, 51)), '51 shifts');
            try {
                service().checkRoleClearance(people, fakeIds(PW_Role__c.SObjectType, 1));
                Assert.fail('An unknown role is refused');
            } catch (PW_Exception error) {
                Assert.areEqual(
                    PW_Exception.LABEL_VALIDATION,
                    error.getLabelKey(),
                    'An unknown role is a validation error'
                );
            }
        }
    }

    @IsTest
    static void usesTheOrgsEligibilityCheckRecords() {
        PW_Shift__c open = PW_EligibilityTestData.shiftTomorrow(PW_EligibilityTestData.role(null).Id, 9, 5);
        Contact ana = PW_EligibilityTestData.person(30);
        System.runAs(PW_EligibilityTestData.runner()) {
            PW_EligibilityResultDto result = checkOne(ana.Id, open.Id);
            Assert.isTrue(result.eligible, 'With nothing required, Ana may take the shift: ' + codes(result));
        }
    }

    /**
     * A check an organization might add that has stopped working.
     */
    public class BrokenCheck implements PW_IEligibilityCheck {
        /**
         * Always fails.
         * @param facts what the call loaded
         */
        public void apply(PW_EligibilityFacts facts) {
            throw new IllegalArgumentException('This rule is broken');
        }
    }

    /**
     * A check an organization might add that turns everyone down for its own reason.
     */
    public class LocalRule implements PW_IEligibilityCheck {
        /**
         * Turns every target in scope down.
         * @param facts what the call loaded
         */
        public void apply(PW_EligibilityFacts facts) {
            for (PW_EligibilityFacts.Target target : facts.targetsInScope()) {
                facts.refuse(target, 'CustomRule', null);
            }
        }
    }
}
