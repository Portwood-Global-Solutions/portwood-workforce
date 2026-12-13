/**
 * Tests for PW_ImpactReportSelector: the period, program, and chapter filters, in user mode.
 */
@IsTest(testFor='ApexClass:PW_ImpactReportSelector')
private class PW_ImpactReportSelectorTest {
    private static Id missingFile() {
        return Id.valueOf(
            ContentDocument.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000AAA'
        );
    }

    @IsTest
    static void filtersByPeriodProgramAndChapter() {
        PW_Chapter__c chapter = (PW_Chapter__c) PW_TestDataFactoryPrograms.chapter().insertOne();
        PW_Program__c inChapter = (PW_Program__c) PW_TestDataFactoryPrograms.program()
            .put('PW_Chapter__c', chapter.Id)
            .insertOne();
        PW_Program__c other = (PW_Program__c) PW_TestDataFactoryPrograms.program().insertOne();
        Date day = Date.newInstance(2026, 5, 10);
        PW_TestDataFactoryScheduling.timeEntry()
            .put('PW_Program__c', inChapter.Id)
            .withDate(day)
            .withStatus('Approved')
            .withHours(2)
            .insertOne();
        PW_TestDataFactoryScheduling.timeEntry()
            .put('PW_Program__c', other.Id)
            .withDate(day)
            .withStatus('Approved')
            .withHours(3)
            .insertOne();
        PW_TestDataFactoryScheduling.timeEntry()
            .put('PW_Program__c', other.Id)
            .withDate(day.addYears(-1))
            .withStatus('Approved')
            .insertOne();
        PW_TestDataFactoryOperations.impactEntry()
            .put('PW_Program__c', inChapter.Id)
            .put('PW_Date__c', day)
            .insertOne();
        User staff = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
        System.runAs(staff) {
            PW_DateRangeDto may = new PW_DateRangeDto();
            may.startDate = Date.newInstance(2026, 5, 1);
            may.endDate = Date.newInstance(2026, 5, 31);
            PW_ImpactReportSelector everything = new PW_ImpactReportSelector(may, new Set<Id>(), null);
            PW_ImpactReportSelector chapterOnly = new PW_ImpactReportSelector(may, new Set<Id>(), chapter.Id);
            PW_ImpactReportSelector programOnly = new PW_ImpactReportSelector(
                first,
                last,
                new Set<Id>{ other.Id },
                null
            );

            Assert.areEqual(2, everything.selectHoursByProgramAndPerson().size(), 'Hours in the period are read');
            Assert.areEqual(2, everything.selectApprovedEntries().size(), 'Entries outside the period are left out');
            Assert.areEqual(1, chapterOnly.selectHoursByProgramAndPerson().size(), 'The chapter filter is kept');
            Assert.areEqual(
                1,
                chapterOnly.selectOutcomesByMetricAndProgram().size(),
                'Outcomes in the chapter are read'
            );
            Assert.areEqual(
                3,
                (Decimal) programOnly.selectHoursByProgramAndPerson()[0].get('hours'),
                'The program filter is kept'
            );
            Assert.areEqual(
                0,
                programOnly.selectOutcomesByMetricAndProgram().size(),
                'Outcomes of other programs are left out'
            );
            Assert.isNull(
                PW_ImpactReportSelector.selectLogoVersionId(missingFile()),
                'A file the user cannot see has no version'
            );
        }
    }
}
