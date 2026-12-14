/**
 * Tests for PW_InsightsHomeService: the Console Home to-do lines, in priority order, leaving out
 * kinds with nothing waiting or that the user may not see. Lines from other services must match
 * the rows those services return for the same user, whether the service is built yet or not.
 */
@IsTest(testFor='ApexClass:PW_InsightsHomeService')
private class PW_InsightsHomeServiceTest {
    private static final List<String> ORDER = new List<String>{
        'ApplicationsToReview',
        'HoursToApprove',
        'SwapsToApprove',
        'ShiftsShort',
        'IncidentsOpen',
        'ChecksToReview',
        'WaiversExpiring',
        'HeldMessages',
        'UnfinishedWizards'
    };

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static Map<String, Integer> counts(List<PW_HomeTodoDto> todos) {
        Map<String, Integer> byKind = new Map<String, Integer>();
        for (PW_HomeTodoDto todo : todos) {
            byKind.put(todo.kind, todo.count);
        }
        return byKind;
    }

    /**
     * The rows each owning service returns for the running user.
     * @return the row count per kind; 0 when the service refuses or is not built
     */
    private static Map<String, Integer> serviceRows() {
        Map<String, Integer> rows = new Map<String, Integer>();
        PW_ReviewQueueFilterDto waiting = new PW_ReviewQueueFilterDto();
        waiting.statuses = new List<String>{ 'Submitted', 'In Review' };
        try {
            rows.put('ApplicationsToReview', PW_IntakeServices.applications().listReviewQueue(waiting).size());
        } catch (PW_Exception error) {
            rows.put('ApplicationsToReview', 0);
        }
        try {
            rows.put(
                'HoursToApprove',
                PW_HoursServices.approval().listHoursForApproval(new PW_HoursQueueFilterDto()).size()
            );
        } catch (PW_Exception error) {
            rows.put('HoursToApprove', 0);
        }
        try {
            rows.put('SwapsToApprove', PW_SwapsServices.swaps().listSwapsForApproval().size());
        } catch (PW_Exception error) {
            rows.put('SwapsToApprove', 0);
        }
        return rows;
    }

    @IsTest
    static void listsWhatNeedsDoingHighestPriorityFirst() {
        User casey = coordinator();
        Datetime tomorrow = Datetime.now().addDays(1);
        PW_Shift__c monday = PW_TestDataFactoryScheduling.shift()
            .withStart(tomorrow)
            .withEnd(tomorrow.addHours(3))
            .withCapacity(10)
            .insertOne();
        PW_TestDataFactoryScheduling.assignment().withShift(monday.Id).withStatus('Confirmed').insertMany(2);
        PW_TestDataFactoryScheduling.assignment().withStatus('Completed').withHoursStatus('Pending').insertMany(4);
        PW_TestDataFactoryIntake.application().withStatus('Submitted').insertMany(3);
        // Incidents are never shared (A23): Casey counts the one she reported, not the other.
        PW_TestDataFactoryOperations.incident().put('OwnerId', casey.Id).insertOne();
        PW_TestDataFactoryOperations.incident().insertOne();
        List<PW_HomeTodoDto> todos;
        Map<String, Integer> expected;
        System.runAs(casey) {
            todos = new PW_InsightsHomeService().getHomeTodos();
            expected = serviceRows();
        }
        Integer lastPriority = 0;
        for (PW_HomeTodoDto todo : todos) {
            Assert.isTrue(todo.priority > lastPriority, 'Highest priority first: ' + todo.kind);
            Assert.areEqual(ORDER.indexOf(todo.kind) + 1, todo.priority, 'The kind keeps its place');
            Assert.isTrue(todo.count > 0, 'Only kinds with work waiting');
            Assert.isTrue(todo.route.startsWith('#/'), 'A Console route: ' + todo.route);
            Assert.isTrue(todo.labelKey.startsWith('insights.todo.'), 'A label key: ' + todo.labelKey);
            lastPriority = todo.priority;
        }
        Map<String, Integer> byKind = counts(todos);
        for (String kind : expected.keySet()) {
            Integer rows = expected.get(kind);
            Assert.areEqual(rows == 0 ? null : rows, byKind.get(kind), kind + ' matches its service');
        }
        Assert.areEqual(1, byKind.get('ShiftsShort'), 'Monday Sort needs 8 more');
        Assert.areEqual(1, byKind.get('IncidentsOpen'), 'Only the open incident Casey reported');
        Assert.isFalse(byKind.containsKey('ChecksToReview'), 'A coordinator cannot review background checks');
    }

    @IsTest
    static void leavesOutKindsWithNothingToDo() {
        User casey = coordinator();
        System.runAs(casey) {
            Map<String, Integer> byKind = counts(new PW_InsightsHomeService().getHomeTodos());
            Assert.isFalse(byKind.containsKey('ShiftsShort'), 'No short shifts');
            Assert.isFalse(byKind.containsKey('IncidentsOpen'), 'No open incidents');
            Assert.isFalse(byKind.containsKey('WaiversExpiring'), 'No waivers expiring');
            for (String kind : byKind.keySet()) {
                Assert.isTrue(byKind.get(kind) > 0, 'No empty line: ' + kind);
            }
        }
    }

    @IsTest
    static void runsInUserMode() {
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        PW_TestDataFactoryIntake.application().withStatus('Submitted').insertMany(3);
        PW_TestDataFactoryOperations.incident().insertMany(3);
        Datetime tomorrow = Datetime.now().addDays(1);
        PW_TestDataFactoryScheduling.shift().withStart(tomorrow).withEnd(tomorrow.addHours(2)).insertOne();
        System.runAs(una) {
            Assert.isTrue(new PW_InsightsHomeService().getHomeTodos().isEmpty(), 'Nothing counted without access');
        }
    }

    @IsTest
    static void twoHundredWaitingRecordsStayWithinBudget() {
        User casey = coordinator();
        Datetime soon = Datetime.now().addDays(2);
        List<Map<Schema.SObjectField, Object>> shifts = new List<Map<Schema.SObjectField, Object>>();
        for (Integer index = 0; index < 200; index++) {
            shifts.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Shift__c.PW_Start__c => soon.addMinutes(index),
                    PW_Shift__c.PW_End__c => soon.addMinutes(index).addHours(2)
                }
            );
        }
        PW_TestDataFactoryScheduling.shift().insertRows(shifts);
        PW_TestDataFactoryOperations.incident().put('OwnerId', casey.Id).insertMany(200);
        PW_TestDataFactoryIntake.application().withStatus('Submitted').insertMany(200);
        System.runAs(casey) {
            Test.startTest();
            Map<String, Integer> byKind = counts(new PW_InsightsHomeService().getHomeTodos());
            Assert.isTrue(Limits.getQueries() <= 9, 'At most 9 queries: ' + Limits.getQueries());
            Assert.areEqual(0, Limits.getDmlStatements(), 'No DML');
            Assert.isTrue(Limits.getCpuTime() <= 2000, 'At most 2 seconds of CPU: ' + Limits.getCpuTime());
            Test.stopTest();
            Assert.areEqual(200, byKind.get('ShiftsShort'), 'Every short shift');
            Assert.areEqual(200, byKind.get('IncidentsOpen'), 'Every open incident she reported');
        }
    }
}
