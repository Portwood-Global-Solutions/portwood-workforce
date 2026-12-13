/**
 * Tests for PW_ImpactReportService: the funder impact report, the grant hours export, and the
 * printed report, run as a Portwood Coordinator over data from PW_TestDataFactory. Portwood
 * Settings values come from PW_ImpactReportDocument's test setting.
 */
@IsTest(testFor='ApexClass:PW_ImpactReportService')
private class PW_ImpactReportServiceTest {
    private static final Date FIRST = Date.today().toStartOfMonth().addMonths(-1);
    private static final Date LAST = Date.today().toStartOfMonth().addDays(-1);

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static void useSettings(Decimal rate, Integer smallGroup) {
        PW_ImpactReportDocument.settingsOverride = new PW_Settings__mdt(
            PW_Volunteer_Hour_Value__c = rate,
            PW_Small_Group_Threshold__c = smallGroup,
            PW_Org_Display_Name__c = 'Riverside Food Bank'
        );
    }

    private static PW_ImpactReportQueryDto lastMonth(List<Id> programIds) {
        PW_ImpactReportQueryDto query = new PW_ImpactReportQueryDto();
        query.range = new PW_DateRangeDto();
        query.range.startDate = FIRST;
        query.range.endDate = LAST;
        query.programIds = programIds;
        query.grantName = 'City Hunger Grant';
        return query;
    }

    private static PW_Program__c program(String name) {
        return (PW_Program__c) PW_TestDataFactoryPrograms.program().put('Name', name).insertOne();
    }

    private static void addHours(Id programId, List<Contact> people, Decimal hours) {
        addEntries(
            programId,
            people,
            new Map<SObjectField, Object>{
                PW_Time_Entry__c.PW_Hours__c => hours,
                PW_Time_Entry__c.PW_Status__c => 'Approved'
            }
        );
    }

    private static void addPending(Id programId, Contact person, Decimal hours) {
        addEntries(
            programId,
            new List<Contact>{ person },
            new Map<SObjectField, Object>{
                PW_Time_Entry__c.PW_Hours__c => hours,
                PW_Time_Entry__c.PW_Status__c => 'Pending'
            }
        );
    }

