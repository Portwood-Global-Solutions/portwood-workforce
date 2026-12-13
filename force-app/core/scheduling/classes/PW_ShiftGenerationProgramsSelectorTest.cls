/**
 * Tests for PW_ShiftGenerationProgramsSelector: empty inputs cost no query, and each query returns
 * what the Programs service builds its views from.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationProgramsSelector')
private class PW_ShiftGenerationProgramsSelectorTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void emptyInputsRunNoQuery() {
        System.runAs(runner()) {
            PW_ShiftGenerationProgramsSelector selector = new PW_ShiftGenerationProgramsSelector();
            Test.startTest();
            Assert.isTrue(selector.selectWithRolesById(new Set<Id>()).isEmpty(), 'No programs');
            Assert.isTrue(selector.selectWithRolesById(null).isEmpty(), 'No programs');
            Assert.isTrue(selector.selectActiveRequirementIds(new Set<Id>()).isEmpty(), 'No requirements');
            Assert.isTrue(selector.selectUpcomingShiftTotals(null, Datetime.now()).isEmpty(), 'No totals');
            Assert.isTrue(selector.selectApprovedHourTotals(new Set<Id>()).isEmpty(), 'No totals');
            Assert.areEqual(0, Limits.getQueries(), 'No query runs');
            Test.stopTest();
        }
    }

    @IsTest
    static void readsRolesWithTheirLinksAndTotals() {
        System.runAs(runner()) {
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            PW_Requirement__c requirement = PW_TestDataFactoryCompliance.requirement().insertOne();
            PW_TestDataFactoryCompliance.roleRequirement()
                .withRole(role.Id)
                .withRequirement(requirement.Id)
                .insertOne();
            PW_TestDataFactoryScheduling.shift().withRole(role.Id).withCapacity(4).insertMany(2);
            PW_ShiftGenerationProgramsSelector selector = new PW_ShiftGenerationProgramsSelector();
            Set<Id> programIds = new Set<Id>{ role.PW_Program__c };

            Test.startTest();
            List<PW_Role__c> roles = selector.selectRolesWithLinks(role.PW_Program__c);
            List<AggregateResult> upcoming = selector.selectUpcomingShiftTotals(programIds, Datetime.now());
            List<AggregateResult> hours = selector.selectApprovedHourTotals(programIds);
            Set<Id> active = selector.selectActiveRequirementIds(new Set<Id>{ requirement.Id });
            Test.stopTest();

            Assert.areEqual(1, roles.size(), 'One role');
            Assert.areEqual(requirement.Id, roles[0].PW_Role_Requirements__r[0].PW_Requirement__c, 'Its requirement');
            Assert.areEqual(2, (Integer) upcoming[0].get('shifts'), 'Two upcoming shifts');
            Assert.areEqual(8, ((Decimal) upcoming[0].get('openSpots')).intValue(), 'Eight open spots');
            Assert.areEqual(1, hours.size(), 'One hours row');
            Assert.isTrue(active.contains(requirement.Id), 'The requirement is active');
        }
    }
}
