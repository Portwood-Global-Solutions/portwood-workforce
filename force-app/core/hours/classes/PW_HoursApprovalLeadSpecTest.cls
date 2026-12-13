/**
 * HRS-013: tests of the shift lead approval operations of HRS-003 (listLedHoursForApproval and
 * decideLedHours), called on the service with a resolved lead identity, written apart from the code by a
 * separate test writer from the Approval part of score/contracts/hours.yaml, the HRS-003 scenarios in
 * score/acceptance/hrs.feature, and the HRS-003 test plan. Custom metadata cannot change in a test, so
 * leads are let approve by the program's Who Approves Hours, which wins over Portwood Settings. The
 * session checks in front of these calls are in PW_HoursApprovalGuestSpecTest.
 */
@IsTest(testFor='ApexClass:PW_HoursApprovalService, ApexClass:PW_HoursApprovalSystem')
private class PW_HoursApprovalLeadSpecTest {
    private static PW_IHoursApprovalService approval() {
        return PW_HoursServices.approval();
    }

    private static PW_Identity lead(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_LEAD, null);
    }

    // The test runner stands in for the site guest user the portal calls run as.
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static String listRefusal(Id leadId, Id shiftId) {
        try {
            approval().listLedHoursForApproval(lead(leadId), shiftId);
        } catch (PW_Exception e) {
            return e.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void aLeadListsHoursWaitingOnTheirShiftWithinBudget() {
        System.runAs(runner()) {
            Contact lee = PW_HoursApprovalSpecData.person('Lee', 'Grant');
            PW_Program__c pantry = PW_HoursApprovalSpecData.program('Food Pantry', 'Shift Lead');
            PW_Shift__c foodSort = PW_HoursApprovalSpecData.shift(pantry.Id, 1, lee.Id);
            Id ana = PW_HoursApprovalSpecData.worked(foodSort, PW_HoursApprovalSpecData.person('Ana', 'Ruiz').Id, 3.00)
                .Id;
            Id ben = PW_HoursApprovalSpecData.worked(foodSort, PW_HoursApprovalSpecData.person('Ben', 'Cole').Id, 3.00)
                .Id;
            Test.startTest();
            List<PW_HoursApprovalItemDto> items = approval().listLedHoursForApproval(lead(lee.Id), foodSort.Id);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(2, items.size(), 'Ana and Ben');
            Set<Id> lines = new Set<Id>();
            for (PW_HoursApprovalItemDto item : items) {
                lines.add(item.recordId);
                Assert.areEqual('Shift', item.source, 'Each line is from the shift');
            }
            Assert.isTrue(lines.containsAll(new List<Id>{ ana, ben }), 'Ana\'s and Ben\'s lines');
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries, took ' + queries);
            Assert.areEqual(0, statements, 'No DML');
        }
    }

    @IsTest
    static void aLeadCannotListHoursOnAShiftTheyDoNotLead() {
        System.runAs(runner()) {
            Contact lee = PW_HoursApprovalSpecData.person('Lee', 'Grant');
            PW_Shift__c pantry = PW_HoursApprovalSpecData.shift(
                PW_HoursApprovalSpecData.program('Food Pantry', 'Shift Lead').Id,
                1,
                PW_HoursApprovalSpecData.person('Kim', 'Oduya').Id
            );
            Assert.areEqual('PW_Error_Hrs_Not_Your_Shift', listRefusal(lee.Id, pantry.Id), 'Kim leads it');
        }
    }

    @IsTest
    static void theProgramsWhoApprovesHoursWinsOverPortwoodSettings() {
        String orgMode = [
            SELECT PW_Hours_Approval_Mode__c
            FROM PW_Settings__mdt
            WHERE DeveloperName = 'Default'
            LIMIT 1
        ]
        .PW_Hours_Approval_Mode__c;
        System.runAs(runner()) {
            Contact lee = PW_HoursApprovalSpecData.person('Lee', 'Grant');
            Contact ana = PW_HoursApprovalSpecData.person('Ana', 'Ruiz');
            PW_Shift__c coordinators = PW_HoursApprovalSpecData.shift(
                PW_HoursApprovalSpecData.program('Food Pantry', 'Coordinator').Id,
                1,
                lee.Id
            );
            PW_HoursApprovalSpecData.worked(coordinators, ana.Id, 3.00);
            PW_Shift__c orgDefault = PW_HoursApprovalSpecData.shift(
                PW_HoursApprovalSpecData.program('Youth Mentoring', 'Org Default').Id,
                1,
                lee.Id
            );
            PW_HoursApprovalSpecData.worked(orgDefault, ana.Id, 3.00);
            Assert.areEqual('PW_Error_Feature_Off', listRefusal(lee.Id, coordinators.Id), 'Coordinators approve');
            Assert.areEqual(
                orgMode == 'Shift Lead' ? null : 'PW_Error_Feature_Off',
                listRefusal(lee.Id, orgDefault.Id),
                'Org Default follows Portwood Settings, which say ' + orgMode
            );
        }
    }

    @IsTest
    static void aLeadApprovesWithAdjustedHoursAndRejectsWithANoteWithinBudget() {
        PW_HoursApprovalSpecData.recordAwards();
        System.runAs(runner()) {
            Contact lee = PW_HoursApprovalSpecData.person('Lee', 'Grant');
            PW_Shift__c foodSort = PW_HoursApprovalSpecData.shift(
                PW_HoursApprovalSpecData.program('Food Pantry', 'Shift Lead').Id,
                1,
                lee.Id
            );
            Id ana = PW_HoursApprovalSpecData.worked(foodSort, PW_HoursApprovalSpecData.person('Ana', 'Ruiz').Id, 3.00)
                .Id;
            Id ben = PW_HoursApprovalSpecData.worked(foodSort, PW_HoursApprovalSpecData.person('Ben', 'Cole').Id, 3.00)
                .Id;
            PW_HoursDecisionDto adjusted = PW_HoursApprovalSpecData.decision(new List<Id>{ ana }, 'Approved', null);
            adjusted.adjustedHours = 2.50;
            Test.startTest();
            List<PW_RecordResultDto> approved = approval().decideLedHours(lead(lee.Id), adjusted);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            List<PW_RecordResultDto> rejected = approval()
                .decideLedHours(
                    lead(lee.Id),
                    PW_HoursApprovalSpecData.decision(new List<Id>{ ben }, 'Rejected', 'Left after 10 minutes')
                );
            Test.stopTest();
            Assert.isTrue(approved[0].success && rejected[0].success, 'Both lines are decided');
            PW_Assignment__c anaNow = PW_HoursApprovalSpecData.reread(ana);
            Assert.areEqual(2.50, anaNow.PW_Hours__c, 'Ana\'s hours are adjusted to 2.50');
            Assert.areEqual('Approved', anaNow.PW_Hours_Status__c, 'Ana\'s hours are Approved');
            PW_Assignment__c benNow = PW_HoursApprovalSpecData.reread(ben);
            Assert.areEqual('Rejected', benNow.PW_Hours_Status__c, 'Ben\'s hours are Rejected');
            Assert.areEqual('Left after 10 minutes', benNow.PW_Hours_Rejection_Reason__c, 'Why Not Approved');
            Assert.isTrue(queries <= 10, 'Within 10 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 3, 'Within 3 DML statements, took ' + statements);
        }
    }

    @IsTest
    static void aLeadCannotDecideHoursOnAShiftTheyDoNotLead() {
        Id ana;
        String refused;
        PW_HoursApprovalSpecData.recordAwards();
        System.runAs(runner()) {
            Contact lee = PW_HoursApprovalSpecData.person('Lee', 'Grant');
            PW_Shift__c pantry = PW_HoursApprovalSpecData.shift(
                PW_HoursApprovalSpecData.program('Food Pantry', 'Shift Lead').Id,
                1,
                PW_HoursApprovalSpecData.person('Kim', 'Oduya').Id
            );
            ana = PW_HoursApprovalSpecData.worked(pantry, PW_HoursApprovalSpecData.person('Ana', 'Ruiz').Id, 3.00).Id;
            try {
                approval()
                    .decideLedHours(
                        lead(lee.Id),
                        PW_HoursApprovalSpecData.decision(new List<Id>{ ana }, 'Approved', null)
                    );
            } catch (PW_Exception e) {
                refused = e.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Hrs_Not_Your_Shift', refused, 'Lee cannot decide Kim\'s shift');
        Assert.areEqual('Pending', PW_HoursApprovalSpecData.reread(ana).PW_Hours_Status__c, 'Still Pending');
    }
}
