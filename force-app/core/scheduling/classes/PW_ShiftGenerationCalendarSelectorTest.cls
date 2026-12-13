/**
 * Tests the queries of the Calendar part of the ShiftGeneration service. Every record comes from
 * PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationCalendarSelector')
private class PW_ShiftGenerationCalendarSelectorTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    @IsTest
    static void selectViewsByIdsReadsTheShiftAndItsParents() {
        User runner = coordinator();
        System.runAs(runner) {
            PW_Program__c program = PW_TestDataFactoryPrograms.program().put('Name', 'Food Rescue').insertOne();
            PW_Role__c role = PW_TestDataFactoryPrograms.role()
                .withProgram(program.Id)
                .put('Name', 'Sorter')
                .insertOne();
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().withRole(role.Id).insertOne();
            PW_ShiftGenerationCalendarSelector selector = new PW_ShiftGenerationCalendarSelector();

            List<PW_Shift__c> found = selector.selectViewsByIds(new Set<Id>{ shift.Id });

            Assert.areEqual(1, found.size(), 'The shift is read');
            Assert.areEqual('Sorter', found[0].PW_Role__r.Name, 'Its role is read');
            Assert.areEqual('Food Rescue', found[0].PW_Role__r.PW_Program__r.Name, 'Its program is read');
            Assert.areEqual(0, selector.selectViewsByIds(new Set<Id>()).size(), 'No ids read nothing');
            Assert.areEqual(0, selector.selectViewsByIds(null).size(), 'Null ids read nothing');
        }
    }

    @IsTest
    static void selectCalendarKeepsToTheWindow() {
        User runner = coordinator();
        System.runAs(runner) {
            Datetime now = Datetime.now();
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            PW_Shift__c inside = PW_TestDataFactoryScheduling.shift()
                .withRole(role.Id)
                .withStart(now.addDays(2))
                .withEnd(now.addDays(2).addHours(3))
                .insertOne();
            PW_TestDataFactoryScheduling.shift()
                .withRole(role.Id)
                .withStart(now.addDays(20))
                .withEnd(now.addDays(20).addHours(3))
                .insertOne();
            PW_ShiftGenerationCalendarSelector.CalendarFilter filter = new PW_ShiftGenerationCalendarSelector.CalendarFilter();
            filter.fromAt = now;
            filter.toAt = now.addDays(10);

            List<PW_Shift__c> found = new PW_ShiftGenerationCalendarSelector().selectCalendar(filter);

            Assert.areEqual(1, found.size(), 'Only the shift in the window');
            Assert.areEqual(inside.Id, found[0].Id, 'The shift in the window');
        }
    }
}
