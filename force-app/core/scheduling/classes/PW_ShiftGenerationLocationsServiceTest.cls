/**
 * Tests for PW_ShiftGenerationLocationsService against the SHF-009 scenarios in
 * score/acceptance/shf.feature.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationLocationsService, ApexClass:PW_ShiftGenerationLocationsSelector')
private class PW_ShiftGenerationLocationsServiceTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static PW_Location__c place(String name, Boolean active, Id chapterId) {
        return PW_TestDataFactoryPrograms.location()
            .put('Name', name)
            .put('PW_Active__c', active)
            .put('PW_Chapter__c', chapterId)
            .insertOne();
    }

    private static List<String> names(List<PW_LocationSummaryDto> places) {
        List<String> found = new List<String>();
        for (PW_LocationSummaryDto one : places) {
            found.add(one.name);
        }
        return found;
    }

    @IsTest
    static void listsActiveLocationsFirstAndThenByName() {
        User staff = coordinator();
        place('Main Warehouse', true, null);
        place('Old Warehouse', false, null);
        place('Eastside Pantry', true, null);
        System.runAs(staff) {
            Test.startTest();
            List<PW_LocationSummaryDto> places = PW_ShiftGenerationServices.locations().listLocations(null);
            Test.stopTest();
            Assert.areEqual(
                new List<String>{ 'Eastside Pantry', 'Main Warehouse', 'Old Warehouse' },
                names(places),
                'Active first, then by name'
            );
            Assert.isTrue(places[0].active, 'Eastside Pantry is active');
            Assert.isTrue(places[1].active, 'Main Warehouse is active');
            Assert.isFalse(places[2].active, 'Old Warehouse is marked inactive');
            Assert.isNotNull(places[0].locationId, 'The location Id comes back');
            Assert.areEqual(
                new Set<String>{ 'locationId', 'name', 'active' },
                ((Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(places[0]))).keySet(),
                'Only the allow-listed fields'
            );
        }
    }

    @IsTest
    static void filtersToOneChapter() {
        User staff = coordinator();
        Id north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne().Id;
        Id south = PW_TestDataFactoryPrograms.chapter().put('Name', 'South').insertOne().Id;
        place('North Pantry', true, north);
        place('South Pantry', true, south);
        System.runAs(staff) {
            Assert.areEqual(
                new List<String>{ 'North Pantry' },
                names(PW_ShiftGenerationServices.locations().listLocations(north)),
                'Only North'
            );
            Assert.areEqual(
                2,
                PW_ShiftGenerationServices.locations().listLocations(null).size(),
                'Blank lists every chapter'
            );
        }
    }

    @IsTest
    static void aChapterWithNoLocationsGivesAnEmptyList() {
        User staff = coordinator();
        place('Main Warehouse', true, null);
        Id empty = PW_TestDataFactoryPrograms.chapter().put('Name', 'Empty').insertOne().Id;
        System.runAs(staff) {
            Assert.isTrue(
                PW_ShiftGenerationServices.locations().listLocations(empty).isEmpty(),
                'No locations, no error'
            );
            Assert.isTrue(
                PW_ShiftGenerationServices.locations()
                    .listLocations(
                        PW_Chapter__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED)
                            .getKeyPrefix()
                            .rightPad(15, '0')
                    )
                    .isEmpty(),
                'An Id that matches no chapter gives an empty list'
            );
        }
    }

    @IsTest
    static void aUserWithNoStaffAccessSeesNoLocations() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        place('Main Warehouse', true, null);
        System.runAs(nobody) {
            Assert.isTrue(
                PW_ShiftGenerationServices.locations().listLocations(null).isEmpty(),
                'No access, no locations'
            );
        }
    }

    @IsTest
    static void listing200LocationsStaysWithinBudget() {
        User staff = coordinator();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Location__c.Name => 'Place ' + String.valueOf(i).leftPad(3, '0'),
                    PW_Location__c.PW_Active__c => true
                }
            );
        }
        PW_TestDataFactoryPrograms.location().insertRows(rows);
        System.runAs(staff) {
            Test.startTest();
            List<PW_LocationSummaryDto> places = PW_ShiftGenerationServices.locations().listLocations(null);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(200, places.size(), 'All 200 locations');
            Assert.areEqual('Place 000', places[0].name, 'Sorted by name');
            Assert.areEqual('Place 199', places[199].name, 'Sorted by name to the end');
            Assert.areEqual(1, queries, 'One SOQL query');
            Assert.areEqual(0, dml, 'No DML');
        }
    }

    @IsTest
    static void theRegistryHandsOutTheService() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Assert.isInstanceOfType(
                PW_ShiftGenerationServices.locations(),
                PW_ShiftGenerationLocationsService.class,
                'The built service, not the stub'
            );
        }
    }

    // SHF-008: tests written apart from the code, from the SHF-009 contract, scenarios, and test plan.

    @IsTest
    static void activeLocationsComeFirstEvenWhenAnInactiveNameSortsEarlier() {
        User staff = coordinator();
        place('Aardvark Depot', false, null);
        place('Zeta Hall', true, null);
        place('Bay Kitchen', true, null);
        System.runAs(staff) {
            List<PW_LocationSummaryDto> places = PW_ShiftGenerationServices.locations().listLocations(null);
            Assert.areEqual(
                new List<String>{ 'Bay Kitchen', 'Zeta Hall', 'Aardvark Depot' },
                names(places),
                'Active ones first, then by name; not by name alone'
            );
            Assert.isFalse(places[2].active, 'The inactive one is marked');
        }
    }

    @IsTest
    static void aChapterListKeepsItsInactiveLocationsMarked() {
        User staff = coordinator();
        Id north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne().Id;
        place('North Annex', false, north);
        place('North Pantry', true, north);
        place('Main Warehouse', true, null);
        System.runAs(staff) {
            List<PW_LocationSummaryDto> places = PW_ShiftGenerationServices.locations().listLocations(north);
            Assert.areEqual(new List<String>{ 'North Pantry', 'North Annex' }, names(places), 'Both, active first');
            Assert.isTrue(places[0].active, 'North Pantry is active');
            Assert.isFalse(places[1].active, 'North Annex is marked inactive');
        }
    }

    @IsTest
    static void coordinatorsAndChapterCoordinatorsBothSeeLocations() {
        User coordinator = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        User chapterCoordinator = PW_TestDataFactory.user()
            .withPermissionSetGroup('PW_Chapter_Coordinator')
            .insertOne();
        place('Main Warehouse', true, null);
        System.runAs(coordinator) {
            Assert.areEqual(
                new List<String>{ 'Main Warehouse' },
                names(PW_ShiftGenerationServices.locations().listLocations(null)),
                'The Coordinator group sees it'
            );
        }
        System.runAs(chapterCoordinator) {
            Assert.areEqual(
                new List<String>{ 'Main Warehouse' },
                names(PW_ShiftGenerationServices.locations().listLocations(null)),
                'The Chapter Coordinator group sees it'
            );
        }
    }

    @IsTest
    static void listingStaysWithinItsCpuAndRowBudget() {
        User staff = coordinator();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < 200; i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Location__c.Name => 'Place ' + String.valueOf(i).leftPad(3, '0'),
                    PW_Location__c.PW_Active__c => Math.mod(i, 2) == 0
                }
            );
        }
        PW_TestDataFactoryPrograms.location().insertRows(rows);
        System.runAs(staff) {
            Test.startTest();
            Integer cpuBefore = Limits.getCpuTime();
            List<PW_LocationSummaryDto> places = PW_ShiftGenerationServices.locations().listLocations(null);
            Integer cpu = Limits.getCpuTime() - cpuBefore;
            Integer queryRows = Limits.getQueryRows();
            Test.stopTest();
            Assert.areEqual(200, places.size(), 'All 200');
            Assert.isTrue(places[99].active && !places[100].active, 'The 100 active ones come first');
            Assert.areEqual('Place 000', places[0].name, 'Active ones by name');
            Assert.areEqual('Place 001', places[100].name, 'Then inactive ones by name');
            Assert.isTrue(cpu < 1000, 'Within 1000 ms of CPU: ' + cpu);
            Assert.isTrue(queryRows <= 2000, 'Within 2000 rows: ' + queryRows);
        }
    }
}
