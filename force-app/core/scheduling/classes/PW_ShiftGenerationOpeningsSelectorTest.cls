/**
 * Tests for PW_ShiftGenerationOpeningsSelector: the open-shift query in user mode, and the query
 * text and binds the portal's system-mode read shares.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationOpeningsSelector')
private class PW_ShiftGenerationOpeningsSelectorTest {
    // An open shift in two days, in a Public role of a program with this status.
    private static PW_Shift__c openShift(String programStatus) {
        PW_Program__c program = PW_TestDataFactoryPrograms.program()
            .put('PW_Status__c', programStatus)
            .put('PW_Visibility__c', 'Public')
            .insertOne();
        PW_Role__c role = PW_TestDataFactoryPrograms.role()
            .withProgram(program.Id)
            .put('PW_Status__c', 'Active')
            .put('PW_Visibility__c', 'Public')
            .insertOne();
        return PW_TestDataFactoryScheduling.shift()
            .withRole(role.Id)
            .withStatus('Open')
            .withCapacity(4)
            .withStart(Datetime.now().addDays(2))
            .withEnd(Datetime.now().addDays(2).addHours(2))
            .insertOne();
    }

    // The next 60 days, every program and chapter.
    private static PW_ShiftGenerationOpeningsSelector.Filter nextSixtyDays() {
        PW_ShiftGenerationOpeningsSelector.Filter filter = new PW_ShiftGenerationOpeningsSelector.Filter();
        filter.fromTime = Datetime.now();
        filter.toTime = Datetime.now().addDays(60);
        return filter;
    }

    @IsTest
    static void staffReadOpenShiftsInUserMode() {
        PW_Shift__c open = openShift('Active');
        openShift('Draft');
        User coordinator = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        List<PW_Shift__c> shifts;
        System.runAs(coordinator) {
            Test.startTest();
            shifts = new PW_ShiftGenerationOpeningsSelector().selectOpen(nextSixtyDays());
            Test.stopTest();
        }
        Assert.areEqual(1, shifts.size(), 'Only the shift in the Active program is open');
        Assert.areEqual(open.Id, shifts[0].Id, 'The open shift is read');
        Assert.areEqual(4, shifts[0].PW_Open_Spots__c, 'Open spots are read');
    }

    @IsTest
    static void userModeRefusesAUserWithNoAccess() {
        openShift('Active');
        Boolean refused = false;
        System.runAs(PW_TestDataFactory.user().insertOne()) {
            Test.startTest();
            try {
                new PW_ShiftGenerationOpeningsSelector().selectOpen(nextSixtyDays());
            } catch (QueryException error) {
                refused = true;
            }
            Test.stopTest();
        }
        Assert.isTrue(refused, 'User mode enforces object access');
    }

    @IsTest
    static void addsOnlyTheFiltersAskedFor() {
        String plain;
        String both;
        Map<String, Object> binds;
        System.runAs(PW_TestDataFactory.user().insertOne()) {
            PW_ShiftGenerationOpeningsSelector.Filter filter = nextSixtyDays();
            plain = PW_ShiftGenerationOpeningsSelector.openShiftQuery(filter);
            filter.programIds.add(UserInfo.getUserId());
            filter.chapterIds.add(UserInfo.getUserId());
            both = PW_ShiftGenerationOpeningsSelector.openShiftQuery(filter);
            binds = PW_ShiftGenerationOpeningsSelector.openShiftBinds(filter);
        }
        Assert.isFalse(plain.contains(':programIds'), 'No program filter unless asked');
        Assert.isFalse(plain.contains(':chapterIds'), 'No chapter filter unless asked');
        Assert.isTrue(both.contains(':programIds') && both.contains(':chapterIds'), 'Both filters when asked');
        Assert.isFalse(both.containsIgnoreCase('Contact'), 'The query reads no person');
        Assert.isFalse(both.containsIgnoreCase('Assignment'), 'The query reads no assignment');
        Assert.areEqual(PW_ShiftGenerationOpeningsSelector.MAX_ROWS, binds.get('maxRows'), 'At most 200 rows');
    }
}