    private static void addEntries(Id programId, List<Contact> people, Map<SObjectField, Object> values) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Time_Entry__c.PW_Contact__c => person.Id,
                    PW_Time_Entry__c.PW_Program__c => programId,
                    PW_Time_Entry__c.PW_Date__c => FIRST.addDays(3)
                }
            );
            rows[rows.size() - 1].putAll(values);
        }
        PW_TestDataFactoryScheduling.timeEntry().insertRows(rows);
    }

    // Each entry is the factory default amount, 100.
    private static void addOutcome(String name, Id programId, Integer entries) {
        PW_Impact_Metric__c metric = (PW_Impact_Metric__c) PW_TestDataFactoryOperations.impactMetric()
            .put('Name', name)
            .put('PW_Program__c', programId)
            .insertOne();
        PW_TestDataFactoryOperations.impactEntry()
            .withImpactMetric(metric.Id)
            .put('PW_Program__c', programId)
            .put('PW_Date__c', FIRST.addDays(5))
            .insertMany(entries);
    }

    private static PW_ImpactRowDto rowFor(PW_ImpactReportDto report, String metricName) {
        for (PW_ImpactRowDto row : report.rows) {
            if (row.metricName == metricName) {
                return row;
            }
        }
        return null;
    }

    private static Integer files() {
        return [SELECT COUNT() FROM ContentVersion WHERE IsLatest = TRUE WITH SYSTEM_MODE];
    }

    @IsTest
    static void reportCountsApprovedHoursAndHidesSmallGroups() {
        useSettings(34.79, 10);
        PW_Program__c pantry = program('Food Pantry');
        PW_Program__c tutoring = program('Tutoring');
        List<Contact> people = PW_TestDataFactory.contact().insertMany(15);
        List<Contact> pantryPeople = new List<Contact>();
        List<Contact> tutors = new List<Contact>();
        for (Integer i = 0; i < people.size(); i++) {
            (i < 12 ? pantryPeople : tutors).add(people[i]);
        }
        addHours(pantry.Id, pantryPeople, 10);
        addPending(pantry.Id, people[0], 5);
        addHours(tutoring.Id, tutors, 4);
        addOutcome('Meals Served', pantry.Id, 10);
        addOutcome('Students Tutored', tutoring.Id, 9);
        User staff = coordinator();
        System.runAs(staff) {
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            Integer dmlBefore = Limits.getDmlStatements();
            PW_ImpactReportDto report = PW_ImpactServices.report()
                .getImpactReport(lastMonth(new List<Id>{ pantry.Id, tutoring.Id }));
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements() - dmlBefore;
            Test.stopTest();

            Assert.areEqual(132, report.hours, 'Only approved hours count');
            Assert.areEqual(34.79, report.hourlyRate, 'The rate comes from Portwood Settings');
            Assert.areEqual(4592.28, report.valueOfTime, 'Hours times the rate, to the cent');
            Assert.areEqual(15, report.unduplicatedVolunteers, 'Each volunteer counts once');
            Assert.areEqual(1000, rowFor(report, 'Meals Served').value, 'The pantry outcome is shown');
            Assert.isFalse(rowFor(report, 'Meals Served').suppressed, '12 volunteers is not a small group');
            Assert.areEqual('Food Pantry', rowFor(report, 'Meals Served').programName, 'The row names its program');
            Assert.isTrue(rowFor(report, 'Students Tutored').suppressed, '3 volunteers is a small group');
            Assert.isNull(rowFor(report, 'Students Tutored').value, 'A hidden row shows no value');
            Assert.areEqual(1, report.suppressedGroups, 'One group is hidden');
            Assert.isTrue(queries <= 6, 'getImpactReport should stay within 6 SOQL queries, used ' + queries);
            Assert.areEqual(0, dml, 'getImpactReport changes nothing');
        }
    }

    @IsTest
    static void reportIsRefusedForABadPeriod() {
        User staff = coordinator();
        System.runAs(staff) {
            PW_ImpactReportQueryDto reversed = lastMonth(new List<Id>());
            reversed.range.startDate = Date.newInstance(2027, 3, 31);
            reversed.range.endDate = Date.newInstance(2027, 3, 1);
            PW_ImpactReportQueryDto longGrant = lastMonth(null);
            longGrant.grantName = 'x'.repeat(121);
            for (
                PW_ImpactReportQueryDto query : new List<PW_ImpactReportQueryDto>{
                    reversed,
                    longGrant,
                    new PW_ImpactReportQueryDto(),
                    null
                }
            ) {
                try {
                    PW_ImpactServices.report().getImpactReport(query);
                    Assert.fail('The period should be refused');
                } catch (PW_Exception error) {
                    Assert.areEqual(
                        PW_Exception.LABEL_VALIDATION,
                        error.getLabelKey(),
                        'The refusal is a validation error'
                    );
                }
            }
        }
    }

    @IsTest
    static void reportOver200EntriesStaysInBudget() {
        useSettings(30, 1);
        PW_Program__c pantry = program('Food Pantry');
        List<Contact> people = PW_TestDataFactory.contact().insertMany(200);
        addHours(pantry.Id, people, 1.5);
        addOutcome('Meals Served', pantry.Id, 200);
        User staff = coordinator();
        System.runAs(staff) {
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            PW_ImpactReportDto report = PW_ImpactServices.report()
                .getImpactReport(lastMonth(new List<Id>{ pantry.Id }));
            Integer queries = Limits.getQueries() - queriesBefore;
            Test.stopTest();

            Assert.areEqual(300, report.hours, 'All 200 time entries are added up');
            Assert.areEqual(20000, rowFor(report, 'Meals Served').value, 'All 200 impact entries are added up');
            Assert.isTrue(queries <= 6, 'getImpactReport should stay within 6 SOQL queries, used ' + queries);
        }
    }

    @IsTest
    static void aUserWithNoPortwoodAccessIsRefused() {
        useSettings(30, 1);
        PW_Program__c pantry = program('Food Pantry');
        addHours(pantry.Id, PW_TestDataFactory.contact().insertMany(2), 3);
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            try {
                PW_ImpactServices.report().getImpactReport(lastMonth(new List<Id>{ pantry.Id }));
                Assert.fail('A user with no Portwood access should be refused');
            } catch (PW_Exception error) {
                Assert.areEqual(
                    PW_Exception.LABEL_NOT_AUTHORIZED,
                    error.getLabelKey(),
                    'The refusal is not authorized'
                );
            }
            try {
                PW_ImpactServices.report().exportHoursCsv(lastMonth(new List<Id>{ pantry.Id }));
                Assert.fail('A user with no Portwood access should get no export');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'The export is refused');
            }
        }
    }

    @IsTest
    static void exportHasOneLinePerApprovedEntry() {
        useSettings(34.79, 1);
        PW_Program__c pantry = program('Food Pantry');
        Contact ana = (Contact) PW_TestDataFactory.contact()
            .put('FirstName', 'Ana')
            .put('LastName', 'Ruiz')
            .insertOne();
        Contact ben = (Contact) PW_TestDataFactory.contact()
            .put('FirstName', 'Ben')
            .put('LastName', 'Cole')
            .insertOne();
        Contact cara = (Contact) PW_TestDataFactory.contact()
            .put('FirstName', 'Cara')
            .put('LastName', 'Diaz')
            .insertOne();
        addHours(pantry.Id, new List<Contact>{ ana }, 4);
        addHours(pantry.Id, new List<Contact>{ ben }, 2.5);
        addHours(pantry.Id, new List<Contact>{ ana }, 1);
        addPending(pantry.Id, cara, 3);
        User staff = coordinator();
        System.runAs(staff) {
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            PW_FileLinkDto link = PW_ImpactServices.report().exportHoursCsv(lastMonth(new List<Id>{ pantry.Id }));
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.isTrue(link.fileName.endsWith('.csv'), 'The file is a CSV');
            String csv = [SELECT VersionData FROM ContentVersion WHERE Id = :link.contentVersionId WITH SYSTEM_MODE]
                .VersionData.toString();
            List<String> lines = csv.trim().split('\r\n');
            String day = String.valueOf(FIRST.addDays(3));
            Assert.areEqual('Volunteer,Date,Program,Hours,Value', lines[0], 'The header names each column');
            Assert.areEqual('Ana Ruiz,' + day + ',Food Pantry,4,139.16', lines[1], 'Ana 4 hours');
            Assert.areEqual(
                'Ben Cole,' + day + ',Food Pantry,2.5,86.98',
                lines[2],
                'Ben 2.5 hours, rounded to the cent'
            );
            Assert.areEqual('Ana Ruiz,' + day + ',Food Pantry,1,34.79', lines[3], 'Ana 1 hour');
            Assert.areEqual(4, lines.size(), 'Pending hours are left out');
            Assert.isTrue(queries <= 4, 'exportHoursCsv should stay within 4 SOQL queries, used ' + queries);
            Assert.areEqual(1, dml, 'exportHoursCsv saves one file');
        }
    }

    @IsTest
    static void printsAPdfNativelyAndRefusesWordWithoutAProvider() {
        useSettings(34.79, 1);
        PW_Program__c pantry = program('Food Pantry');
        addHours(pantry.Id, PW_TestDataFactory.contact().insertMany(2), 3);
        addOutcome('Meals Served', pantry.Id, 2);
        PW_ImpactReportDocument.providerOverride = '';
        User staff = coordinator();
        System.runAs(staff) {
            Test.startTest();
            Integer queriesBefore = Limits.getQueries();
            PW_FileLinkDto pdf = PW_ImpactServices.report()
                .generateFunderDocument(lastMonth(new List<Id>{ pantry.Id }), 'Pdf');
            Integer queries = Limits.getQueries() - queriesBefore;
            Integer dml = Limits.getDmlStatements();
            Integer filesBefore = files();
            try {
                PW_ImpactServices.report().generateFunderDocument(lastMonth(new List<Id>{ pantry.Id }), 'Word');
                Assert.fail('Word needs a document provider');
            } catch (PW_Exception error) {
                Assert.areEqual(
                    'PW_Error_Rec_No_Document_Provider',
                    error.getLabelKey(),
                    'The refusal names the missing provider'
                );
            }
            Test.stopTest();

            Assert.isTrue(pdf.fileName.endsWith('.pdf'), 'The file is a PDF');
            Assert.isTrue(pdf.downloadUrl.endsWith(pdf.contentVersionId), 'The link downloads the file');
            Assert.isTrue(queries <= 7, 'generateFunderDocument should stay within 7 SOQL queries, used ' + queries);
            Assert.areEqual(1, dml, 'generateFunderDocument saves one file');
            Assert.areEqual(filesBefore, files(), 'No file is saved for the refused Word document');
        }
    }

    @IsTest
    static void printsCsvRowsAndRefusesAnUnknownFormat() {
        useSettings(10, 1);
        PW_Program__c pantry = program('Food Pantry');
        addHours(pantry.Id, PW_TestDataFactory.contact().insertMany(1), 3);
        addOutcome('Meals, Hot', pantry.Id, 1);
        User staff = coordinator();
        System.runAs(staff) {
            PW_FileLinkDto csv = PW_ImpactServices.report()
                .generateFunderDocument(lastMonth(new List<Id>{ pantry.Id }), 'Csv');
            String body = [SELECT VersionData FROM ContentVersion WHERE Id = :csv.contentVersionId WITH SYSTEM_MODE]
                .VersionData.toString();
            Assert.isTrue(body.contains('"Meals, Hot",Food Pantry,100'), 'A cell with a comma is quoted: ' + body);
            try {
                PW_ImpactServices.report().generateFunderDocument(lastMonth(null), 'Html');
                Assert.fail('Html is not a format');
            } catch (PW_Exception error) {
                Assert.areEqual(PW_Exception.LABEL_VALIDATION, error.getLabelKey(), 'The format is refused');
            }
        }
    }
}
