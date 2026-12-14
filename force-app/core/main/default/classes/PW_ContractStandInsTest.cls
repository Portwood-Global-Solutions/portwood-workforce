/**
 * Tests PLT-017's stand-ins: the live classes answer every operation their contract interface
 * declares, so a fresh build compiles while some operations wait for their cards. Records come from
 * PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_HoursEntryService, ApexClass:PW_PeopleDirectoryService, ApexClass:PW_ImportSheetsService')
private class PW_ContractStandInsTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    @IsTest
    static void theRegistriesAnswerTheLiveClasses() {
        System.runAs(coordinator()) {
            Assert.isInstanceOfType(PW_HoursServices.entry(), PW_HoursEntryService.class, 'Hours entry is live');
            Assert.isInstanceOfType(
                PW_PeopleServices.directory(),
                PW_PeopleDirectoryService.class,
                'People directory is live'
            );
            Assert.isInstanceOfType(PW_ImportServices.sheets(), PW_ImportSheetsService.class, 'Import sheets is live');
        }
    }

    @IsTest
    static void hoursTotalsWithARangeMatchTheTotalsWithoutOne() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.contact()
                .put('LastName', 'Ruiz')
                .put('PW_Hours_This_Year__c', 12)
                .put('PW_Lifetime_Hours__c', 40)
                .insertOne();
            PW_DateRangeDto range = new PW_DateRangeDto();
            range.startDate = Date.today().addMonths(-1);
            range.endDate = Date.today();
            List<Id> people = new List<Id>{ ana.Id };

            PW_HoursTotalsDto without = PW_HoursServices.entry().getHoursTotals(people, null)[0];
            PW_HoursTotalsDto within = PW_HoursServices.entry().getHoursTotals(people, range)[0];

            Assert.areEqual(JSON.serialize(without), JSON.serialize(within), 'The same totals with a range as without');
            Assert.areEqual(40, within.lifetimeHours, 'The lifetime hours');
            Assert.isNull(within.rangeHours, 'Range hours stay blank until HRS-014');
            Assert.isNull(within.rangeValueOfTime, 'Range value stays blank until HRS-014');
            Assert.isNull(within.rangeShifts, 'Range shifts stay blank until HRS-014');
        }
    }

    @IsTest
    static void operationsNotBuiltYetSayNotImplemented() {
        Map<String, String> refusals = new Map<String, String>();
        System.runAs(coordinator()) {
            for (
                String operation : new List<String>{
                    'Hours.sumHours',
                    'People.findStaffUsers',
                    'Import.getImportBatch',
                    'Import.openStagedBatch'
                }
            ) {
                refusals.put(operation, refusalOf(operation));
            }
        }
        for (String operation : refusals.keySet()) {
            Assert.areEqual(
                PW_ContractSupport.LABEL_NOT_IMPLEMENTED,
                refusals.get(operation),
                operation + ' says it is not built yet'
            );
        }
    }

    private static String refusalOf(String operation) {
        try {
            call(operation);
        } catch (PW_Exception refused) {
            return refused.getLabelKey();
        }
        return null;
    }

    private static void call(String operation) {
        switch on operation {
            when 'Hours.sumHours' {
                PW_HoursServices.entry().sumHours(new PW_HoursSumQueryDto());
            }
            when 'People.findStaffUsers' {
                PW_PeopleServices.directory().findStaffUsers('Le');
            }
            when 'Import.getImportBatch' {
                PW_ImportServices.sheets().getImportBatch(null);
            }
            when else {
                PW_ImportServices.sheets().openStagedBatch(null);
            }
        }
    }
}
