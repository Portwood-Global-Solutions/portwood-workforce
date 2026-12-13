/**
 * Tests for PW_SampleDataPlanReader (card SET-007): the plan in PW_SampleDataPlan, parents first,
 * read once per transaction, and refused before any insert when it names an unknown rule kind or an
 * object the org does not have.
 */
@IsTest(testFor='ApexClass:PW_SampleDataPlanReader')
private class PW_SampleDataPlanReaderTest {
    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    private static String planJson(String objectsJson) {
        return '{"version":1,"words":{"towns":["Riverton"]},"objects":' + objectsJson + '}';
    }

    private static String objectJson(String apiName, String dependsOn, String kind) {
        return '{"apiName":"' +
            apiName +
            '","count":2,"dependsOn":[' +
            dependsOn +
            '],"name":{"type":"Standard"},' +
            '"fields":[{"apiName":"Description","type":"LongText","required":false,"rule":{"kind":"' +
            kind +
            '"}}]}';
    }

    private static String refusal(String body) {
        try {
            PW_SampleDataPlanReader.parse(body);
        } catch (PW_Exception error) {
            return error.getMessage();
        }
        return null;
    }

    @IsTest
    static void readsThePlanParentsFirstWithinBudget() {
        System.runAs(admin()) {
            Integer queriesBefore = Limits.getQueries();
            Integer cpuBefore = Limits.getCpuTime();
            PW_SampleDataPlanReader.Plan plan = PW_SampleDataPlanReader.read();
            PW_SampleDataPlanReader.Plan again = PW_SampleDataPlanReader.read();
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer cpu = Limits.getCpuTime() - cpuBefore;

            Assert.areEqual(1, queries, 'the plan is read with one query, once per transaction');
            Assert.isTrue(cpu < 2000, 'reading the plan stays under 2000 ms of CPU: ' + cpu);
            Assert.areEqual(plan, again, 'the second read is the same plan');
            Assert.isTrue(plan.objects.size() > 10, 'the plan has the sample objects');
            Assert.isFalse(plan.words.get('firstNames').isEmpty(), 'the word lists come with the plan');
            Set<String> placed = new Set<String>();
            for (PW_SampleDataPlanReader.PlanObject item : plan.objects) {
                for (String parent : item.dependsOn) {
                    Assert.isTrue(
                        placed.contains(parent) || plan.objectNamed(parent) == null,
                        item.apiName + ' comes after ' + parent
                    );
                }
                placed.add(item.apiName);
                Assert.isTrue(item.count > 0, item.apiName + ' has its plan count');
                for (PW_SampleDataPlanReader.PlanField field : item.fields) {
                    Assert.isTrue(
                        PW_SampleDataPlanReader.KNOWN_KINDS.contains(field.kind),
                        item.apiName + '.' + field.apiName + ' has a rule'
                    );
                }
            }
            PW_SampleDataPlanReader.PlanObject chapter = plan.objectNamed('PW_Chapter__c');
            Assert.areEqual('list', (String) chapter.nameRule.get('kind'), 'the Name rule comes with the object');
        }
    }

    @IsTest
    static void ordersChildrenAfterTheirParents() {
        System.runAs(admin()) {
            String objects =
                '[' +
                objectJson('Contact', '"Account"', 'blank') +
                ',' +
                objectJson('Account', '"PW_Not_In_Plan__c"', 'const') +
                ']';
            PW_SampleDataPlanReader.Plan plan = PW_SampleDataPlanReader.parse(planJson(objects));

            Assert.areEqual('Account', plan.objects[0].apiName, 'the parent comes first');
            Assert.areEqual('Contact', plan.objects[1].apiName, 'the child comes after its parent');
            Assert.areEqual('const', plan.objects[0].fields[0].kind, 'each field keeps its rule');
            Assert.isTrue(plan.objects[0].fields[0].writable, 'a field is writable unless the plan says not');
            Assert.isFalse(plan.objects[0].fields[0].unique, 'a field is not unique unless the plan says so');
            Assert.areEqual(new List<String>{ 'Riverton' }, plan.words.get('towns'), 'the word lists are read');
            Assert.isNull(plan.objectNamed('PW_Missing__c'), 'an object the plan does not name is null');
        }
    }

    @IsTest
    static void refusesAnUnknownRuleKindByName() {
        System.runAs(admin()) {
            String message = refusal(planJson('[' + objectJson('Account', '', 'teleport') + ']'));

            Assert.isTrue(message.contains('teleport'), 'the refusal names the kind: ' + message);
            Assert.isTrue(message.contains('Account.Description'), 'the refusal names the field: ' + message);
        }
    }

    @IsTest
    static void refusesAnObjectTheOrgDoesNotHave() {
        System.runAs(admin()) {
            String message = refusal(planJson('[' + objectJson('PW_No_Such_Object__c', '', 'blank') + ']'));

            Assert.isTrue(message.contains('PW_No_Such_Object__c'), 'the refusal names the object: ' + message);
        }
    }

    @IsTest
    static void refusesAParentLoopAWrongVersionAndAMissingResource() {
        System.runAs(admin()) {
            String parentLoop = refusal(
                planJson(
                    '[' +
                        objectJson('Account', '"Contact"', 'blank') +
                        ',' +
                        objectJson('Contact', '"Account"', 'blank') +
                        ']'
                )
            );
            String version = refusal('{"version":2,"objects":[]}');
            String missing;
            try {
                PW_SampleDataPlanReader.readResource('PW_No_Such_Resource');
            } catch (PW_Exception error) {
                missing = error.getMessage();
            }

            Assert.isTrue(parentLoop.contains('parent loop'), 'a parent loop is refused: ' + parentLoop);
            Assert.isTrue(version.contains('version'), 'another plan version is refused: ' + version);
            Assert.isTrue(missing.contains('PW_No_Such_Resource'), 'a missing resource is refused by name: ' + missing);
        }
    }
}
