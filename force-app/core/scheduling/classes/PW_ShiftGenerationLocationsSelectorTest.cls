/**
 * Tests for PW_ShiftGenerationLocationsSelector: the order, the chapter filter, and user mode.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationLocationsSelector')
private class PW_ShiftGenerationLocationsSelectorTest {
    @IsTest
    static void readsActiveFirstAndFiltersByChapter() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Id north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne().Id;
            PW_TestDataFactoryPrograms.location()
                .put('Name', 'B Closed')
                .put('PW_Active__c', false)
                .put('PW_Chapter__c', north)
                .insertOne();
            PW_TestDataFactoryPrograms.location()
                .put('Name', 'C Open')
                .put('PW_Active__c', true)
                .put('PW_Chapter__c', north)
                .insertOne();
            PW_TestDataFactoryPrograms.location().put('Name', 'A Elsewhere').put('PW_Active__c', true).insertOne();
            List<PW_Location__c> inNorth = new PW_ShiftGenerationLocationsSelector().selectForPicking(north);
            Assert.areEqual(2, inNorth.size(), 'Only North');
            Assert.areEqual('C Open', inNorth[0].Name, 'Active first');
            Assert.areEqual(
                3,
                new PW_ShiftGenerationLocationsSelector().selectForPicking(null).size(),
                'Every chapter'
            );
        }
    }

    @IsTest
    static void runsInUserMode() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        PW_TestDataFactoryPrograms.location().put('Name', 'Main Warehouse').insertOne();
        System.runAs(nobody) {
            try {
                new PW_ShiftGenerationLocationsSelector().selectForPicking(null);
                Assert.fail('A user who may not read locations is refused');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'User mode refuses the query');
            }
        }
    }
}
