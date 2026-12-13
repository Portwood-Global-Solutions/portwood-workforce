/**
 * Tests for PW_SampleDataPlanner and Setup.loadSampleData (card SET-010): each size scales the
 * plan's counts toward its target and keeps fixed-count objects, and loadSampleData answers the
 * planned total, queues PW_SampleDataJob once within its budget, and refuses a second load while
 * the first is still running.
 */
@IsTest(testFor='ApexClass:PW_SampleDataPlanner, ApexClass:PW_SetupWizardService')
private class PW_SampleDataPlannerTest {
    private static User admin() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static String refusalOf(PW_SetupWizardService service, String size) {
        try {
            service.loadSampleData(size);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void eachSizeScalesThePlanTowardItsTarget() {
        System.runAs(admin()) {
            PW_SampleDataPlanReader.Plan plan = PW_SampleDataPlanReader.read();
            Map<String, Map<String, Integer>> bySize = new Map<String, Map<String, Integer>>();
            for (String size : PW_SampleDataPlanner.TARGETS.keySet()) {
                bySize.put(size, PW_SampleDataPlanner.countsFor(plan, size));
            }

            for (String size : bySize.keySet()) {
                Map<String, Integer> counts = bySize.get(size);
                Integer target = PW_SampleDataPlanner.TARGETS.get(size);
                Integer total = PW_SampleDataPlanner.totalOf(plan, counts);
                Assert.isTrue(
                    Math.abs(total - target) * 100 <= target * 15,
                    size + ' loads about ' + target + ' records: ' + total
                );
                for (PW_SampleDataPlanReader.PlanObject planObject : plan.objects) {
                    Integer count = counts.get(planObject.apiName);
                    if (planObject.fixedCount == true || planObject.count < PW_SampleDataPlanner.ACTIVITY_THRESHOLD) {
                        Assert.areEqual(planObject.count, count, planObject.apiName + ' keeps the plan count');
                    } else {
                        Assert.isTrue(count >= 1, planObject.apiName + ' loads at least one record');
                    }
                }
            }
            Assert.isTrue(
                bySize.get('Small').get('Contact') < bySize.get('Medium').get('Contact') &&
                    bySize.get('Medium').get('Contact') < bySize.get('Large').get('Contact'),
                'a larger size loads more people'
            );
        }
    }

    @IsTest
    static void householdAccountsAreCountedPerPerson() {
        System.runAs(admin()) {
            Map<String, Object> families = new Map<String, Object>{
                'kind' => 'household',
                'share' => 0.2,
                'size' => new List<Object>{ 2, 4 }
            };
            Map<String, Object> everyone = families.clone();
            everyone.put('solo', true);

            Double together = PW_SampleDataPlanner.accountsPerPerson(families);
            Double withSolo = PW_SampleDataPlanner.accountsPerPerson(everyone);

            Double share = 0.2;
            Double alone = 0.8;
            Assert.areEqual(share / 3, together, 'a family of three on average shares one Account');
            Assert.areEqual(share / 3 + alone, withSolo, 'with solo, everyone outside a family has an Account');
        }
    }

    @IsTest
    static void loadSampleDataQueuesTheJobOnceWithinItsBudget() {
        System.runAs(admin()) {
            PW_SetupWizardService service = new PW_SetupWizardService();
            Integer soqlBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            Integer cpuBefore = Limits.getCpuTime();

            Integer planned = service.loadSampleData('Small');
            Integer soql = Limits.getQueries() - soqlBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Integer cpu = Limits.getCpuTime() - cpuBefore;
            Integer queued = Limits.getQueueableJobs();
            String again = refusalOf(service, 'Small');

            PW_SampleDataPlanReader.Plan plan = PW_SampleDataPlanReader.read();
            Assert.areEqual(
                PW_SampleDataPlanner.totalOf(plan, PW_SampleDataPlanner.countsFor(plan, 'Small')),
                planned,
                'the answer is the planned total'
            );
            Assert.isTrue(planned > 0, 'a load plans some records');
            Assert.areEqual(1, queued, 'PW_SampleDataJob is queued once');
            Assert.isTrue(soql <= 4, 'within 4 SOQL queries: ' + soql);
            Assert.isTrue(dml <= 2, 'within 2 DML statements: ' + dml);
            Assert.isTrue(cpu <= 1000, 'within 1000 ms of CPU: ' + cpu);
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, again, 'a second load waits for the first');
            Assert.areEqual(1, Limits.getQueueableJobs(), 'the refused load queues nothing');
        }
    }

    @IsTest
    static void onlyAnAdminLoadsSampleData() {
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            String refusal = refusalOf(new PW_SetupWizardService(), 'Small');

            Assert.areEqual(PW_SetupWizardService.LABEL_NOT_ADMIN, refusal, 'only a Portwood admin loads sample data');
            Assert.areEqual(0, Limits.getQueueableJobs(), 'nothing is queued');
        }
    }
}
