/**
 * Tests for PW_ShiftGenerationOpeningsSystem: the portal's system-mode read works for a user with
 * no Portwood access and returns only open, public shifts.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationOpeningsSystem')
private class PW_ShiftGenerationOpeningsSystemTest {
    // An Open shift for 3 people in two days, with this visibility.
    private static Map<SObjectField, Object> shiftRow(Id roleId, String visibility) {
        Datetime soon = Datetime.now().addDays(2);
        return new Map<SObjectField, Object>{
            PW_Shift__c.PW_Role__c => roleId,
            PW_Shift__c.PW_Start__c => soon,
            PW_Shift__c.PW_End__c => soon.addHours(2),
            PW_Shift__c.PW_Status__c => 'Open',
            PW_Shift__c.PW_Capacity__c => 3,
            PW_Shift__c.PW_Visibility__c => visibility
        };
    }

    @IsTest
    static void aUserWithNoAccessReadsOnlyOpenPublicShifts() {
        PW_Program__c program = PW_TestDataFactoryPrograms.program()
            .put('PW_Status__c', 'Active')
            .put('PW_Visibility__c', 'Public')
            .insertOne();
        PW_Role__c role = PW_TestDataFactoryPrograms.role()
            .withProgram(program.Id)
            .put('PW_Status__c', 'Active')
            .put('PW_Visibility__c', 'Public')
            .insertOne();
        List<PW_Shift__c> shifts = PW_TestDataFactoryScheduling.shift()
            .insertRows(
                new List<Map<SObjectField, Object>>{ shiftRow(role.Id, 'Public'), shiftRow(role.Id, 'Invite Only') }
            );
        PW_ShiftGenerationOpeningsSelector.Filter filter = new PW_ShiftGenerationOpeningsSelector.Filter();
        filter.fromTime = Datetime.now();
        filter.toTime = Datetime.now().addDays(60);
        filter.programIds.add(program.Id);
        PW_ShiftGenerationOpeningsSelector.Filter otherProgram = filter.clone();
        otherProgram.programIds = new Set<Id>{ role.Id };

        List<PW_Shift__c> read;
        List<PW_Shift__c> none;
        System.runAs(PW_TestDataFactory.user().insertOne()) {
            Test.startTest();
            PW_ShiftGenerationOpeningsSystem reader = new PW_ShiftGenerationOpeningsSystem();
            read = reader.selectOpenPublic(filter);
            none = reader.selectOpenPublic(otherProgram);
            Test.stopTest();
        }
        Assert.areEqual(1, read.size(), 'Only the public shift is read');
        Assert.areEqual(shifts[0].Id, read[0].Id, 'The public shift is read');
        Assert.isTrue(none.isEmpty(), 'A program filter that matches nothing reads nothing');
    }
}
