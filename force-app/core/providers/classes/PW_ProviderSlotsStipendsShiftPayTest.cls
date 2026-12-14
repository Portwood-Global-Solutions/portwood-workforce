/**
 * Tests for the Per Hour and Per Shift stipends in PW_ProviderSlotsStipendsService.buildPayoutBatch
 * (PRV-012): approved hours on attended shifts (D4) are paid by the rule for the shift's role, else
 * its program, in effect on the shift's day; no-shows, hours not yet approved, and shifts an earlier
 * batch covers are not paid. Kept apart from PW_ProviderSlotsStipendsServiceTest, which is at the
 * class complexity limit. Uses the org's Stipend slot adapter and Portwood Settings.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsStipendsService, ApexClass:PW_ProviderSlotsStipendsSelector')
private class PW_ProviderSlotsStipendsShiftPayTest {
    private static final PW_IProviderSlotsStipendsService SERVICE = new PW_ProviderSlotsStipendsService();

    private static PW_DateRangeDto lastMonth() {
        PW_DateRangeDto range = new PW_DateRangeDto();
        range.startDate = Date.today().toStartOfMonth().addMonths(-1);
        range.endDate = Date.today().toStartOfMonth().addDays(-1);
        return range;
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    // A three-hour shift for a role on a day of last month.
    private static Id shiftOn(Id roleId, Integer day) {
        Datetime start = Datetime.newInstance(lastMonth().startDate.addDays(day), Time.newInstance(10, 0, 0, 0));
        return PW_TestDataFactoryScheduling.shift()
            .withRole(roleId)
            .withStart(start)
            .withEnd(start.addHours(3))
            .withCapacity(500)
            .insertOne()
            .Id;
    }

    // Three approved hours on a shift, not yet saved.
    private static PW_TestDataFactoryScheduling.AssignmentBuilder worked(Id contactId, Id shiftId, String status) {
        return PW_TestDataFactoryScheduling.assignment()
            .withContact(contactId)
            .withShift(shiftId)
            .withStatus(status)
            .withHoursStatus('Approved')
            .withHours(3);
    }

    // An active rule in effect since last year, for a role or a program.
    private static Map<SObjectField, Object> rule(String rateType, Decimal rate, Id roleOrProgram) {
        SObjectField scope = roleOrProgram.getSobjectType() == PW_Role__c.SObjectType
            ? PW_Stipend_Rule__c.PW_Role__c
            : PW_Stipend_Rule__c.PW_Program__c;
        return new Map<SObjectField, Object>{
            PW_Stipend_Rule__c.PW_Rate_Type__c => rateType,
            PW_Stipend_Rule__c.PW_Rate__c => rate,
            scope => roleOrProgram,
            PW_Stipend_Rule__c.PW_Effective_From__c => lastMonth().startDate.addYears(-1)
        };
    }

    private static List<PW_Payout__c> payoutsOf(Id contactId) {
        return [
            SELECT PW_Amount__c, PW_Hours__c
            FROM PW_Payout__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
        ];
    }

    @IsTest
    static void hourlyAndPerShiftStipendsJoinThePayoutBatch() {
        Contact ava = PW_TestDataFactory.createContacts(1)[0];
        Id tutor = PW_TestDataFactoryPrograms.role().insertOne().Id;
        Id events = PW_TestDataFactoryPrograms.program().insertOne().Id;
        Id usher = PW_TestDataFactoryPrograms.role().withProgram(events).insertOne().Id;
        PW_TestDataFactoryProviderSlots.stipendRule()
            .insertRows(
                new List<Map<SObjectField, Object>>{ rule('Per Hour', 15, tutor), rule('Per Shift', 50, events) }
            );
        worked(ava.Id, shiftOn(tutor, 2), 'Completed').insertOne();
        worked(ava.Id, shiftOn(usher, 3), 'Checked In').insertOne();
        worked(ava.Id, shiftOn(usher, 4), 'No Show').insertOne();
        worked(ava.Id, shiftOn(tutor, 5), 'Completed').withHoursStatus('Pending').insertOne();
        PW_PayoutBatchViewDto view;
        System.runAs(coordinator()) {
            view = SERVICE.buildPayoutBatch(lastMonth());
        }
        PW_Payout__c paid = payoutsOf(ava.Id)[0];
        Assert.areEqual(95.00, paid.PW_Amount__c, '3 hours at 15 and one shift at 50; the rest pay nothing');
        Assert.areEqual(3, paid.PW_Hours__c, 'The hours counted');
        Assert.areEqual(1, view.payouts, 'One payout');
        Assert.areEqual(95.00, view.total, 'The batch total');
    }

    @IsTest
    static void aShiftIsPaidByTheRuleInEffectForItsRoleThenItsProgram() {
        List<Contact> people = PW_TestDataFactory.createContacts(3);
        Id program = PW_TestDataFactoryPrograms.program().insertOne().Id;
        Id role = PW_TestDataFactoryPrograms.role().withProgram(program).insertOne().Id;
        Id otherRole = PW_TestDataFactoryPrograms.role().withProgram(program).insertOne().Id;
        Map<SObjectField, Object> ended = rule('Per Shift', 99, otherRole);
        ended.put(PW_Stipend_Rule__c.PW_Effective_To__c, lastMonth().startDate);
        PW_TestDataFactoryProviderSlots.stipendRule()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    rule('Per Shift', 30, program),
                    rule('Per Shift', 40, role),
                    ended
                }
            );
        worked(people[0].Id, shiftOn(role, 2), 'Completed').insertOne();
        worked(people[1].Id, shiftOn(otherRole, 2), 'Completed').insertOne();
        // Already paid (A32): the shift points at a payout of an earlier batch through Stipend Paid In.
        PW_Payout_Batch__c earlier = PW_TestDataFactoryProviderSlots.payoutBatch()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Payout_Batch__c.PW_Status__c => 'Sent',
                        PW_Payout_Batch__c.PW_Period_Start__c => lastMonth().startDate.addDays(15),
                        PW_Payout_Batch__c.PW_Period_End__c => lastMonth().endDate
                    }
                }
            )[0];
        // The factory gives that payout a person of its own, so the check below sees only new payouts.
        Id paidIn = PW_TestDataFactoryProviderSlots.payout().withPayoutBatch(earlier.Id).insertOne().Id;
        worked(people[2].Id, shiftOn(role, 20), 'Completed').put('PW_Payout__c', paidIn).insertOne();
        System.runAs(coordinator()) {
            SERVICE.buildPayoutBatch(lastMonth());
        }
        Assert.areEqual(40, payoutsOf(people[0].Id)[0].PW_Amount__c, 'The role rule wins over the program rule');
        Assert.areEqual(30, payoutsOf(people[1].Id)[0].PW_Amount__c, 'A role rule that ended before the shift');
        Assert.isTrue(payoutsOf(people[2].Id).isEmpty(), 'A shift an earlier batch already covers is not paid again');
    }

    @IsTest
    static void twoHundredShiftsAreBatchedWithinBudget() {
        List<Contact> people = PW_TestDataFactory.createContacts(200);
        Id role = PW_TestDataFactoryPrograms.role().insertOne().Id;
        PW_TestDataFactoryProviderSlots.stipendRule()
            .insertRows(new List<Map<SObjectField, Object>>{ rule('Per Hour', 15, role) });
        Id shift = shiftOn(role, 2);
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Contact__c => person.Id,
                    PW_Assignment__c.PW_Shift__c => shift,
                    PW_Assignment__c.PW_Status__c => 'Completed',
                    PW_Assignment__c.PW_Hours_Status__c => 'Approved',
                    PW_Assignment__c.PW_Hours__c => 2
                }
            );
        }
        PW_TestDataFactoryScheduling.assignment().insertRows(rows);
        PW_PayoutBatchViewDto view;
        Integer queries;
        Integer statements;
        System.runAs(coordinator()) {
            Test.startTest();
            view = SERVICE.buildPayoutBatch(lastMonth());
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(200, view.payouts, 'One payout per person');
        Assert.areEqual(6000, view.total, 'Two hours at 15 each');
        Assert.isTrue(queries <= 5, 'At most 5 SOQL queries: ' + queries);
        Assert.isTrue(statements <= 4, 'At most 4 DML statements: ' + statements);
    }
}
