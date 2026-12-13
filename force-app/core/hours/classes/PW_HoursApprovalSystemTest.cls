/**
 * Tests the shift lead operations of the Approval part of the Hours service, which read and write
 * through PW_HoursApprovalSystem, against the HRS-003 scenarios in score/acceptance/hrs.feature.
 * They run as a user with no Portwood access, as the site guest user does. Who Approves Hours in
 * Portwood Settings is set through the test override. Every record comes from PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_HoursApprovalSystem, ApexClass:PW_HoursApprovalService')
private class PW_HoursApprovalSystemTest {
    private static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactory.contact().put('FirstName', 'Test').put('LastName', lastName).insertOne();
    }

    private static PW_Shift__c ledBy(Id leadId, Id programId) {
        PW_Shift__c shift = PW_HoursApprovalServiceTest.shiftOn(Date.today().addDays(-1), programId);
        Database.update(new PW_Shift__c(Id = shift.Id, PW_Lead_Contact__c = leadId), true, AccessLevel.SYSTEM_MODE);
        return shift;
    }

    private static PW_Identity lead(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_LEAD, null);
    }

    private static String refusalOf(PW_Identity identity, Id shiftId) {
        try {
            PW_HoursServices.approval().listLedHoursForApproval(identity, shiftId);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static String refusalOf(PW_Identity identity, PW_HoursDecisionDto decision) {
        try {
            PW_HoursServices.approval().decideLedHours(identity, decision);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_HoursDecisionDto approve(List<Id> recordIds) {
        PW_HoursDecisionDto decision = new PW_HoursDecisionDto();
        decision.recordIds = recordIds;
        decision.outcome = 'Approved';
        return decision;
    }

    private static String statusOf(Id assignmentId) {
        return [SELECT PW_Hours_Status__c FROM PW_Assignment__c WHERE Id = :assignmentId WITH SYSTEM_MODE]
        .PW_Hours_Status__c;
    }

    @IsTest
    static void hoursWaitingOnAShiftTheLeadLeads() {
        System.runAs(guestLike()) {
            PW_HoursApprovalItems.orgModeOverride = 'Shift Lead';
            Contact lee = person('Grant');
            PW_Shift__c foodSort = ledBy(lee.Id, null);
            PW_HoursApprovalServiceTest.pendingHours(
                foodSort.Id,
                new List<Contact>{ person('Ruiz'), person('Cole') },
                3
            );
            PW_IHoursApprovalService approval = PW_HoursServices.approval();

            Test.startTest();
            List<PW_HoursApprovalItemDto> items = approval.listLedHoursForApproval(lead(lee.Id), foodSort.Id);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(2, items.size(), 'Ana and Ben');
            Assert.areEqual('Shift', items[0].source, 'Shift hours');
            Assert.areEqual('Shift', items[1].source, 'Shift hours');
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries: ' + queries);
            Assert.areEqual(0, statements, 'No DML');
        }
    }

    @IsTest
    static void leadHoursAreRefusedOffTheirShiftOrWhenLeadsDoNotApprove() {
        System.runAs(guestLike()) {
            Contact lee = person('Grant');
            PW_Program__c coordinatorApproves = PW_TestDataFactoryPrograms.program()
                .put('PW_Hours_Approval_Mode__c', 'Coordinator')
                .insertOne();
            PW_Program__c orgDefault = PW_TestDataFactoryPrograms.program()
                .put('PW_Hours_Approval_Mode__c', 'Org Default')
                .insertOne();
            PW_Shift__c sunday = ledBy(person('Oduya').Id, null);
            PW_Shift__c pantry = ledBy(lee.Id, coordinatorApproves.Id);
            PW_Shift__c followsOrg = ledBy(lee.Id, orgDefault.Id);

            PW_HoursApprovalItems.orgModeOverride = 'Coordinator';
            String orgOff = refusalOf(lead(lee.Id), followsOrg.Id);
            PW_HoursApprovalItems.orgModeOverride = 'Shift Lead';

            Assert.areEqual(
                'PW_Error_Hrs_Not_Your_Shift',
                refusalOf(lead(lee.Id), sunday.Id),
                'Kim\'s shift is refused'
            );
            Assert.areEqual(
                'PW_Error_Feature_Off',
                orgOff,
                'Leads do not approve when the org has coordinators approve'
            );
            Assert.areEqual(
                'PW_Error_Feature_Off',
                refusalOf(lead(lee.Id), pantry.Id),
                'The program wins over the org'
            );
            Assert.isNull(refusalOf(lead(lee.Id), followsOrg.Id), 'Org Default follows Portwood Settings');
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(lead(lee.Id), lee.Id),
                'An Id that is not a shift is refused'
            );
        }
    }

    @IsTest
    static void aLeadApprovesAndRejectsHoursOnTheirShift() {
        System.runAs(guestLike()) {
            PW_HoursApprovalItems.orgModeOverride = 'Shift Lead';
            Contact lee = person('Grant');
            PW_Shift__c foodSort = ledBy(lee.Id, null);
            List<PW_Assignment__c> hours = PW_HoursApprovalServiceTest.pendingHours(
                foodSort.Id,
                new List<Contact>{ person('Ruiz'), person('Cole') },
                3
            );
            PW_HoursApprovalServiceTest.Followups recorder = PW_HoursApprovalServiceTest.followups();
            PW_HoursDecisionDto adjusted = approve(new List<Id>{ hours[0].Id });
            adjusted.adjustedHours = 2.5;
            PW_HoursDecisionDto rejected = approve(new List<Id>{ hours[1].Id });
            rejected.outcome = 'Rejected';
            rejected.note = 'Left after 10 minutes';
            PW_IHoursApprovalService approval = PW_HoursServices.approval();

            Test.startTest();
            List<PW_RecordResultDto> first = approval.decideLedHours(lead(lee.Id), adjusted);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            List<PW_RecordResultDto> second = approval.decideLedHours(lead(lee.Id), rejected);
            Test.stopTest();

            PW_Assignment__c ana = [
                SELECT PW_Hours__c, PW_Hours_Status__c
                FROM PW_Assignment__c
                WHERE Id = :hours[0].Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(2.5, ana.PW_Hours__c, 'Ana\'s hours are adjusted to 2.50');
            Assert.areEqual('Approved', ana.PW_Hours_Status__c, 'Ana\'s hours are approved');
            Assert.areEqual('Rejected', statusOf(hours[1].Id), 'Ben\'s hours are rejected');
            Assert.isTrue(first[0].success && second[0].success, 'Both results succeed');
            Assert.areEqual(2, recorder.recalculated.size(), 'Both people\'s totals are brought up to date');
            Assert.isTrue(queries <= 10, 'Within 10 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 3, 'Within 3 DML statements: ' + statements);
        }
    }

    @IsTest
    static void aLeadCannotDecideHoursOffTheirShift() {
        System.runAs(guestLike()) {
            PW_HoursApprovalItems.orgModeOverride = 'Shift Lead';
            Contact lee = person('Grant');
            PW_Shift__c sunday = ledBy(person('Oduya').Id, null);
            PW_Assignment__c ana = PW_HoursApprovalServiceTest.pendingHours(
                sunday.Id,
                new List<Contact>{ person('Ruiz') },
                3
            )[0];
            PW_Time_Entry__c entry = PW_TestDataFactoryScheduling.timeEntry().insertOne();

            Assert.areEqual(
                'PW_Error_Hrs_Not_Your_Shift',
                refusalOf(lead(lee.Id), approve(new List<Id>{ ana.Id })),
                'Kim\'s shift is refused'
            );
            Assert.areEqual(
                'PW_Error_Hrs_Not_Your_Shift',
                refusalOf(lead(lee.Id), approve(new List<Id>{ entry.Id })),
                'A Time Entry is on no shift'
            );
            Assert.areEqual('Pending', statusOf(ana.Id), 'Ana\'s hours stay pending');
        }
    }

    @IsTest
    static void hoursApprovalRefusesASessionWithoutTheLeadScope() {
        System.runAs(guestLike()) {
            PW_HoursApprovalItems.orgModeOverride = 'Shift Lead';
            Contact lee = person('Grant');
            Contact ana = person('Ruiz');
            PW_Shift__c foodSort = ledBy(lee.Id, null);
            PW_Assignment__c hours = PW_HoursApprovalServiceTest.pendingHours(
                foodSort.Id,
                new List<Contact>{ ana },
                3
            )[0];
            PW_Identity self = new PW_Identity(ana.Id, PW_Identity.MODE_MAGIC_LINK, null);

            List<String> refusals = new List<String>{
                refusalOf((PW_Identity) null, foodSort.Id),
                refusalOf(self, foodSort.Id),
                refusalOf((PW_Identity) null, approve(new List<Id>{ hours.Id })),
                refusalOf(self, approve(new List<Id>{ hours.Id }))
            };

            Assert.areEqual(
                new List<String>{
                    'PW_Error_Not_Authorized',
                    'PW_Error_Not_Authorized',
                    'PW_Error_Not_Authorized',
                    'PW_Error_Not_Authorized'
                },
                refusals,
                'Every call is refused'
            );
            Assert.areEqual('Pending', statusOf(hours.Id), 'Ana\'s hours stay pending');
        }
    }
}
