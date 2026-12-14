/**
 * Tests for the shift lead operations of the Outcomes part: PW_ImpactOutcomesSystem through
 * PW_ImpactOutcomesService. A lead may log outcomes only for shifts whose Lead Volunteer is their
 * Contact. The portal resource's session checks run before the service and are tested with it.
 */
@IsTest(testFor='ApexClass:PW_ImpactOutcomesSystem, ApexClass:PW_ImpactOutcomesService')
private class PW_ImpactOutcomesSystemTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_Identity leadIdentity(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_LEAD, null);
    }

    private static PW_Shift__c ledShift(Id contactId) {
        return PW_TestDataFactoryScheduling.shift().put('PW_Lead_Contact__c', contactId).insertOne();
    }

    private static PW_Impact_Metric__c metric(String name, Boolean active) {
        return PW_TestDataFactoryOperations.impactMetric().put('Name', name).put('PW_Active__c', active).insertOne();
    }

    private static PW_ImpactEntryInputDto entry(Id metricId, Id shiftId, Decimal value) {
        PW_ImpactEntryInputDto entry = new PW_ImpactEntryInputDto();
        entry.metricId = metricId;
        entry.shiftId = shiftId;
        entry.value = value;
        entry.entryDate = Date.today();
        return entry;
    }

    private static Integer entryCount() {
        return [SELECT COUNT() FROM PW_Impact_Entry__c WITH SYSTEM_MODE LIMIT 1000];
    }

    @IsTest
    static void aLeadLogsOutcomesForTheirShift() {
        System.runAs(runner()) {
            Contact lee = PW_TestDataFactory.contact().insertOne();
            PW_Shift__c shift = ledShift(lee.Id);
            PW_Impact_Metric__c meals = metric('Meals Served', true);
            PW_ImpactEntryInputDto logged = entry(meals.Id, shift.Id, 120);
            logged.programId = PW_TestDataFactoryPrograms.program().insertOne().Id;
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            List<PW_RecordResultDto> results = PW_ImpactServices.outcomes()
                .logLedImpact(leadIdentity(lee.Id), new List<PW_ImpactEntryInputDto>{ logged });
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Test.stopTest();

            Assert.areEqual(1, results.size(), 'One result per entry');
            Assert.isTrue(results[0].success, 'The entry should be saved');
            PW_Impact_Entry__c saved = [
                SELECT PW_Amount__c, PW_Shift__c, PW_Program__c, PW_Shift__r.PW_Role__r.PW_Program__c
                FROM PW_Impact_Entry__c
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(120, saved.PW_Amount__c, 'The amount should be saved');
            Assert.areEqual(shift.Id, saved.PW_Shift__c, 'The entry is for the shift');
            Assert.areEqual(
                saved.PW_Shift__r.PW_Role__r.PW_Program__c,
                saved.PW_Program__c,
                'A lead entry takes the shift program, not the client one'
            );
            Assert.isTrue(queries <= 3, 'logLedImpact should stay within 3 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 1, 'logLedImpact should use 1 DML statement, used ' + dml);
        }
    }

    @IsTest
    static void aLeadCannotLogForAShiftSomeoneElseLeads() {
        System.runAs(runner()) {
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            PW_Shift__c mine = ledShift(people[0].Id);
            PW_Shift__c theirs = ledShift(people[1].Id);
            PW_Impact_Metric__c meals = metric('Meals Served', true);
            List<List<PW_ImpactEntryInputDto>> calls = new List<List<PW_ImpactEntryInputDto>>{
                new List<PW_ImpactEntryInputDto>{ entry(meals.Id, mine.Id, 5), entry(meals.Id, theirs.Id, 50) },
                new List<PW_ImpactEntryInputDto>{ entry(meals.Id, null, 5) },
                new List<PW_ImpactEntryInputDto>{ null }
            };
            for (List<PW_ImpactEntryInputDto> call : calls) {
                try {
                    PW_ImpactServices.outcomes().logLedImpact(leadIdentity(people[0].Id), call);
                    Assert.fail('The whole call should be refused');
                } catch (PW_Exception error) {
                    Assert.areEqual(
                        PW_ImpactOutcomesSystem.LABEL_NOT_YOUR_SHIFT,
                        error.getLabelKey(),
                        'The call should be refused as not your shift'
                    );
                }
            }
            Assert.areEqual(0, entryCount(), 'No entry should be created');
        }
    }

    @IsTest
    static void aLeadCannotLogARetiredOutcomeOrANegativeNumber() {
        System.runAs(runner()) {
            Contact lee = PW_TestDataFactory.contact().insertOne();
            PW_Shift__c shift = ledShift(lee.Id);
            PW_Impact_Metric__c pounds = metric('Pounds Sorted', false);
            PW_Impact_Metric__c meals = metric('Meals Served', true);
            List<PW_RecordResultDto> results = PW_ImpactServices.outcomes()
                .logLedImpact(
                    leadIdentity(lee.Id),
                    new List<PW_ImpactEntryInputDto>{ entry(pounds.Id, shift.Id, 300), entry(meals.Id, shift.Id, -1) }
                );

            Assert.areEqual(
                PW_ImpactOutcomesSystem.LABEL_INACTIVE,
                results[0].errorKey,
                'A retired metric fails its entry'
            );
            Assert.areEqual(
                PW_ImpactOutcomesSystem.LABEL_NEGATIVE,
                results[1].errorKey,
                'A negative number fails its entry'
            );
            Assert.areEqual(0, entryCount(), 'No entry should be created');
        }
    }

    @IsTest
    static void aLeadLogs20OutcomesWithinBudget() {
        System.runAs(runner()) {
            Contact lee = PW_TestDataFactory.contact().insertOne();
            PW_Shift__c shift = ledShift(lee.Id);
            List<PW_ImpactEntryInputDto> entries = new List<PW_ImpactEntryInputDto>();
            for (
                PW_Impact_Metric__c each : PW_TestDataFactoryOperations.impactMetric()
                    .insertMany(PW_ImpactOutcomesSystem.MAX_LEAD_ENTRIES)
            ) {
                entries.add(entry(each.Id, shift.Id, 5));
            }
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            List<PW_RecordResultDto> results = PW_ImpactServices.outcomes().logLedImpact(leadIdentity(lee.Id), entries);
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Test.stopTest();

            for (PW_RecordResultDto result : results) {
                Assert.isTrue(result.success, 'Every entry should be saved: ' + result.errorKey);
            }
            Assert.areEqual(
                20,
                [SELECT COUNT() FROM PW_Impact_Entry__c WHERE PW_Shift__c = :shift.Id WITH SYSTEM_MODE],
                '20 entries should exist on the shift'
            );
            Assert.isTrue(queries <= 3, 'logLedImpact should stay within 3 SOQL queries, used ' + queries);
            Assert.isTrue(dml <= 1, 'logLedImpact should use 1 DML statement, used ' + dml);
        }
    }

    @IsTest
    static void aLeadLoggingMoreThan20IsRefused() {
        System.runAs(runner()) {
            Contact lee = PW_TestDataFactory.contact().insertOne();
            PW_Shift__c shift = ledShift(lee.Id);
            PW_Impact_Metric__c meals = metric('Meals Served', true);
            List<PW_ImpactEntryInputDto> entries = new List<PW_ImpactEntryInputDto>();
            for (Integer i = 0; i <= PW_ImpactOutcomesSystem.MAX_LEAD_ENTRIES; i++) {
                entries.add(entry(meals.Id, shift.Id, 1));
            }
            try {
                PW_ImpactServices.outcomes().logLedImpact(leadIdentity(lee.Id), entries);
                Assert.fail('21 entries should be refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'The call should be refused as too many');
            }
            Assert.isTrue(
                PW_ImpactServices.outcomes()
                    .logLedImpact(leadIdentity(lee.Id), new List<PW_ImpactEntryInputDto>())
                    .isEmpty(),
                'An empty list answers no results'
            );
            Assert.areEqual(0, entryCount(), 'No entry should be created');
        }
    }

    @IsTest
    static void theLeadListShowsOnlyActiveOutcomes() {
        System.runAs(runner()) {
            Contact lee = PW_TestDataFactory.contact().insertOne();
            metric('Meals Served', true);
            metric('Trees Planted', true);
            metric('Pounds Sorted', false);
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            List<PW_ImpactMetricViewDto> views = PW_ImpactServices.outcomes()
                .listActiveMetricsForLead(leadIdentity(lee.Id));
            Integer queries = Limits.getQueries() - queriesBefore;
            Test.stopTest();

            Assert.areEqual(2, views.size(), 'Only active metrics are listed');
            Assert.areEqual('Meals Served', views[0].name, 'Meals Served is listed');
            Assert.areEqual('Trees Planted', views[1].name, 'Trees Planted is listed');
            Assert.isNotNull(views[0].unit, 'Each metric carries its unit');
            Assert.isTrue(queries <= 1, 'listActiveMetricsForLead should use 1 SOQL query, used ' + queries);
        }
    }

    @IsTest
    static void anIdentityWithoutTheLeadScopeIsRefused() {
        System.runAs(runner()) {
            Contact lee = PW_TestDataFactory.contact().insertOne();
            PW_Shift__c shift = ledShift(lee.Id);
            PW_Impact_Metric__c meals = metric('Meals Served', true);
            List<PW_Identity> identities = new List<PW_Identity>{
                null,
                new PW_Identity(lee.Id, PW_Identity.MODE_MAGIC_LINK, null)
            };
            for (PW_Identity identity : identities) {
                try {
                    PW_ImpactServices.outcomes()
                        .logLedImpact(identity, new List<PW_ImpactEntryInputDto>{ entry(meals.Id, shift.Id, 1) });
                    Assert.fail('logLedImpact needs the lead scope');
                } catch (PW_Exception error) {
                    Assert.areEqual(
                        PW_Exception.LABEL_NOT_AUTHORIZED,
                        error.getLabelKey(),
                        'logLedImpact should be refused'
                    );
                }
                try {
                    PW_ImpactServices.outcomes().listActiveMetricsForLead(identity);
                    Assert.fail('listActiveMetricsForLead needs the lead scope');
                } catch (PW_Exception error) {
                    Assert.areEqual(
                        PW_Exception.LABEL_NOT_AUTHORIZED,
                        error.getLabelKey(),
                        'listActiveMetricsForLead should be refused'
                    );
                }
            }
            Assert.areEqual(0, entryCount(), 'No entry should be created');
        }
    }
}
