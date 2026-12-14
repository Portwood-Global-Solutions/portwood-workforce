/**
 * HRS-013: tests of the staff roster operations of HRS-001 (applyRosterActions, addWalkIn, closeOutShift),
 * written apart from the code by a separate test writer, from the Roster part of score/contracts/hours.yaml,
 * the HRS-001 scenarios in score/acceptance/hrs.feature, and the HRS-001 test plan. Programs are private, so
 * the coordinator makes the records the coordinator works on. Times are in the org's Default Time Zone.
 */
@IsTest(testFor='ApexClass:PW_HoursRosterService, ApexClass:PW_HoursRosterSelector')
private class PW_HoursRosterStaffSpecTest {
    private static PW_IHoursRosterService roster() {
        return PW_HoursServices.roster();
    }

    private static String refusal(List<PW_RosterActionDto> actions) {
        try {
            roster().applyRosterActions(actions);
        } catch (PW_Exception e) {
            return e.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void staffCheckPeopleInOutAndMarkNoShowsWithinBudget() {
        User coordinator = PW_HoursSpecData.coordinator();
        System.runAs(coordinator) {
            Datetime starts = PW_HoursSpecData.endedStart();
            PW_Shift__c foodSort = PW_HoursSpecData.shift(starts, null, PW_HoursSpecData.warehouse().Id);
            Id ana = PW_HoursSpecData.checkedIn(foodSort.Id, PW_HoursSpecData.person('Ana', 'Ruiz').Id, starts).Id;
            Id ben = PW_HoursSpecData.booking(foodSort.Id, PW_HoursSpecData.person('Ben', 'Cole').Id, 'Confirmed').Id;
            Id dee = PW_HoursSpecData.booking(foodSort.Id, PW_HoursSpecData.person('Dee', 'Shah').Id, 'Confirmed').Id;
            Test.startTest();
            List<PW_RosterActionResultDto> results = roster()
                .applyRosterActions(
                    new List<PW_RosterActionDto>{
                        PW_HoursSpecData.action(ben, 'CheckIn', starts.addMinutes(5)),
                        PW_HoursSpecData.action(ana, 'CheckOut', starts.addHours(3)),
                        PW_HoursSpecData.action(dee, 'NoShow', null)
                    }
                );
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer queued = Limits.getQueueableJobs();
            Test.stopTest();
            Assert.areEqual(3, results.size(), 'One result per action');
            for (PW_RosterActionResultDto result : results) {
                Assert.isNull(result.errorKey, 'No action is refused: ' + result.errorKey);
            }
            PW_Assignment__c benNow = PW_HoursSpecData.reread(ben);
            Assert.areEqual('Checked In', benNow.PW_Status__c, 'Ben is Checked In');
            Assert.areEqual(starts.addMinutes(5), benNow.PW_Check_In_Time__c, 'Ben checked in at the time sent');
            PW_Assignment__c anaNow = PW_HoursSpecData.reread(ana);
            Assert.areEqual('Completed', anaNow.PW_Status__c, 'Ana is Completed');
            Assert.areEqual(starts.addHours(3), anaNow.PW_Check_Out_Time__c, 'Ana checked out at the time sent');
            Assert.areEqual(3.00, anaNow.PW_Hours__c, 'Ana has 3.00 hours');
            Assert.areEqual('No Show', PW_HoursSpecData.reread(dee).PW_Status__c, 'Dee is a No Show');
            Assert.isTrue(queued >= 1, 'Waitlist.promoteNext is queued for the spot Dee left');
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 2, 'Within 2 DML statements, took ' + statements);
        }
    }

    @IsTest
    static void checkingOutSomeoneNotCheckedInIsRefusedForThatPerson() {
        System.runAs(PW_HoursSpecData.coordinator()) {
            Datetime starts = PW_HoursSpecData.endedStart();
            PW_Shift__c foodSort = PW_HoursSpecData.shift(starts, null, null);
            Id ben = PW_HoursSpecData.booking(foodSort.Id, PW_HoursSpecData.person('Ben', 'Cole').Id, 'Confirmed').Id;
            List<PW_RosterActionResultDto> results = roster()
                .applyRosterActions(
                    new List<PW_RosterActionDto>{ PW_HoursSpecData.action(ben, 'CheckOut', starts.addHours(3)) }
                );
            Assert.areEqual('PW_Error_Hrs_Not_Checked_In', results[0].errorKey, 'Check this person in first');
            PW_Assignment__c benNow = PW_HoursSpecData.reread(ben);
            Assert.areEqual('Confirmed', benNow.PW_Status__c, 'Ben is still Confirmed');
            Assert.isNull(benNow.PW_Check_Out_Time__c, 'Ben has no Check-Out Time');
        }
    }

    @IsTest
    static void aShiftThatIsNotTodayIsRefusedForThatPerson() {
        System.runAs(PW_HoursSpecData.coordinator()) {
            PW_Shift__c sunday = PW_HoursSpecData.shift(
                PW_HoursSpecData.at(PW_HoursSpecData.today().addDays(1), 9 * 60),
                null,
                null
            );
            Id ana = PW_HoursSpecData.booking(sunday.Id, PW_HoursSpecData.person('Ana', 'Ruiz').Id, 'Confirmed').Id;
            List<PW_RosterActionResultDto> results = roster()
                .applyRosterActions(new List<PW_RosterActionDto>{ PW_HoursSpecData.action(ana, 'CheckIn', null) });
            Assert.areEqual('PW_Error_Hrs_Shift_Not_Today', results[0].errorKey, 'This shift is not today');
            PW_Assignment__c anaNow = PW_HoursSpecData.reread(ana);
            Assert.areEqual('Confirmed', anaNow.PW_Status__c, 'Ana is still Confirmed');
            Assert.isNull(anaNow.PW_Check_In_Time__c, 'Ana has no Check-In Time');
        }
    }

    @IsTest
    static void moreThan200ActionsAreRefusedAndNothingChanges() {
        System.runAs(PW_HoursSpecData.coordinator()) {
            PW_Shift__c blitz = PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), null, null);
            List<PW_RosterActionDto> actions = new List<PW_RosterActionDto>();
            for (PW_Assignment__c booking : PW_HoursSpecData.confirmed(blitz.Id, 201)) {
                actions.add(PW_HoursSpecData.action(booking.Id, 'CheckIn', null));
            }
            Assert.areEqual('PW_Error_Too_Many', refusal(actions), '201 actions are refused');
        }
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c != 'Confirmed'],
            'No Assignment changes'
        );
    }

    @IsTest
    static void aUserWithNoPortwoodAccessChangesNothing() {
        Id ana;
        System.runAs(PW_HoursSpecData.coordinator()) {
            PW_Shift__c foodSort = PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), null, null);
            ana = PW_HoursSpecData.booking(foodSort.Id, PW_HoursSpecData.person('Ana', 'Ruiz').Id, 'Confirmed').Id;
        }
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            try {
                roster()
                    .applyRosterActions(new List<PW_RosterActionDto>{ PW_HoursSpecData.action(ana, 'CheckIn', null) });
            } catch (Exception e) {
                Assert.isNotNull(e.getMessage(), 'Refused: ' + e.getTypeName());
            }
        }
        Assert.areEqual('Confirmed', PW_HoursSpecData.reread(ana).PW_Status__c, 'Ana is still Confirmed');
    }

    @IsTest
    static void staffApply200RosterActionsInOneCallWithinBudget() {
        System.runAs(PW_HoursSpecData.coordinator()) {
            PW_Shift__c blitz = PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), null, null);
            List<PW_RosterActionDto> actions = new List<PW_RosterActionDto>();
            for (PW_Assignment__c booking : PW_HoursSpecData.confirmed(blitz.Id, 200)) {
                actions.add(PW_HoursSpecData.action(booking.Id, 'CheckIn', null));
            }
            Test.startTest();
            roster().applyRosterActions(actions);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();
            Assert.isTrue(queries <= 4, 'Within 4 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 2, 'Within 2 DML statements, took ' + statements);
            Assert.isTrue(cpu <= 2000, 'Within 2000 ms of CPU, took ' + cpu);
        }
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c = 'Checked In'],
            'All 200 are Checked In'
        );
    }

    private static PW_WalkInRequestDto walkIn(Id shiftId, String firstName, String lastName) {
        PW_WalkInRequestDto request = new PW_WalkInRequestDto();
        request.shiftId = shiftId;
        request.firstName = firstName;
        request.lastName = lastName;
        return request;
    }

    @IsTest
    static void walkInsMatchByEmailOrNameAndPhoneAndNewPeopleAreAdded() {
        System.runAs(PW_HoursSpecData.coordinator()) {
            PW_Shift__c foodSort = PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), null, null);
            Contact rosa = PW_HoursSpecData.person('Rosa', 'Diaz');
            PW_TestDataFactoryCompliance.waiverAcceptance()
                .withContact(rosa.Id)
                .withStatus('Valid')
                .withExpiresOn(Date.today().addYears(1))
                .insertOne();
            Contact sam = PW_TestDataFactory.contact()
                .put('FirstName', 'Sam')
                .put('LastName', 'Lee')
                .put('Email', null)
                .put('Phone', '555-0142')
                .insertOne();
            PW_WalkInRequestDto byEmail = walkIn(foodSort.Id, 'Rosa', 'Diaz');
            byEmail.email = 'rosa.diaz@example.org';
            PW_WalkInRequestDto byPhone = walkIn(foodSort.Id, 'Sam', 'Lee');
            byPhone.phone = '555-0142';
            PW_WalkInRequestDto someoneNew = walkIn(foodSort.Id, 'Tia', 'Moss');
            someoneNew.email = 'tia.moss@example.org';
            PW_WalkInResultDto rosaResult = roster().addWalkIn(byEmail);
            PW_WalkInResultDto samResult = roster().addWalkIn(byPhone);
            PW_WalkInResultDto tiaResult = roster().addWalkIn(someoneNew);
            Assert.isTrue(rosaResult.matchedExisting, 'Rosa is matched by email');
            Assert.areEqual(rosa.Id, rosaResult.contactId, 'Rosa keeps her own Contact');
            Assert.isFalse(rosaResult.waiverNeeded, 'Rosa has a current waiver');
            Assert.isTrue(samResult.matchedExisting, 'Sam is matched by name and phone');
            Assert.areEqual(sam.Id, samResult.contactId, 'Sam keeps his own Contact');
            Assert.isTrue(samResult.waiverNeeded, 'Sam still needs a waiver');
            Assert.isFalse(tiaResult.matchedExisting, 'Tia is new');
            assertWalkedIn(new List<PW_WalkInResultDto>{ rosaResult, samResult, tiaResult });
        }
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE Email = 'tia.moss@example.org'], 'Tia Moss is added');
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE LastName = 'Diaz'], 'No second Rosa');
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE LastName = 'Lee'], 'No second Sam');
    }

    private static void assertWalkedIn(List<PW_WalkInResultDto> results) {
        for (PW_WalkInResultDto result : results) {
            PW_Assignment__c booking = PW_HoursSpecData.reread(result.assignmentId);
            Assert.areEqual('Checked In', booking.PW_Status__c, 'A walk-in is Checked In');
            Assert.areEqual('Walk-In', booking.PW_Source__c, 'A walk-in has Source Walk-In');
        }
    }

    @IsTest
    static void aWalkInWithNoLastNameIsRefusedAndNothingIsMade() {
        String refused;
        Integer peopleBefore;
        System.runAs(PW_HoursSpecData.coordinator()) {
            PW_Shift__c foodSort = PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), null, null);
            peopleBefore = [SELECT COUNT() FROM Contact];
            try {
                roster().addWalkIn(walkIn(foodSort.Id, 'Tia', ' '));
            } catch (PW_Exception e) {
                refused = e.getLabelKey();
            }
        }
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, refused, 'A blank last name is refused');
        Assert.areEqual(peopleBefore, [SELECT COUNT() FROM Contact], 'No Contact is made');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Assignment__c], 'No Assignment is made');
    }

    private static PW_CloseOutRequestDto closeOut(Id shiftId, List<Id> attended, List<Id> noShows) {
        PW_CloseOutRequestDto request = new PW_CloseOutRequestDto();
        request.shiftId = shiftId;
        request.attendedAssignmentIds = attended;
        request.noShowAssignmentIds = noShows;
        request.leftEarly = new List<PW_EarlyLeaveDto>();
        return request;
    }

    @IsTest
    static void staffCloseOutAShiftAndQueueThankYous() {
        Id shiftId;
        Id ana;
        Id ben;
        Id dee;
        PW_CloseOutResultDto result;
        System.runAs(PW_HoursSpecData.coordinator()) {
            Datetime starts = PW_HoursSpecData.endedStart();
            shiftId = PW_HoursSpecData.shift(starts, null, null).Id;
            ana = PW_HoursSpecData.checkedIn(shiftId, PW_HoursSpecData.person('Ana', 'Ruiz').Id, starts).Id;
            ben = PW_HoursSpecData.checkedIn(shiftId, PW_HoursSpecData.person('Ben', 'Cole').Id, starts).Id;
            dee = PW_HoursSpecData.booking(shiftId, PW_HoursSpecData.person('Dee', 'Shah').Id, 'Confirmed').Id;
            PW_CloseOutRequestDto request = closeOut(shiftId, new List<Id>{ ana, ben }, new List<Id>{ dee });
            PW_EarlyLeaveDto early = new PW_EarlyLeaveDto();
            early.assignmentId = ben;
            early.leftAt = starts.addHours(2);
            request.leftEarly.add(early);
            request.thankYouNote = 'Thanks for sorting 2 tons of food today!';
            Test.startTest();
            result = roster().closeOutShift(request);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.isTrue(queries <= 5, 'Within 5 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 4, 'Within 4 DML statements, took ' + statements);
        }
        PW_Assignment__c benNow = PW_HoursSpecData.reread(ben);
        Assert.areEqual(3.00, PW_HoursSpecData.reread(ana).PW_Hours__c, 'Ana has 3.00 hours');
        Assert.areEqual('Completed', benNow.PW_Status__c, 'Ben is Completed');
        Assert.isTrue(benNow.PW_Left_Early__c, 'Ben left early');
        Assert.areEqual(2.00, benNow.PW_Hours__c, 'Ben has 2.00 hours');
        Assert.areEqual('No Show', PW_HoursSpecData.reread(dee).PW_Status__c, 'Dee is a No Show');
        Assert.areEqual('Completed', [SELECT PW_Status__c FROM PW_Shift__c WHERE Id = :shiftId].PW_Status__c, 'Shift');
        Assert.areEqual(2, result.completed, 'completed 2');
        Assert.areEqual(1, result.noShows, 'noShows 1');
        Assert.areEqual(5.00, result.hoursRecorded, 'hoursRecorded 5.00');
        Assert.areEqual(2, result.thankYousQueued, 'thankYousQueued 2');
        Assert.areEqual(
            2,
            [SELECT COUNT() FROM PW_Message__c WHERE PW_Template_Name__c = 'PW_Thank_You' AND PW_Status__c = 'Queued'],
            'A queued PW_Thank_You Message for Ana and for Ben, none for Dee. ' + PW_HoursSpecData.messagesAndErrors()
        );
    }

    @IsTest
    static void closingOutARemovedOrFutureShiftIsRefused() {
        String removed;
        String tomorrow;
        Id futureShift;
        System.runAs(PW_HoursSpecData.coordinator()) {
            PW_Shift__c gone = PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), null, null);
            delete gone;
            try {
                roster().closeOutShift(closeOut(gone.Id, new List<Id>(), new List<Id>()));
            } catch (PW_Exception e) {
                removed = e.getLabelKey();
            }
            futureShift = PW_HoursSpecData.shift(
                    PW_HoursSpecData.at(PW_HoursSpecData.today().addDays(1), 9 * 60),
                    null,
                    null
                )
                .Id;
            try {
                roster().closeOutShift(closeOut(futureShift, new List<Id>(), new List<Id>()));
            } catch (PW_Exception e) {
                tomorrow = e.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Not_Found', removed, 'A removed shift is refused with PW_Error_Not_Found');
        Assert.areEqual('PW_Error_Hrs_Shift_Not_Today', tomorrow, 'Tomorrow\'s shift is refused');
        Assert.areEqual(
            'Open',
            [SELECT PW_Status__c FROM PW_Shift__c WHERE Id = :futureShift].PW_Status__c,
            'Unchanged'
        );
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Message__c], 'No Message is queued');
    }
}
