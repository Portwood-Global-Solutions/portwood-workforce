/**
 * Tests the staff operations of the Approval part of the Hours service against the HRS-003
 * scenarios in score/acceptance/hrs.feature. Hours.recalculateTotals and
 * Recognition.evaluateAwards are replaced by a recording recorder, which the other Approval test
 * classes share. Every record comes from PW_TestDataFactory.
 */
@IsTest(
    testFor='ApexClass:PW_HoursApprovalService, ApexClass:PW_HoursApprovalDecisions, ApexClass:PW_HoursApprovalItems'
)
public class PW_HoursApprovalServiceTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    /**
     * Puts a recording recorder in place of the Hours entry and Recognition awards services.
     * @return the recorder
     */
    public static Followups followups() {
        Followups recorder = new Followups();
        PW_ServiceRegistry.setOverride('PW_HoursEntryService', recorder);
        PW_ServiceRegistry.setOverride('PW_RecognitionAwardsService', recorder);
        return recorder;
    }

    /**
     * Makes a shift on a day from 9:00 to 12:00.
     * @param day the day
     * @param programId the program of the shift's role, or null
     * @return the shift
     */
    public static PW_Shift__c shiftOn(Date day, Id programId) {
        PW_TestDataFactoryPrograms.RoleBuilder role = PW_TestDataFactoryPrograms.role();
        if (programId != null) {
            role.withProgram(programId);
        }
        return PW_TestDataFactoryScheduling.shift()
            .withRole(role.insertOne().Id)
            .withCapacity(500)
            .withStart(Datetime.newInstance(day, Time.newInstance(9, 0, 0, 0)))
            .withEnd(Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0)))
            .insertOne();
    }

    /**
     * Books people on a shift as Completed with hours waiting for approval.
     * @param shiftId the shift
     * @param people the people
     * @param hours the hours of each
     * @return the Assignments
     */
    public static List<PW_Assignment__c> pendingHours(Id shiftId, List<Contact> people, Decimal hours) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shiftId,
                    PW_Assignment__c.PW_Contact__c => person.Id,
                    PW_Assignment__c.PW_Status__c => 'Completed',
                    PW_Assignment__c.PW_Hours__c => hours,
                    PW_Assignment__c.PW_Hours_Status__c => 'Pending'
                }
            );
        }
        return PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactory.contact().put('FirstName', 'Test').put('LastName', lastName).insertOne();
    }

    private static PW_Time_Entry__c entryFor(Id contactId, Decimal hours, String status) {
        return PW_TestDataFactoryScheduling.timeEntry()
            .withContact(contactId)
            .withHours(hours)
            .withStatus(status)
            .put('PW_Date__c', Date.today().addDays(-1))
            .insertOne();
    }

    private static PW_HoursDecisionDto decisionOf(List<Id> recordIds, String outcome, String note) {
        PW_HoursDecisionDto decision = new PW_HoursDecisionDto();
        decision.recordIds = recordIds;
        decision.outcome = outcome;
        decision.note = note;
        return decision;
    }

    private static String refusalOf(PW_HoursDecisionDto decision) {
        try {
            PW_HoursServices.approval().decideHours(decision);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_HoursQueueFilterDto lastDays(Integer days) {
        PW_HoursQueueFilterDto filter = new PW_HoursQueueFilterDto();
        filter.range = new PW_DateRangeDto();
        filter.range.startDate = Date.today().addDays(-days);
        filter.range.endDate = Date.today();
        return filter;
    }

    @IsTest
    static void hoursWaitingForStaffApprovalWithWrongLinesFlagged() {
        System.runAs(coordinator()) {
            PW_Program__c pantry = PW_TestDataFactoryPrograms.program().put('Name', 'Food Pantry').insertOne();
            PW_Shift__c foodSort = shiftOn(Date.today().addDays(-2), pantry.Id);
            Contact ana = person('Ruiz');
            Contact ben = person('Cole');
            pendingHours(foodSort.Id, new List<Contact>{ ana }, 3);
            pendingHours(foodSort.Id, new List<Contact>{ ben }, 9);
            PW_Time_Entry__c dee = entryFor(person('Shah').Id, 2, 'Pending');
            PW_Time_Entry__c eli = entryFor(person('Stone').Id, 2, 'Approved');
            update new List<PW_Time_Entry__c>{
                new PW_Time_Entry__c(Id = dee.Id, PW_Program__c = pantry.Id),
                new PW_Time_Entry__c(Id = eli.Id, PW_Program__c = pantry.Id)
            };
            PW_HoursQueueFilterDto filter = lastDays(7);
            filter.programIds = new List<Id>{ pantry.Id };
            PW_IHoursApprovalService approval = PW_HoursServices.approval();

            Test.startTest();
            List<PW_HoursApprovalItemDto> items = approval.listHoursForApproval(filter);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Map<Id, PW_HoursApprovalItemDto> byPerson = new Map<Id, PW_HoursApprovalItemDto>();
            for (PW_HoursApprovalItemDto item : items) {
                byPerson.put(item.contactId, item);
            }
            Assert.areEqual(3, items.size(), 'Ana, Ben, and Dee');
            Assert.areEqual('Shift', byPerson.get(ana.Id).source, 'Ana\'s line is shift hours');
            Assert.areEqual(3, byPerson.get(ana.Id).expectedHours, 'The shift is 3 hours long');
            Assert.isFalse(byPerson.get(ana.Id).flagged, 'Ana\'s 3 hours look right');
            Assert.isTrue(byPerson.get(ben.Id).flagged, 'Ben\'s 9 hours look wrong');
            Assert.areEqual(
                'PW_Hrs_Flag_Longer_Than_Shift',
                byPerson.get(ben.Id).flagReason,
                'Ben\'s line says why: longer than the shift (A21)'
            );
            Assert.areEqual('TimeEntry', byPerson.get(dee.PW_Contact__c).source, 'Dee\'s line is a Time Entry');
            Assert.isNull(byPerson.get(dee.PW_Contact__c).expectedHours, 'A Time Entry has no expected hours');
            Assert.areEqual(pantry.Id, byPerson.get(ana.Id).programId, 'Shift hours name the shift\'s program');
            Assert.areEqual('Food Pantry', byPerson.get(ana.Id).programName, 'With its name');
            Assert.areEqual(pantry.Id, byPerson.get(dee.PW_Contact__c).programId, 'Logged hours name their program');
            Assert.areEqual('Food Pantry', byPerson.get(dee.PW_Contact__c).programName, 'With its name');
            Assert.isFalse(byPerson.containsKey(eli.PW_Contact__c), 'Eli\'s approved entry is not listed');
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries: ' + queries);
            Assert.areEqual(0, statements, 'No DML');
            filter.flaggedOnly = true;
            Assert.areEqual(1, approval.listHoursForApproval(filter).size(), 'Only Ben\'s line is flagged');
        }
    }

    @IsTest
    static void theApprovalListIsRefusedForABackwardsRangeOrAnOutsider() {
        PW_TestDataFactoryScheduling.timeEntry().insertMany(5);
        PW_HoursQueueFilterDto backwards = lastDays(7);
        backwards.range.startDate = Date.today();
        backwards.range.endDate = Date.today().addDays(-7);
        List<String> refusals = new List<String>();
        System.runAs(coordinator()) {
            try {
                PW_HoursServices.approval().listHoursForApproval(backwards);
            } catch (PW_Exception error) {
                refusals.add(error.getLabelKey());
            }
        }
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            try {
                PW_HoursServices.approval().listHoursForApproval(new PW_HoursQueueFilterDto());
            } catch (PW_Exception error) {
                refusals.add(error.getLabelKey());
            }
            Assert.areEqual(
                new List<String>{ 'PW_Error_Validation', 'PW_Error_Not_Authorized' },
                refusals,
                'Both are refused'
            );
        }
        Assert.areEqual(
            5,
            [SELECT COUNT() FROM PW_Time_Entry__c WHERE PW_Status__c = 'Pending'],
            'No Time Entry changes'
        );
    }

    @IsTest
    static void theApprovalListStaysWithinBudgetWith200WaitingLines() {
        System.runAs(coordinator()) {
            PW_Shift__c foodSort = shiftOn(Date.today().addDays(-2), null);
            pendingHours(foodSort.Id, PW_TestDataFactory.createContacts(100), 3);
            PW_TestDataFactoryScheduling.timeEntry().insertMany(100);
            PW_IHoursApprovalService approval = PW_HoursServices.approval();

            Test.startTest();
            List<PW_HoursApprovalItemDto> items = approval.listHoursForApproval(new PW_HoursQueueFilterDto());
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, items.size(), '200 lines');
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries: ' + queries);
            Assert.isTrue(cpu <= 1500, 'Within 1500 ms of CPU: ' + cpu);
        }
    }

    @IsTest
    static void approveOrRejectHoursThenTotalsAndAwardsFollow() {
        User runner = coordinator();
        System.runAs(runner) {
            Contact ana = person('Ruiz');
            Contact ben = person('Cole');
            PW_Assignment__c anaHours = pendingHours(
                shiftOn(Date.today().addDays(-2), null).Id,
                new List<Contact>{ ana },
                3
            )[0];
            PW_Time_Entry__c benHours = entryFor(ben.Id, 6, 'Pending');
            Followups recorder = followups();
            PW_IHoursApprovalService approval = PW_HoursServices.approval();

            Test.startTest();
            List<PW_RecordResultDto> approved = approval.decideHours(
                decisionOf(new List<Id>{ anaHours.Id }, 'Approved', null)
            );
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            List<PW_RecordResultDto> rejected = approval.decideHours(
                decisionOf(new List<Id>{ benHours.Id }, 'Rejected', 'Not a Portwood shift')
            );
            Test.stopTest();

            PW_Assignment__c savedAna = [
                SELECT PW_Hours_Status__c, PW_Hours_Approved_By__c, PW_Hours_Approved_On__c
                FROM PW_Assignment__c
                WHERE Id = :anaHours.Id
                WITH USER_MODE
            ];
            PW_Time_Entry__c savedBen = [
                SELECT PW_Status__c, PW_Rejection_Reason__c
                FROM PW_Time_Entry__c
                WHERE Id = :benHours.Id
                WITH USER_MODE
            ];
            Assert.areEqual('Approved', savedAna.PW_Hours_Status__c, 'Ana\'s hours are approved');
            Assert.areEqual(runner.Id, savedAna.PW_Hours_Approved_By__c, 'Approved by the coordinator');
            Assert.areEqual(Date.today(), savedAna.PW_Hours_Approved_On__c.date(), 'Approved today');
            Assert.areEqual('Rejected', savedBen.PW_Status__c, 'Ben\'s entry is rejected');
            Assert.areEqual('Not a Portwood shift', savedBen.PW_Rejection_Reason__c, 'Why Not Approved is saved');
            Assert.isTrue(approved[0].success && rejected[0].success, 'Both results succeed');
            Assert.areEqual(
                new Set<Id>{ ana.Id, ben.Id },
                recorder.recalculated,
                'Both people\'s totals are brought up to date'
            );
            Assert.areEqual(new Set<Id>{ ana.Id }, recorder.evaluated, 'Only Ana is checked for awards');
            Assert.isTrue(queries <= 10, 'Within 10 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 4, 'Within 4 DML statements: ' + statements);
        }
    }

    @IsTest
    static void decideHoursRefusesBadDecisions() {
        System.runAs(coordinator()) {
            Contact ana = person('Ruiz');
            PW_Time_Entry__c decided = entryFor(ana.Id, 2, 'Approved');
            PW_Time_Entry__c pending = entryFor(ana.Id, 6, 'Pending');
            List<Id> tooMany = new List<Id>();
            for (Integer index = 0; index < 201; index++) {
                tooMany.add(pending.Id);
            }
            PW_HoursDecisionDto adjusted = decisionOf(new List<Id>{ pending.Id }, 'Approved', null);
            adjusted.adjustedHours = 30;
            followups();

            List<PW_RecordResultDto> again = PW_HoursServices.approval()
                .decideHours(decisionOf(new List<Id>{ decided.Id }, 'Rejected', 'Duplicate'));

            Assert.isFalse(again[0].success, 'An approved entry cannot be decided again');
            Assert.areEqual('PW_Error_Hrs_Already_Decided', again[0].errorKey, 'It says the hours were decided');
            Assert.areEqual(
                'PW_Error_Hrs_Reason_Needed',
                refusalOf(decisionOf(new List<Id>{ pending.Id }, 'Rejected', ' ')),
                'A rejection needs a note'
            );
            Assert.areEqual(
                'PW_Error_Too_Many',
                refusalOf(decisionOf(tooMany, 'Approved', null)),
                'More than 200 lines are refused'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(decisionOf(new List<Id>{ pending.Id }, 'Maybe', null)),
                'An unknown outcome is refused'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                refusalOf(decisionOf(new List<Id>{ ana.Id }, 'Approved', null)),
                'A line that is not hours is refused'
            );
            Assert.areEqual(
                'PW_Error_Hrs_Hours_Too_High',
                refusalOf(adjusted),
                'Adjusted hours past a day are refused'
            );
            Assert.areEqual(
                'Approved',
                [SELECT PW_Status__c FROM PW_Time_Entry__c WHERE Id = :decided.Id WITH USER_MODE].PW_Status__c,
                'The approved entry stays approved'
            );
            Assert.areEqual(
                'Pending',
                [SELECT PW_Status__c FROM PW_Time_Entry__c WHERE Id = :pending.Id WITH USER_MODE].PW_Status__c,
                'The pending entry stays pending'
            );
        }
    }

    @IsTest
    static void aCoordinatorApproves200HoursLinesInOneDecision() {
        System.runAs(coordinator()) {
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Contact each : PW_TestDataFactory.createContacts(200)) {
                rows.add(new Map<SObjectField, Object>{ PW_Time_Entry__c.PW_Contact__c => each.Id });
            }
            List<Id> entryIds = new List<Id>(
                new Map<Id, PW_Time_Entry__c>(PW_TestDataFactoryScheduling.timeEntry().insertRows(rows)).keySet()
            );
            followups();
            PW_IHoursApprovalService approval = PW_HoursServices.approval();

            Test.startTest();
            approval.decideHours(decisionOf(entryIds, 'Approved', null));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Time_Entry__c WHERE PW_Status__c = 'Approved' WITH USER_MODE],
                'All 200 are approved'
            );
            Assert.isTrue(queries <= 10, 'Within 10 SOQL queries: ' + queries);
            Assert.isTrue(statements <= 4, 'Within 4 DML statements: ' + statements);
            Assert.isTrue(cpu <= 4000, 'Within 4000 ms of CPU: ' + cpu);
        }
    }

    /**
     * Stands in for Hours.recalculateTotals and Recognition.evaluateAwards, and records who they
     * were called for.
     */
    public class Followups implements PW_IHoursEntryService, PW_IRecognitionAwardsService {
        /** The people whose totals were brought up to date. */
        public final Set<Id> recalculated = new Set<Id>();
        /** The people checked for awards. */
        public final Set<Id> evaluated = new Set<Id>();

        /**
         * Records the people.
         * @param contactIds the people
         * @return how many
         */
        public Integer recalculateTotals(List<Id> contactIds) {
            recalculated.addAll(contactIds);
            return contactIds.size();
        }

        /**
         * Records the people.
         * @param contactIds the people
         * @return no awards
         */
        public List<PW_AwardResultDto> evaluateAwards(List<Id> contactIds) {
            evaluated.addAll(contactIds);
            return new List<PW_AwardResultDto>();
        }

        /**
         * Not used.
         * @param request the argument
         * @return nothing
         */
        public List<PW_TimeEntryViewDto> logHours(PW_LogHoursRequestDto request) {
            return null;
        }

        /**
         * Not used.
         * @param identity the argument
         * @param entry the argument
         * @return nothing
         */
        public PW_TimeEntryViewDto submitTimeEntry(PW_Identity identity, PW_TimeEntryInputDto entry) {
            return null;
        }

        /**
         * Not used.
         * @param identity the argument
         * @param range the argument
         * @return nothing
         */
        public List<PW_TimeEntryViewDto> listMyHours(PW_Identity identity, PW_DateRangeDto range) {
            return null;
        }

        /**
         * Not used.
         * @param identity the argument
         * @return nothing
         */
        public PW_HoursTotalsDto getMyHoursTotals(PW_Identity identity) {
            return null;
        }

        /**
         * Not used.
         * @param contactIds the argument
         * @return nothing
         */
        public List<PW_HoursTotalsDto> getHoursTotals(List<Id> contactIds) {
            return null;
        }

        /**
         * Not used.
         * @param draft the argument
         * @return nothing
         */
        public PW_MilestoneViewDto saveMilestone(PW_MilestoneDraftDto draft) {
            return null;
        }

        /**
         * Not used.
         * @return nothing
         */
        public List<PW_MilestoneViewDto> listMilestones() {
            return null;
        }

        /**
         * Not used.
         * @param badgeId the argument
         * @param contactIds the argument
         * @return nothing
         */
        public List<PW_RecordResultDto> awardBadge(Id badgeId, List<Id> contactIds) {
            return null;
        }

        /**
         * Not used.
         * @param volunteerMilestoneIds the argument
         * @return nothing
         */
        public List<PW_FileLinkDto> issueCertificates(List<Id> volunteerMilestoneIds) {
            return null;
        }
    }
}
