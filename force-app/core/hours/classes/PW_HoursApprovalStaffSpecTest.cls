/**
 * HRS-013: tests of the staff approval operations of HRS-003 (listHoursForApproval, decideHours, and the
 * Flow action PW_ApproveHoursAction), written apart from the code by a separate test writer from the
 * Approval part of score/contracts/hours.yaml, the HRS-003 scenarios in score/acceptance/hrs.feature, and
 * the HRS-003 test plan. Programs are private, so the coordinator makes the records the coordinator works
 * on. Recognition.evaluateAwards is another card's; a double records who is sent for an awards check.
 */
@IsTest(testFor='ApexClass:PW_HoursApprovalService, ApexClass:PW_HoursApprovalSelector')
private class PW_HoursApprovalStaffSpecTest {
    private static PW_IHoursApprovalService approval() {
        return PW_HoursServices.approval();
    }

    private static PW_HoursQueueFilterDto lastSevenDays(List<Id> programIds) {
        PW_DateRangeDto range = new PW_DateRangeDto();
        range.startDate = PW_HoursApprovalSpecData.today().addDays(-7);
        range.endDate = PW_HoursApprovalSpecData.today();
        PW_HoursQueueFilterDto filter = new PW_HoursQueueFilterDto();
        filter.range = range;
        filter.programIds = programIds;
        filter.flaggedOnly = false;
        return filter;
    }

    private static Map<Id, PW_HoursApprovalItemDto> byContact(List<PW_HoursApprovalItemDto> items) {
        Map<Id, PW_HoursApprovalItemDto> found = new Map<Id, PW_HoursApprovalItemDto>();
        for (PW_HoursApprovalItemDto item : items) {
            found.put(item.contactId, item);
        }
        return found;
    }

    @IsTest
    static void hoursWaitingForApprovalAreListedWithLinesThatLookWrongFlagged() {
        System.runAs(PW_HoursApprovalSpecData.coordinator()) {
            PW_Program__c pantry = PW_HoursApprovalSpecData.program('Food Pantry', 'Org Default');
            PW_Shift__c foodSort = PW_HoursApprovalSpecData.shift(pantry.Id, 2, null);
            Contact ana = PW_HoursApprovalSpecData.person('Ana', 'Ruiz');
            Contact ben = PW_HoursApprovalSpecData.person('Ben', 'Cole');
            Contact dee = PW_HoursApprovalSpecData.person('Dee', 'Shah');
            Contact eli = PW_HoursApprovalSpecData.person('Eli', 'Stone');
            PW_HoursApprovalSpecData.worked(foodSort, ana.Id, 3.00);
            PW_HoursApprovalSpecData.worked(foodSort, ben.Id, 9.00);
            PW_HoursApprovalSpecData.entry(dee.Id, 2.00, 'Pending').put('PW_Program__c', pantry.Id).insertOne();
            PW_HoursApprovalSpecData.entry(eli.Id, 2.00, 'Approved').put('PW_Program__c', pantry.Id).insertOne();
            Test.startTest();
            List<PW_HoursApprovalItemDto> items = approval()
                .listHoursForApproval(lastSevenDays(new List<Id>{ pantry.Id }));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Map<Id, PW_HoursApprovalItemDto> found = byContact(items);
            Assert.areEqual(3, items.size(), 'Ana, Ben, and Dee');
            Assert.isFalse(found.containsKey(eli.Id), 'Eli\'s approved entry is not listed');
            PW_HoursApprovalItemDto anaItem = found.get(ana.Id);
            Assert.areEqual('Shift', anaItem.source, 'Ana\'s line is from a shift');
            Assert.areEqual(3.00, anaItem.hours, 'Ana has 3.00 hours');
            Assert.areEqual(3.00, anaItem.expectedHours, 'The shift is 3.00 hours');
            Assert.isFalse(anaItem.flagged, 'Ana\'s line looks right');
            PW_HoursApprovalItemDto benItem = found.get(ben.Id);
            Assert.areEqual(9.00, benItem.hours, 'Ben has 9.00 hours');
            Assert.areEqual(3.00, benItem.expectedHours, 'The shift is 3.00 hours');
            Assert.isTrue(benItem.flagged, 'Ben\'s line is longer than the shift');
            Assert.areEqual('PW_Hrs_Flag_Longer_Than_Shift', benItem.flagReason, 'Flagged as longer than the shift');
            PW_HoursApprovalItemDto deeItem = found.get(dee.Id);
            Assert.areEqual('TimeEntry', deeItem.source, 'Dee\'s line is logged hours');
            Assert.isNull(deeItem.expectedHours, 'Logged hours have no expected hours');
            for (PW_HoursApprovalItemDto item : items) {
                Assert.areEqual(pantry.Id, item.programId, 'Each line names its program');
                Assert.areEqual('Food Pantry', item.programName, 'Each line names its program');
            }
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries, took ' + queries);
            Assert.areEqual(0, statements, 'No DML');
        }
    }

