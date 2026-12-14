// The partner report: Groups.getPartnerReport, hours by company and the matching amount each owes.
@IsTest(testFor='ApexClass:PW_GroupsTeamDaysService, ApexClass:PW_GroupsTeamDaysReport')
private class PW_GroupsTeamDaysReportTest {
    private static final PW_GroupsTeamDaysService SERVICE = new PW_GroupsTeamDaysService();

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_DateRangeDto thisMonth() {
        PW_DateRangeDto range = new PW_DateRangeDto();
        range.startDate = Date.today().toStartOfMonth();
        range.endDate = range.startDate.addMonths(1).addDays(-1);
        return range;
    }

    private static Account partner(String name, Decimal rate, Decimal cap) {
        return PW_TestDataFactory.account()
            .put('Name', name)
            .put('PW_Is_Corporate_Partner__c', true)
            .put('PW_Matching_Rate__c', rate)
            .put('PW_Annual_Match_Cap__c', cap)
            .insertOne();
    }

    // One person of the company per entry, each with one Time Entry of those hours this month.
    private static void hoursOf(Id accountId, List<Decimal> hours, String status) {
        List<Contact> people = PW_TestDataFactory.contact().put('AccountId', accountId).insertMany(hours.size());
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < hours.size(); i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Time_Entry__c.PW_Contact__c => people[i].Id,
                    PW_Time_Entry__c.PW_Hours__c => hours[i],
                    PW_Time_Entry__c.PW_Status__c => status,
                    PW_Time_Entry__c.PW_Date__c => Date.today().toStartOfMonth()
                }
            );
        }
        PW_TestDataFactoryScheduling.timeEntry().insertRows(rows);
    }

    private static PW_PartnerReportRowDto rowFor(List<PW_PartnerReportRowDto> rows, String companyName) {
        for (PW_PartnerReportRowDto row : rows) {
            if (row.companyName == companyName) {
                return row;
            }
        }
        Assert.fail('The report should have a row for ' + companyName);
        return null;
    }

    // The label key a range is refused with, or null when the report runs.
    private static String refusalOf(PW_DateRangeDto range) {
        try {
            SERVICE.getPartnerReport(range);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void hoursByCompanyAndTheMatchingAmountEachOwes() {
        List<PW_PartnerReportRowDto> rows;
        Integer queries;
        System.runAs(coordinator()) {
            Account acme = partner('Acme Logistics', 10, null);
            hoursOf(acme.Id, new List<Decimal>{ 4, 6, 10 }, 'Approved');
            hoursOf(acme.Id, new List<Decimal>{ 5 }, 'Pending');
            Account harbor = partner('Harbor Credit Union', 5, null);
            hoursOf(harbor.Id, new List<Decimal>{ 8 }, 'Approved');
            Account corner = PW_TestDataFactory.account().put('Name', 'Corner Store').insertOne();
            hoursOf(corner.Id, new List<Decimal>{ 3 }, 'Approved');
            Test.startTest();
            rows = SERVICE.getPartnerReport(thisMonth());
            queries = Limits.getQueries();
            Test.stopTest();
        }
        Assert.isTrue(queries <= 3, 'getPartnerReport should stay within 3 SOQL queries, used ' + queries);
        Assert.areEqual(2, rows.size(), 'Only corporate partners with hours are listed');
        Assert.areEqual('Acme Logistics', rows[0].companyName, 'Rows are sorted by company name');
        PW_PartnerReportRowDto acmeRow = rowFor(rows, 'Acme Logistics');
        Assert.areEqual(3, acmeRow.volunteers, 'Acme volunteers');
        Assert.areEqual(20, acmeRow.hours, 'Acme hours leave out the pending 5');
        Assert.areEqual(10.00, acmeRow.matchingRate, 'Acme rate');
        Assert.areEqual(200.00, acmeRow.matchingAmount, 'Acme amount');
        PW_PartnerReportRowDto harborRow = rowFor(rows, 'Harbor Credit Union');
        Assert.areEqual(1, harborRow.volunteers, 'Harbor volunteers');
        Assert.areEqual(8, harborRow.hours, 'Harbor hours');
        Assert.areEqual(5.00, harborRow.matchingRate, 'Harbor rate');
        Assert.areEqual(40.00, harborRow.matchingAmount, 'Harbor amount');
    }

    @IsTest
    static void shiftHoursCountAndTheAmountStopsAtTheYearlyLimit() {
        List<PW_PartnerReportRowDto> rows;
        System.runAs(coordinator()) {
            Account acme = partner('Acme Logistics', 10, 150);
            hoursOf(acme.Id, new List<Decimal>{ 12 }, 'Approved');
            Contact worker = PW_TestDataFactory.contact().put('AccountId', acme.Id).insertOne();
            Datetime starts = Datetime.newInstance(Date.today().toStartOfMonth(), Time.newInstance(9, 0, 0, 0));
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .put('PW_Start__c', starts)
                .put('PW_End__c', starts.addHours(8))
                .insertOne();
            PW_TestDataFactoryScheduling.assignment()
                .withShift(shift.Id)
                .withContact(worker.Id)
                .withHours(8)
                .withHoursStatus('Approved')
                .insertOne();
            rows = SERVICE.getPartnerReport(thisMonth());
        }
        Assert.areEqual(1, rows.size(), 'One partner');
        Assert.areEqual(2, rows[0].volunteers, 'People with Time Entries and with shifts both count');
        Assert.areEqual(20, rows[0].hours, 'Shift hours from the Assignment count');
        Assert.areEqual(150.00, rows[0].matchingAmount, 'The amount stops at the yearly match limit');
    }

    @IsTest
    static void aRangeWithoutBothDaysOrBackwardsIsRefused() {
        PW_DateRangeDto backwards = thisMonth();
        backwards.endDate = backwards.startDate.addDays(-1);
        PW_DateRangeDto open = thisMonth();
        open.endDate = null;
        System.runAs(coordinator()) {
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOf(backwards), 'A backwards range is refused');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOf(open), 'A range without an end is refused');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOf(null), 'No range is refused');
        }
    }
}
