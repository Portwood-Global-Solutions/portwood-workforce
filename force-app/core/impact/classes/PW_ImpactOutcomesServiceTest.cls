/**
 * Tests for the staff operations of PW_ImpactOutcomesService: saving and listing metrics with their
 * totals, and logging outcomes with one result per entry. The lead operations are tested in
 * PW_ImpactOutcomesSystemTest. Records are made inside runAs as the coordinator so the coordinator
 * owns them, as in an org where they made the program and the metric.
 */
@IsTest(testFor='ApexClass:PW_ImpactOutcomesService')
private class PW_ImpactOutcomesServiceTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_IImpactOutcomesService service() {
        return PW_ImpactServices.outcomes();
    }

    private static PW_ImpactMetricDraftDto draft(String name, String unit, Id programId) {
        PW_ImpactMetricDraftDto draft = new PW_ImpactMetricDraftDto();
        draft.name = name;
        draft.unit = unit;
        draft.programId = programId;
        draft.showOnPortal = true;
        draft.active = true;
        return draft;
    }

    private static PW_Impact_Metric__c metric(Boolean active) {
        return PW_TestDataFactoryOperations.impactMetric().put('PW_Active__c', active).insertOne();
    }

    private static PW_ImpactEntryInputDto entry(Id metricId, Decimal value, Date entryDate) {
        PW_ImpactEntryInputDto entry = new PW_ImpactEntryInputDto();
        entry.metricId = metricId;
        entry.value = value;
        entry.entryDate = entryDate;
        return entry;
    }

    private static List<PW_Impact_Entry__c> savedEntries() {
        return [
            SELECT PW_Impact_Metric__c, PW_Amount__c, PW_Date__c, PW_Shift__c, PW_Event__c, PW_Program__c
            FROM PW_Impact_Entry__c
            WITH SYSTEM_MODE
            ORDER BY PW_Amount__c
            LIMIT 1000
        ];
    }

    private static void assertRefused(String expectedKey, PW_Exception error) {
        Assert.areEqual(expectedKey, error.getLabelKey(), 'The call should be refused with ' + expectedKey);
    }

    @IsTest
    static void saveMetricCreatesAMetricWithEmptyTotals() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_Program__c program = PW_TestDataFactoryPrograms.program().put('Name', 'Food Pantry').insertOne();
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            PW_ImpactMetricViewDto view = service().saveMetric(draft('Meals Served', 'meals', program.Id));
            Integer queries = Limits.getQueries() - queriesBefore;
            Test.stopTest();

            Assert.isNotNull(view.metricId, 'The answer should carry the new metric Id');
            Assert.areEqual('Meals Served', view.name, 'The name should be saved');
            Assert.areEqual('meals', view.unit, 'The unit should be saved');
            Assert.areEqual('Food Pantry', view.programName, 'The program name should be in the answer');
            Assert.isTrue(view.active, 'The metric should be active');
            Assert.isTrue(view.showOnPortal, 'The metric should show on the portal');
            Assert.areEqual(0, view.entryCount, 'A new metric has no entries');
            Assert.areEqual(0, view.totalThisYear, 'A new metric has no total');
            Assert.isTrue(queries <= 3, 'saveMetric should stay within 3 SOQL queries, used ' + queries);
            PW_Impact_Metric__c saved = [
                SELECT PW_Unit__c, PW_Program__c, PW_Show_On_Portal__c, PW_Active__c
                FROM PW_Impact_Metric__c
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(program.Id, saved.PW_Program__c, 'The program should be saved');
        }
    }

    @IsTest
    static void saveMetricRetiresAMetricAndKeepsItsEntries() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_Impact_Metric__c existing = metric(true);
            PW_TestDataFactoryOperations.impactEntry()
                .withImpactMetric(existing.Id)
                .put('PW_Amount__c', 40)
                .insertOne();
            PW_ImpactMetricDraftDto retire = draft('Pounds Sorted', 'pounds', null);
            retire.metricId = existing.Id;
            retire.active = false;
            retire.showOnPortal = null;
            Test.startTest();
            PW_ImpactMetricViewDto view = service().saveMetric(retire);
            Test.stopTest();

            Assert.isFalse(view.active, 'The metric should be retired');
            Assert.isFalse(view.showOnPortal, 'A blank show-on-portal answer should save as false');
            Assert.areEqual(1, view.entryCount, 'The past entry should stay');
            Assert.areEqual(40, view.totalThisYear, 'The total should count the past entry');
            Assert.areEqual(1, [SELECT COUNT() FROM PW_Impact_Entry__c WITH SYSTEM_MODE], 'No entry should be deleted');
        }
    }

    @IsTest
    static void saveMetricRefusesBadAnswers() {
        User staff = coordinator();
        System.runAs(staff) {
            List<PW_ImpactMetricDraftDto> bad = new List<PW_ImpactMetricDraftDto>{
                null,
                draft('', 'meals', null),
                draft('Meals Served', ' ', null),
                draft('M'.repeat(81), 'meals', null),
                draft('Meals Served', 'u'.repeat(41), null)
            };
            PW_ImpactMetricDraftDto longDescription = draft('Meals Served', 'meals', null);
            longDescription.description = 'd'.repeat(256);
            bad.add(longDescription);
            for (PW_ImpactMetricDraftDto each : bad) {
                try {
                    service().saveMetric(each);
                    Assert.fail('A bad metric should be refused');
                } catch (PW_Exception error) {
                    assertRefused(PW_Exception.LABEL_VALIDATION, error);
                }
            }
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Impact_Metric__c WITH SYSTEM_MODE],
                'No metric should be created'
            );
        }
    }

    @IsTest
    static void saveMetricRefusesAProgramThatIsNotThere() {
        Id missing =
            PW_Program__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000AAA';
        User staff = coordinator();
        System.runAs(staff) {
            try {
                service().saveMetric(draft('Meals Served', 'meals', missing));
                Assert.fail('A program that is not there should be refused');
            } catch (PW_Exception error) {
                assertRefused(PW_Exception.LABEL_VALIDATION, error);
            }
        }
    }

    @IsTest
    static void saveMetricRunsInUserMode() {
        PW_Impact_Metric__c existing = PW_TestDataFactoryOperations.impactMetric()
            .put('PW_Unit__c', 'meals')
            .insertOne();
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            PW_ImpactMetricDraftDto change = draft('Meals Served', 'plates', null);
            change.metricId = existing.Id;
            try {
                service().saveMetric(change);
                Assert.fail('A user with no Portwood access should be refused');
            } catch (PW_Exception error) {
                Assert.isNotNull(error.getLabelKey(), 'The refusal should carry a label key');
            }
            try {
                service().saveMetric(draft('Trees Planted', 'trees', null));
                Assert.fail('A user with no Portwood access should not create a metric');
            } catch (PW_Exception error) {
                Assert.isNotNull(error.getLabelKey(), 'The refusal should carry a label key');
            }
        }
        Assert.areEqual(
            'meals',
            [SELECT PW_Unit__c FROM PW_Impact_Metric__c WHERE Id = :existing.Id WITH SYSTEM_MODE].PW_Unit__c,
            'The unit should not change'
        );
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Impact_Metric__c WITH SYSTEM_MODE], 'No metric should be created');
    }

    @IsTest
    static void listMetricsTotalsThisYear() {
        User staff = coordinator();
        System.runAs(staff) {
            Date lastYear = PW_ImpactOutcomesService.thisYearStart().addDays(-1);
            PW_Impact_Metric__c meals = PW_TestDataFactoryOperations.impactMetric()
                .put('Name', 'Meals Served')
                .insertOne();
            PW_Impact_Metric__c pounds = PW_TestDataFactoryOperations.impactMetric()
                .put('Name', 'Pounds Sorted')
                .put('PW_Active__c', false)
                .insertOne();
            PW_TestDataFactoryOperations.impactEntry()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Impact_Entry__c.PW_Impact_Metric__c => meals.Id,
                            PW_Impact_Entry__c.PW_Amount__c => 120
                        },
                        new Map<SObjectField, Object>{
                            PW_Impact_Entry__c.PW_Impact_Metric__c => meals.Id,
                            PW_Impact_Entry__c.PW_Amount__c => 80
                        },
                        new Map<SObjectField, Object>{
                            PW_Impact_Entry__c.PW_Impact_Metric__c => meals.Id,
                            PW_Impact_Entry__c.PW_Amount__c => 50,
                            PW_Impact_Entry__c.PW_Date__c => lastYear
                        },
                        new Map<SObjectField, Object>{
                            PW_Impact_Entry__c.PW_Impact_Metric__c => pounds.Id,
                            PW_Impact_Entry__c.PW_Amount__c => 300
                        }
                    }
                );
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            List<PW_ImpactMetricViewDto> views = service().listMetrics();
            Integer queries = Limits.getQueries() - queriesBefore;
            Test.stopTest();

            Assert.areEqual(2, views.size(), 'Both metrics should be listed');
            Assert.areEqual('Meals Served', views[0].name, 'Metrics should be in name order');
            Assert.areEqual(200, views[0].totalThisYear, 'Only this year counts in the total');
            Assert.areEqual(3, views[0].entryCount, 'Every entry counts in the entry count');
            Assert.isTrue(views[0].active, 'Meals Served is active');
            Assert.areEqual(300, views[1].totalThisYear, 'A retired metric still shows its total');
            Assert.areEqual(1, views[1].entryCount, 'A retired metric still shows its entries');
            Assert.isFalse(views[1].active, 'Pounds Sorted is retired');
            Assert.isTrue(queries <= 2, 'listMetrics should stay within 2 SOQL queries, used ' + queries);
        }
    }

    @IsTest
    static void listMetricsWithNoMetricsIsEmpty() {
        User staff = coordinator();
        System.runAs(staff) {
            Assert.isTrue(service().listMetrics().isEmpty(), 'With no metrics the list should be empty');
        }
    }

    @IsTest
    static void logImpactFillsProgramFromTheShiftOrTheEvent() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_Impact_Metric__c meals = metric(true);
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().insertOne();
            PW_Program__c eventProgram = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Event__c event = PW_TestDataFactoryEvents.event().withProgram(eventProgram.Id).insertOne();
            Id shiftProgram = [SELECT PW_Role__r.PW_Program__c FROM PW_Shift__c WHERE Id = :shift.Id WITH SYSTEM_MODE]
            .PW_Role__r.PW_Program__c;
            PW_ImpactEntryInputDto forShift = entry(meals.Id, 120, Date.today().addDays(-1));
            forShift.shiftId = shift.Id;
            PW_ImpactEntryInputDto forEvent = entry(meals.Id, 45, Date.today().addDays(-1));
            forEvent.eventId = event.Id;
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            List<PW_RecordResultDto> results = service()
                .logImpact(new List<PW_ImpactEntryInputDto>{ forShift, forEvent });
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Test.stopTest();

            Assert.areEqual(2, results.size(), 'One result per entry');
            Assert.isTrue(results[0].success && results[1].success, 'Both entries should be saved');
            Assert.isNotNull(results[0].recordId, 'A saved entry carries its Id');
            List<PW_Impact_Entry__c> saved = savedEntries();
            Assert.areEqual(event.Id, saved[0].PW_Event__c, 'The 45 entry is for the event');
            Assert.areEqual(eventProgram.Id, saved[0].PW_Program__c, 'The event entry takes the event program');
            Assert.areEqual(shift.Id, saved[1].PW_Shift__c, 'The 120 entry is for the shift');
            Assert.areEqual(shiftProgram, saved[1].PW_Program__c, 'The shift entry takes the shift program');
            Assert.isTrue(queries <= 4, 'logImpact should stay within 4 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 1, 'logImpact should use 1 DML statement, used ' + dml);
        }
    }

    @IsTest
    static void logImpactPrefersTheGivenProgramThenTheMetric() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_Program__c given = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Program__c metricProgram = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Impact_Metric__c meals = PW_TestDataFactoryOperations.impactMetric()
                .put('PW_Program__c', metricProgram.Id)
                .insertOne();
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().insertOne();
            PW_ImpactEntryInputDto withGiven = entry(meals.Id, 1, Date.today());
            withGiven.programId = given.Id;
            withGiven.shiftId = shift.Id;
            PW_ImpactEntryInputDto withMetric = entry(meals.Id, 2, Date.today());
            withMetric.shiftId = shift.Id;
            service().logImpact(new List<PW_ImpactEntryInputDto>{ withGiven, withMetric });

            List<PW_Impact_Entry__c> saved = savedEntries();
            Assert.areEqual(given.Id, saved[0].PW_Program__c, 'The given program comes first');
            Assert.areEqual(
                metricProgram.Id,
                saved[1].PW_Program__c,
                'The metric program comes before the shift program'
            );
        }
    }

    @IsTest
    static void logImpactFailsOnlyTheBadEntries() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_Impact_Metric__c meals = metric(true);
            PW_Impact_Metric__c pounds = metric(false);
            PW_ImpactEntryInputDto noDate = entry(meals.Id, 3, null);
            PW_ImpactEntryInputDto unknownShift = entry(meals.Id, 4, Date.today());
            unknownShift.shiftId =
                PW_Shift__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000AAA';
            List<PW_RecordResultDto> results = service()
                .logImpact(
                    new List<PW_ImpactEntryInputDto>{
                        entry(meals.Id, -5, Date.today().addDays(-1)),
                        entry(meals.Id, 0, Date.today()),
                        entry(pounds.Id, 300, Date.today()),
                        noDate,
                        null,
                        entry(null, 1, Date.today()),
                        unknownShift
                    }
                );

            Assert.areEqual(7, results.size(), 'One result per entry');
            Assert.areEqual(
                PW_ImpactOutcomesSystem.LABEL_NEGATIVE,
                results[0].errorKey,
                'A negative number fails its entry'
            );
            Assert.isTrue(results[1].success, 'Zero is allowed');
            Assert.areEqual(
                PW_ImpactOutcomesSystem.LABEL_INACTIVE,
                results[2].errorKey,
                'A retired metric fails its entry'
            );
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, results[3].errorKey, 'A missing date fails its entry');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, results[4].errorKey, 'A blank entry fails');
            Assert.areEqual('PW_Error_Not_Found', results[5].errorKey, 'A missing metric fails its entry');
            Assert.areEqual('PW_Error_Not_Found', results[6].errorKey, 'An unknown shift fails its entry');
            List<PW_Impact_Entry__c> saved = savedEntries();
            Assert.areEqual(1, saved.size(), 'Only the good entry is saved');
            Assert.areEqual(0, saved[0].PW_Amount__c, 'The saved entry is the zero');
        }
    }

    @IsTest
    static void logImpactSaves200EntriesWithinBudget() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_Impact_Metric__c meals = metric(true);
            List<PW_Shift__c> shifts = PW_TestDataFactoryScheduling.shift().insertMany(200);
            List<PW_ImpactEntryInputDto> entries = new List<PW_ImpactEntryInputDto>();
            for (PW_Shift__c shift : shifts) {
                PW_ImpactEntryInputDto each = entry(meals.Id, 10, Date.today());
                each.shiftId = shift.Id;
                entries.add(each);
            }
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            List<PW_RecordResultDto> results = service().logImpact(entries);
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'One result per entry');
            for (PW_RecordResultDto result : results) {
                Assert.isTrue(result.success, 'Every entry should be saved: ' + result.errorKey);
            }
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Impact_Entry__c WHERE PW_Amount__c = 10 WITH SYSTEM_MODE],
                '200 entries should exist'
            );
            Assert.isTrue(queries <= 4, 'logImpact should stay within 4 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 1, 'logImpact should use 1 DML statement, used ' + dml);
        }
    }

    @IsTest
    static void logImpactRefusesTooManyOrNone() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_Impact_Metric__c meals = metric(true);
            List<PW_ImpactEntryInputDto> entries = new List<PW_ImpactEntryInputDto>();
            for (Integer i = 0; i <= PW_ImpactOutcomesSystem.MAX_STAFF_ENTRIES; i++) {
                entries.add(entry(meals.Id, 1, Date.today()));
            }
            try {
                service().logImpact(entries);
                Assert.fail('201 entries should be refused');
            } catch (PW_Exception error) {
                assertRefused('PW_Error_Too_Many', error);
            }
            try {
                service().logImpact(null);
                Assert.fail('A missing list should be refused');
            } catch (PW_Exception error) {
                assertRefused(PW_Exception.LABEL_VALIDATION, error);
            }
            Assert.isTrue(
                service().logImpact(new List<PW_ImpactEntryInputDto>()).isEmpty(),
                'An empty list answers no results'
            );
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Impact_Entry__c WITH SYSTEM_MODE], 'No entry should be created');
        }
    }

    @IsTest
    static void logImpactReportsAMetricTheUserCannotWrite() {
        PW_Impact_Metric__c othersMetric = metric(true);
        User staff = coordinator();
        System.runAs(staff) {
            List<PW_RecordResultDto> results = service()
                .logImpact(new List<PW_ImpactEntryInputDto>{ entry(othersMetric.Id, 5, Date.today()) });
            Assert.isFalse(results[0].success, 'The entry should fail when the user cannot write to the metric');
            Assert.isNotNull(results[0].errorKey, 'The failure carries a label key');
        }
    }

    @IsTest
    static void yearStartFollowsTheStartMonth() {
        System.runAs(runner()) {
            Assert.areEqual(
                Date.newInstance(2026, 7, 1),
                PW_ImpactOutcomesService.yearStart(Date.newInstance(2026, 12, 13), 7),
                'December is in the year that started in July'
            );
            Assert.areEqual(
                Date.newInstance(2025, 7, 1),
                PW_ImpactOutcomesService.yearStart(Date.newInstance(2026, 3, 1), 7),
                'March is in the year that started last July'
            );
            Assert.areEqual(
                Date.newInstance(2026, 1, 1),
                PW_ImpactOutcomesService.yearStart(Date.newInstance(2026, 3, 1), null),
                'No setting means January'
            );
            Assert.areEqual(
                Date.newInstance(2026, 1, 1),
                PW_ImpactOutcomesService.yearStart(Date.newInstance(2026, 3, 1), 13),
                'A bad setting means January'
            );
        }
    }
}
