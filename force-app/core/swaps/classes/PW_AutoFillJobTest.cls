@IsTest(
    testFor='ApexClass:PW_AutoFillJob, ApexClass:PW_SwapsCoverageService, ApexClass:PW_SwapsCoverageBatch, ApexClass:PW_SwapsCoverageWaves, ApexClass:PW_SwapsCoverageSettings, ApexClass:PW_SwapsCoverageSelector'
)
private class PW_AutoFillJobTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static void turnOn(Boolean enabled) {
        PW_SwapsCoverageSettings.settingsInUse = new PW_Settings__mdt(
            PW_Auto_Fill_Enabled__c = enabled,
            PW_Auto_Fill_Hours__c = 72,
            PW_Coverage_Wave_Size__c = 4
        );
    }

    // Open shifts inside the next 72 hours, and Active volunteers to offer them to.
    private static List<PW_Shift__c> openShiftsSoon(Integer count, Integer people) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < count; index++) {
            Datetime startsAt = Datetime.now().addHours(2).addMinutes(index * 15);
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Shift__c.PW_Start__c => startsAt,
                    PW_Shift__c.PW_End__c => startsAt.addMinutes(30),
                    PW_Shift__c.PW_Capacity__c => 2
                }
            );
        }
        PW_TestDataFactoryPeople.contact().withVolunteerStatus('Active').insertMany(people);
        return PW_TestDataFactoryScheduling.shift().insertRows(rows);
    }

    private static Integer shiftsOffered() {
        Set<String> about = new Set<String>();
        for (PW_Message__c offer : [
            SELECT PW_Related_Record_Id__c
            FROM PW_Message__c
            WHERE PW_Template_Name__c = :PW_SwapsCoverageWaves.OFFER_TEMPLATE
            WITH SYSTEM_MODE
        ]) {
            about.add(offer.PW_Related_Record_Id__c);
        }
        return about.size();
    }

    @IsTest
    static void aBatchOfFiftyShiftsStaysWithinBudget() {
        System.runAs(coordinator()) {
            turnOn(true);
            List<PW_Shift__c> scope = openShiftsSoon(50, 100);
            Test.startTest();
            new PW_AutoFillJob().execute((Database.BatchableContext) null, scope);
            Integer queries = Limits.getQueries();
            Integer saves = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.isTrue(queries <= 14, 'At most 14 queries, used ' + queries);
            Assert.isTrue(saves <= 2, 'At most 2 saves, used ' + saves);
            Assert.isTrue(cpu <= 10000, 'At most 10000 ms of CPU, used ' + cpu);
            Assert.areEqual(50, shiftsOffered(), 'Every shift has an open shift offer');
        }
    }

    @IsTest
    static void runsAsABatchJobEachNightWhileOn() {
        System.runAs(coordinator()) {
            turnOn(true);
            openShiftsSoon(3, 10);
            PW_AutoFillJob job = new PW_AutoFillJob();
            Assert.areEqual('0 0 18 * * ?', job.cronExpression(), 'Nightly at 18:00');
            Test.startTest();
            Database.executeBatch(job, PW_SwapsCoverageSettings.batchSize());
            Test.stopTest();
            Assert.areEqual(3, shiftsOffered(), 'Each open shift was offered');
        }
    }

    @IsTest
    static void doesNothingWhileTurnedOff() {
        System.runAs(coordinator()) {
            turnOn(false);
            List<PW_Shift__c> scope = openShiftsSoon(2, 5);
            Test.startTest();
            new PW_AutoFillJob().execute((SchedulableContext) null);
            new PW_AutoFillJob().execute((Database.BatchableContext) null, scope);
            Test.stopTest();
            Assert.areEqual(0, shiftsOffered(), 'No offer while auto-fill is off');
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM AsyncApexJob WHERE ApexClass.Name = 'PW_AutoFillJob' WITH SYSTEM_MODE],
                'No batch was started'
            );
        }
    }

    @IsTest
    static void warnsOnlyWhenABatchFailed() {
        System.runAs(coordinator()) {
            Assert.isTrue(PW_SwapsCoverageSettings.warnIfFailed('PW_AutoFillJob', 2, 5), 'Two failed batches');
            Assert.isFalse(PW_SwapsCoverageSettings.warnIfFailed('PW_AutoFillJob', 0, 5), 'None failed');
        }
    }

    private static Integer offersSent() {
        return [
            SELECT COUNT()
            FROM PW_Message__c
            WHERE PW_Template_Name__c = :PW_SwapsCoverageWaves.OFFER_TEMPLATE
            WITH SYSTEM_MODE
        ];
    }

    // Runs the job's batches as the platform would, one execute per batch of batchSize shifts,
    // and answers the most offers one batch (one Messaging.sendTemplated call) sent.
    private static Integer runInBatches(List<PW_Shift__c> shifts) {
        Integer size = PW_SwapsCoverageSettings.batchSize();
        Integer largest = 0;
        PW_AutoFillJob job = new PW_AutoFillJob();
        for (Integer first = 0; first < shifts.size(); first += size) {
            List<PW_Shift__c> scope = new List<PW_Shift__c>();
            for (Integer index = first; index < Math.min(first + size, shifts.size()); index++) {
                scope.add(shifts[index]);
            }
            Integer before = offersSent();
            job.execute((Database.BatchableContext) null, scope);
            largest = Math.max(largest, offersSent() - before);
        }
        return largest;
    }

    @IsTest
    static void neverAsksMessagingForMoreThanTwoHundredEmailsInOneCall() {
        System.runAs(coordinator()) {
            PW_SwapsCoverageSettings.settingsInUse = new PW_Settings__mdt(
                PW_Auto_Fill_Enabled__c = true,
                PW_Auto_Fill_Hours__c = 72,
                PW_Coverage_Wave_Size__c = 30
            );
            List<PW_Shift__c> shifts = openShiftsSoon(10, 40);
            Assert.areEqual(6, PW_SwapsCoverageSettings.batchSize(), 'The smaller of 50 and 200 / 30');

            Test.startTest();
            Integer largest = runInBatches(shifts);
            Test.stopTest();

            Assert.isTrue(largest <= 200, 'No call carries more than 200 sends, largest ' + largest);
            Assert.areEqual(180, largest, 'Six shifts of 30 in the first batch');
            Assert.areEqual(10, shiftsOffered(), 'Every shift is offered, the rest in a later batch');
        }
    }

    @IsTest
    static void aShiftWhoseOfferWouldPassTwoHundredWaitsForTheNextRun() {
        System.runAs(coordinator()) {
            PW_SwapsCoverageSettings.settingsInUse = new PW_Settings__mdt(
                PW_Auto_Fill_Enabled__c = true,
                PW_Auto_Fill_Hours__c = 72,
                PW_Coverage_Wave_Size__c = 120
            );
            List<PW_Shift__c> shifts = openShiftsSoon(2, 130);
            Test.startTest();
            new PW_AutoFillJob().execute((Database.BatchableContext) null, shifts);
            Test.stopTest();
            Assert.areEqual(120, offersSent(), 'Two waves of 120 would pass 200, so one waits');
            Assert.areEqual(1, shiftsOffered(), 'The other shift waits for the next run');
        }
    }

    @IsTest
    static void twoHundredShiftsWithFortyHiddenOfferTheOther160() {
        System.runAs(coordinator()) {
            turnOn(true);
            List<PW_Shift__c> shown = openShiftsSoon(160, 10);
            Id hiddenRole = PW_TestDataFactoryPrograms.role()
                .withProgram(PW_TestDataFactoryPrograms.program().put('PW_Show_On_Portal__c', false).insertOne().Id)
                .insertOne()
                .Id;
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < 40; index++) {
                Datetime startsAt = Datetime.now().addHours(3).addMinutes(index * 15);
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Shift__c.PW_Role__c => hiddenRole,
                        PW_Shift__c.PW_Start__c => startsAt,
                        PW_Shift__c.PW_End__c => startsAt.addMinutes(30),
                        PW_Shift__c.PW_Capacity__c => 2
                    }
                );
            }
            List<PW_Shift__c> hidden = PW_TestDataFactoryScheduling.shift().insertRows(rows);
            // One hidden shift after every four shown ones, so every batch carries some.
            List<PW_Shift__c> shifts = new List<PW_Shift__c>();
            for (Integer index = 0; index < 40; index++) {
                for (Integer step = 0; step < 4; step++) {
                    shifts.add(shown[index * 4 + step]);
                }
                shifts.add(hidden[index]);
            }

            Test.startTest();
            Integer largest = runInBatches(shifts);
            Test.stopTest();

            Assert.isTrue(largest <= 200, 'No call carries more than 200 sends, largest ' + largest);
            Assert.areEqual(160, shiftsOffered(), 'Every shown shift is offered and no hidden one');
        }
    }

    // A role on a new program, each with the given fields over the factory's (Active, shown, Public).
    private static Id roleUnder(Map<String, Object> programFields, Map<String, Object> roleFields) {
        PW_TestDataFactoryPrograms.ProgramBuilder program = PW_TestDataFactoryPrograms.program();
        for (String field : programFields.keySet()) {
            program.put(field, programFields.get(field));
        }
        PW_TestDataFactoryPrograms.RoleBuilder role = PW_TestDataFactoryPrograms.role()
            .withProgram(program.insertOne().Id);
        for (String field : roleFields.keySet()) {
            role.put(field, roleFields.get(field));
        }
        return role.insertOne().Id;
    }

    // A shift 30 hours out on the role, with room for two.
    private static Id soonOn(Id roleId, String name) {
        return PW_TestDataFactoryScheduling.shift()
            .withRole(roleId)
            .withStart(Datetime.now().addHours(30))
            .withEnd(Datetime.now().addHours(32))
            .withCapacity(2)
            .put('Name', name)
            .insertOne()
            .Id;
    }

    private static Set<Id> offeredShiftIds() {
        Set<Id> about = new Set<Id>();
        for (PW_Message__c offer : [
            SELECT PW_Related_Record_Id__c
            FROM PW_Message__c
            WHERE PW_Template_Name__c = :PW_SwapsCoverageWaves.OFFER_TEMPLATE
            WITH SYSTEM_MODE
        ]) {
            about.add(Id.valueOf(offer.PW_Related_Record_Id__c));
        }
        return about;
    }

    // The shifts the nightly job would batch: what its start query finds.
    private static Set<Id> startIds() {
        Set<Id> found = new Set<Id>();
        Database.QueryLocatorIterator rows = new PW_AutoFillJob().start((Database.BatchableContext) null).iterator();
        while (rows.hasNext()) {
            found.add(rows.next().Id);
        }
        return found;
    }

    @IsTest
    static void autoFillSkipsShiftsThePortalDoesNotShow() {
        System.runAs(coordinator()) {
            turnOn(true);
            Map<String, Object> none = new Map<String, Object>();
            Id sundayPantry = soonOn(roleUnder(none, none), 'Sunday Pantry');
            soonOn(roleUnder(new Map<String, Object>{ 'PW_Show_On_Portal__c' => false }, none), 'Board Prep');
            soonOn(roleUnder(none, new Map<String, Object>{ 'PW_Visibility__c' => 'Invite Only' }), 'Donor Gala');
            Id coatDrive = soonOn(roleUnder(none, none), 'Coat Drive');
            Database.update(new PW_Shift__c(Id = coatDrive, PW_Visibility__c = 'Invite Only'), AccessLevel.SYSTEM_MODE);
            PW_TestDataFactoryPeople.contact().withVolunteerStatus('Active').put('LastName', 'Ruiz').insertOne();
            Assert.areEqual(new Set<Id>{ sundayPantry }, startIds(), 'The job starts on Sunday Pantry only');

            Test.startTest();
            Integer offered = new PW_SwapsCoverageService().runAutoFill(72);
            Integer queries = Limits.getQueries();
            Integer saves = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(1, offered, 'One shift offered');
            Assert.areEqual(new Set<Id>{ sundayPantry }, offeredShiftIds(), 'Only Sunday Pantry is offered');
            Assert.isTrue(queries <= 14, 'At most 14 queries, used ' + queries);
            Assert.isTrue(saves <= 2, 'At most 2 saves, used ' + saves);
        }
    }

    @IsTest
    static void autoFillFollowsSameAsRoleAndSameAsProgram() {
        System.runAs(coordinator()) {
            turnOn(true);
            Map<String, Object> none = new Map<String, Object>();
            Map<String, Object> sameAsProgram = new Map<String, Object>{ 'PW_Visibility__c' => 'Same as Program' };
            Id signedInOnly = soonOn(
                roleUnder(new Map<String, Object>{ 'PW_Visibility__c' => 'Volunteers Only' }, sameAsProgram),
                'Volunteers Only Program'
            );
            soonOn(
                roleUnder(new Map<String, Object>{ 'PW_Visibility__c' => 'Invite Only' }, sameAsProgram),
                'Same as an Invite Only Program'
            );
            soonOn(roleUnder(none, new Map<String, Object>{ 'PW_Show_On_Portal__c' => false }), 'Hidden Role');
            soonOn(roleUnder(new Map<String, Object>{ 'PW_Status__c' => 'Paused' }, none), 'Paused Program');
            Id privateShift = soonOn(roleUnder(none, none), 'Invite Only Shift');
            Database.update(
                new PW_Shift__c(Id = privateShift, PW_Visibility__c = 'Invite Only'),
                AccessLevel.SYSTEM_MODE
            );
            PW_TestDataFactoryPeople.contact().withVolunteerStatus('Active').insertOne();

            Test.startTest();
            Integer offered = new PW_SwapsCoverageService().runAutoFill(72);
            Test.stopTest();

            Assert.areEqual(1, offered, 'Only the shift signed-in volunteers see');
            Assert.areEqual(new Set<Id>{ signedInOnly }, offeredShiftIds(), 'Volunteers Only shows to them');
        }
    }
}