    @IsTest
    static void anEndDateBeforeTheStartDateIsRefused() {
        String refused;
        System.runAs(PW_HoursApprovalSpecData.coordinator()) {
            PW_HoursQueueFilterDto filter = lastSevenDays(null);
            Date startDate = filter.range.startDate;
            filter.range.startDate = filter.range.endDate;
            filter.range.endDate = startDate;
            try {
                approval().listHoursForApproval(filter);
            } catch (PW_Exception e) {
                refused = e.getLabelKey();
            }
        }
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, refused, 'From today to 7 days ago is refused');
    }

    @IsTest
    static void aUserWithNoPortwoodAccessSeesNoHoursAndChangesNothing() {
        PW_HoursApprovalSpecData.pendingEntries(5);
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            try {
                List<PW_HoursApprovalItemDto> items = approval().listHoursForApproval(lastSevenDays(null));
                Assert.areEqual(0, items.size(), 'Nothing is listed for a user with no Portwood access');
            } catch (PW_Exception e) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, e.getLabelKey(), 'Refused as not authorized');
            }
        }
        Assert.areEqual(5, [SELECT COUNT() FROM PW_Time_Entry__c WHERE PW_Status__c = 'Pending'], 'No change');
    }

    @IsTest
    static void theApprovalListStaysWithinBudgetWith200WaitingLines() {
        System.runAs(PW_HoursApprovalSpecData.coordinator()) {
            PW_Shift__c blitz = PW_HoursApprovalSpecData.shift(
                PW_HoursApprovalSpecData.program('Food Pantry', 'Org Default').Id,
                2,
                null
            );
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Contact person : PW_TestDataFactory.createContacts(100)) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => blitz.Id,
                        PW_Assignment__c.PW_Contact__c => person.Id,
                        PW_Assignment__c.PW_Status__c => 'Completed',
                        PW_Assignment__c.PW_Hours__c => 3,
                        PW_Assignment__c.PW_Hours_Status__c => 'Pending'
                    }
                );
            }
            PW_TestDataFactoryScheduling.assignment().insertRows(rows);
            PW_HoursApprovalSpecData.pendingEntries(100);
            Test.startTest();
            List<PW_HoursApprovalItemDto> items = approval().listHoursForApproval(lastSevenDays(null));
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();
            Assert.areEqual(200, items.size(), 'All 200 waiting lines');
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries, took ' + queries);
            Assert.isTrue(cpu <= 1500, 'Within 1500 ms of CPU, took ' + cpu);
        }
    }

    // Ana has 9.00 approved hours already, so approving 3.00 more reaches the 10 Hours milestone.
    private static Contact anaWithNineHours() {
        Contact ana = PW_TestDataFactory.contact()
            .put('FirstName', 'Ana')
            .put('LastName', 'Ruiz')
            .put('PW_Lifetime_Hours__c', 9.00)
            .insertOne();
        PW_HoursApprovalSpecData.logged(ana.Id, 9.00, 'Approved');
        PW_TestDataFactoryRecognition.milestone()
            .put('Name', '10 Hours')
            .put('PW_Milestone_Type__c', 'Hours')
            .put('PW_Threshold__c', 10)
            .insertOne();
        return ana;
    }

    @IsTest
    static void approvingAndRejectingHoursUpdatesTotalsAndChecksForAwards() {
        User coordinator = PW_HoursApprovalSpecData.coordinator();
        Id anaLine;
        Id benLine;
        Id anaId;
        PW_HoursApprovalSpecData.AwardsDouble awards = PW_HoursApprovalSpecData.recordAwards();
        Datetime before = Datetime.now().addSeconds(-1);
        System.runAs(coordinator) {
            PW_Shift__c foodSort = PW_HoursApprovalSpecData.shift(
                PW_HoursApprovalSpecData.program('Food Pantry', 'Org Default').Id,
                2,
                null
            );
            anaId = anaWithNineHours().Id;
            anaLine = PW_HoursApprovalSpecData.worked(foodSort, anaId, 3.00).Id;
            benLine = PW_HoursApprovalSpecData.logged(
                    PW_HoursApprovalSpecData.person('Ben', 'Cole').Id,
                    6.00,
                    'Pending'
                )
                .Id;
            Test.startTest();
            List<PW_RecordResultDto> approved = approval()
                .decideHours(PW_HoursApprovalSpecData.decision(new List<Id>{ anaLine }, 'Approved', null));
            Integer approveQueries = Limits.getQueries();
            Integer approveStatements = Limits.getDmlStatements();
            List<PW_RecordResultDto> rejected = approval()
                .decideHours(
                    PW_HoursApprovalSpecData.decision(new List<Id>{ benLine }, 'Rejected', 'Not a Portwood shift')
                );
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.isTrue(approved[0].success && rejected[0].success, 'Both lines are decided');
            Assert.isTrue(approveQueries <= 10, 'Approving within 10 SOQL queries, took ' + approveQueries);
            Assert.isTrue(approveStatements <= 4, 'Approving within 4 DML statements, took ' + approveStatements);
            Assert.isTrue(queries - approveQueries <= 10, 'Rejecting within 10 SOQL queries');
            Assert.isTrue(statements - approveStatements <= 4, 'Rejecting within 4 DML statements');
        }
        PW_Assignment__c anaNow = PW_HoursApprovalSpecData.reread(anaLine);
        Assert.areEqual('Approved', anaNow.PW_Hours_Status__c, 'Ana\'s hours are Approved');
        Assert.areEqual(coordinator.Id, anaNow.PW_Hours_Approved_By__c, 'Approved by the coordinator');
        Assert.isTrue(anaNow.PW_Hours_Approved_On__c >= before, 'Approved on today');
        PW_Time_Entry__c benNow = [
            SELECT PW_Status__c, PW_Rejection_Reason__c
            FROM PW_Time_Entry__c
            WHERE Id = :benLine
        ];
        Assert.areEqual('Rejected', benNow.PW_Status__c, 'Ben\'s entry is Rejected');
        Assert.areEqual('Not a Portwood shift', benNow.PW_Rejection_Reason__c, 'Why Not Approved is saved');
        Assert.areEqual(
            12.00,
            [SELECT PW_Lifetime_Hours__c FROM Contact WHERE Id = :anaId].PW_Lifetime_Hours__c,
            'Ana'
        );
        Assert.isTrue(awards.checked.contains(anaId), 'Ana is checked for new awards');
    }

    @IsTest
    static void theFlowActionGivesTheSameResult() {
        Id anaLine;
        Id benLine;
        Id anaId;
        List<PW_ApproveHoursAction.Result> results;
        PW_HoursApprovalSpecData.AwardsDouble awards = PW_HoursApprovalSpecData.recordAwards();
        System.runAs(PW_HoursApprovalSpecData.coordinator()) {
            PW_Shift__c foodSort = PW_HoursApprovalSpecData.shift(
                PW_HoursApprovalSpecData.program('Food Pantry', 'Org Default').Id,
                2,
                null
            );
            anaId = anaWithNineHours().Id;
            anaLine = PW_HoursApprovalSpecData.worked(foodSort, anaId, 3.00).Id;
            benLine = PW_HoursApprovalSpecData.logged(
                    PW_HoursApprovalSpecData.person('Ben', 'Cole').Id,
                    6.00,
                    'Pending'
                )
                .Id;
            PW_ApproveHoursAction.Request approve = new PW_ApproveHoursAction.Request();
            approve.recordIds = new List<Id>{ anaLine };
            approve.outcome = 'Approved';
            PW_ApproveHoursAction.Request reject = new PW_ApproveHoursAction.Request();
            reject.recordIds = new List<Id>{ benLine };
            reject.outcome = 'Rejected';
            reject.note = 'Not a Portwood shift';
            results = PW_ApproveHoursAction.decide(new List<PW_ApproveHoursAction.Request>{ approve, reject });
        }
        Assert.areEqual(2, results.size(), 'One result per request');
        Assert.isTrue(results[0].allSucceeded && results[1].allSucceeded, 'Both lines are decided');
        Assert.areEqual('Approved', PW_HoursApprovalSpecData.reread(anaLine).PW_Hours_Status__c, 'Ana Approved');
        PW_Time_Entry__c benNow = [
            SELECT PW_Status__c, PW_Rejection_Reason__c
            FROM PW_Time_Entry__c
            WHERE Id = :benLine
        ];
        Assert.areEqual('Rejected', benNow.PW_Status__c, 'Ben\'s entry is Rejected');
        Assert.areEqual('Not a Portwood shift', benNow.PW_Rejection_Reason__c, 'Why Not Approved is saved');
        Assert.areEqual(
            12.00,
            [SELECT PW_Lifetime_Hours__c FROM Contact WHERE Id = :anaId].PW_Lifetime_Hours__c,
            'Ana'
        );
        Assert.isTrue(awards.checked.contains(anaId), 'Ana is checked for new awards');
    }

    @IsTest
    static void hoursAlreadyDecidedAreRefusedForThatLine() {
        Id anaEntry;
        List<PW_RecordResultDto> results;
        PW_HoursApprovalSpecData.recordAwards();
        System.runAs(PW_HoursApprovalSpecData.coordinator()) {
            anaEntry = PW_HoursApprovalSpecData.logged(
                    PW_HoursApprovalSpecData.person('Ana', 'Ruiz').Id,
                    3.00,
                    'Approved'
                )
                .Id;
            results = approval()
                .decideHours(
                    PW_HoursApprovalSpecData.decision(new List<Id>{ anaEntry }, 'Rejected', 'Not a Portwood shift')
                );
        }
        Assert.isFalse(results[0].success, 'The line is not decided again');
        Assert.areEqual('PW_Error_Hrs_Already_Decided', results[0].errorKey, 'Already approved or rejected');
        Assert.areEqual(
            'Approved',
            [SELECT PW_Status__c FROM PW_Time_Entry__c WHERE Id = :anaEntry].PW_Status__c,
            'Kept'
        );
    }

    @IsTest
    static void rejectingWithoutAReasonIsRefused() {
        Id benEntry;
        String refused;
        PW_HoursApprovalSpecData.recordAwards();
        System.runAs(PW_HoursApprovalSpecData.coordinator()) {
            benEntry = PW_HoursApprovalSpecData.logged(
                    PW_HoursApprovalSpecData.person('Ben', 'Cole').Id,
                    6.00,
                    'Pending'
                )
                .Id;
            try {
                approval().decideHours(PW_HoursApprovalSpecData.decision(new List<Id>{ benEntry }, 'Rejected', null));
            } catch (PW_Exception e) {
                refused = e.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Hrs_Reason_Needed', refused, 'A rejection needs a note');
        Assert.areEqual(
            'Pending',
            [SELECT PW_Status__c FROM PW_Time_Entry__c WHERE Id = :benEntry].PW_Status__c,
            'Kept'
        );
    }

    private static List<Id> idsOf(List<PW_Time_Entry__c> entries) {
        return new List<Id>(new Map<Id, PW_Time_Entry__c>(entries).keySet());
    }

    @IsTest
    static void decidingMoreThan200LinesAtOnceIsRefused() {
        String refused;
        PW_HoursApprovalSpecData.recordAwards();
        System.runAs(PW_HoursApprovalSpecData.coordinator()) {
            List<Id> lines = idsOf(PW_HoursApprovalSpecData.pendingEntries(201));
            try {
                approval().decideHours(PW_HoursApprovalSpecData.decision(lines, 'Approved', null));
            } catch (PW_Exception e) {
                refused = e.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Too_Many', refused, '201 lines are refused');
        Assert.areEqual(
            201,
            [SELECT COUNT() FROM PW_Time_Entry__c WHERE PW_Status__c = 'Pending'],
            'All still Pending'
        );
    }

    @IsTest
    static void aCoordinatorApproves200LinesInOneDecisionWithinBudget() {
        PW_HoursApprovalSpecData.recordAwards();
        System.runAs(PW_HoursApprovalSpecData.coordinator()) {
            List<Id> lines = idsOf(PW_HoursApprovalSpecData.pendingEntries(200));
            Test.startTest();
            approval().decideHours(PW_HoursApprovalSpecData.decision(lines, 'Approved', null));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();
            Assert.isTrue(queries <= 10, 'Within 10 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 4, 'Within 4 DML statements, took ' + statements);
            Assert.isTrue(cpu <= 4000, 'Within 4000 ms of CPU, took ' + cpu);
        }
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Time_Entry__c WHERE PW_Status__c = 'Approved'],
            'All 200 Approved'
        );
    }
}
