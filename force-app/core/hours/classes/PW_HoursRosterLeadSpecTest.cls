/**
 * HRS-013: tests of the shift lead and self check-in operations of HRS-001 (applyLedRosterActions,
 * addLedWalkIn, closeOutLedShift, selfCheckIn), called on the service with a resolved identity, written
 * apart from the code by a separate test writer from the Roster part of score/contracts/hours.yaml, the
 * HRS-001 scenarios in score/acceptance/hrs.feature, and the HRS-001 test plan. The session checks in front
 * of these calls are in PW_HoursRosterGuestSpecTest.
 */
@IsTest(testFor='ApexClass:PW_HoursRosterService, ApexClass:PW_HoursRosterSystem')
private class PW_HoursRosterLeadSpecTest {
    private static PW_IHoursRosterService roster() {
        return PW_HoursServices.roster();
    }

    private static PW_Identity lead(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_LEAD, null);
    }

    private static PW_Identity volunteer(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    // The test runner stands in for the site guest user the portal calls run as.
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void aLeadChecksPeopleInAndMarksNoShowsOnTheirShiftWithinBudget() {
        System.runAs(runner()) {
            Contact lee = PW_HoursSpecData.person('Lee', 'Grant');
            Datetime starts = PW_HoursSpecData.endedStart();
            PW_Shift__c foodSort = PW_HoursSpecData.shift(starts, lee.Id, null);
            Id ana = PW_HoursSpecData.booking(foodSort.Id, PW_HoursSpecData.person('Ana', 'Ruiz').Id, 'Confirmed').Id;
            Id ben = PW_HoursSpecData.booking(foodSort.Id, PW_HoursSpecData.person('Ben', 'Cole').Id, 'Confirmed').Id;
            Test.startTest();
            List<PW_RosterActionResultDto> results = roster()
                .applyLedRosterActions(
                    lead(lee.Id),
                    new List<PW_RosterActionDto>{
                        PW_HoursSpecData.action(ana, 'CheckIn', starts.addMinutes(40)),
                        PW_HoursSpecData.action(ben, 'NoShow', null)
                    }
                );
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(2, results.size(), 'One result per action');
            PW_Assignment__c anaNow = PW_HoursSpecData.reread(ana);
            Assert.areEqual('Checked In', anaNow.PW_Status__c, 'Ana is Checked In');
            Assert.areEqual(starts.addMinutes(40), anaNow.PW_Check_In_Time__c, 'At the time sent');
            Assert.areEqual('No Show', PW_HoursSpecData.reread(ben).PW_Status__c, 'Ben is a No Show');
            Assert.isTrue(queries <= 5, 'Within 5 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 2, 'Within 2 DML statements, took ' + statements);
        }
    }

    @IsTest
    static void aLeadCannotActOnAShiftTheyDoNotLeadOrOnAnIdThatIsNotABooking() {
        System.runAs(runner()) {
            Contact lee = PW_HoursSpecData.person('Lee', 'Grant');
            Contact kim = PW_HoursSpecData.person('Kim', 'Oduya');
            PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), lee.Id, null);
            PW_Shift__c pantry = PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), kim.Id, null);
            Id ana = PW_HoursSpecData.booking(pantry.Id, PW_HoursSpecData.person('Ana', 'Ruiz').Id, 'Confirmed').Id;
            for (Id target : new List<Id>{ ana, kim.Id }) {
                String refused;
                try {
                    roster()
                        .applyLedRosterActions(
                            lead(lee.Id),
                            new List<PW_RosterActionDto>{ PW_HoursSpecData.action(target, 'CheckIn', null) }
                        );
                } catch (PW_Exception e) {
                    refused = e.getLabelKey();
                }
                Assert.areEqual('PW_Error_Hrs_Not_Your_Shift', refused, 'Refused for ' + target);
            }
            Assert.areEqual('Confirmed', PW_HoursSpecData.reread(ana).PW_Status__c, 'Ana is still Confirmed');
        }
    }

    @IsTest
    static void aLeadApplies200RosterActionsInOneCallWithinBudget() {
        System.runAs(runner()) {
            Contact lee = PW_HoursSpecData.person('Lee', 'Grant');
            PW_Shift__c blitz = PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), lee.Id, null);
            List<PW_RosterActionDto> actions = new List<PW_RosterActionDto>();
            for (PW_Assignment__c booking : PW_HoursSpecData.confirmed(blitz.Id, 200)) {
                actions.add(PW_HoursSpecData.action(booking.Id, 'CheckIn', null));
            }
            Test.startTest();
            roster().applyLedRosterActions(lead(lee.Id), actions);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();
            Assert.isTrue(queries <= 5, 'Within 5 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 2, 'Within 2 DML statements, took ' + statements);
            Assert.isTrue(cpu <= 2000, 'Within 2000 ms of CPU, took ' + cpu);
        }
        Assert.areEqual(200, [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c = 'Checked In'], 'All 200');
    }

    private static PW_WalkInRequestDto tia(Id shiftId) {
        PW_WalkInRequestDto request = new PW_WalkInRequestDto();
        request.shiftId = shiftId;
        request.firstName = 'Tia';
        request.lastName = 'Moss';
        request.email = 'tia.moss@example.org';
        return request;
    }

    @IsTest
    static void aLeadAddsAWalkInToTheirShiftWithinBudget() {
        System.runAs(runner()) {
            Contact lee = PW_HoursSpecData.person('Lee', 'Grant');
            PW_Shift__c foodSort = PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), lee.Id, null);
            Test.startTest();
            PW_WalkInResultDto result = roster().addLedWalkIn(lead(lee.Id), tia(foodSort.Id));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.isFalse(result.matchedExisting, 'Tia is new');
            Assert.isTrue(result.waiverNeeded, 'Tia still needs a waiver');
            Assert.areEqual(
                result.contactId,
                [SELECT Id FROM Contact WHERE Email = 'tia.moss@example.org'].Id,
                'A Contact Tia Moss exists'
            );
            PW_Assignment__c booking = PW_HoursSpecData.reread(result.assignmentId);
            Assert.areEqual('Checked In', booking.PW_Status__c, 'Tia is Checked In');
            Assert.areEqual('Walk-In', booking.PW_Source__c, 'Source Walk-In');
            Assert.isTrue(queries <= 10, 'Within 10 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 4, 'Within 4 DML statements, took ' + statements);
        }
    }

    @IsTest
    static void aLeadCannotAddAWalkInToAnotherLeadsShiftOrOneNotToday() {
        System.runAs(runner()) {
            Contact lee = PW_HoursSpecData.person('Lee', 'Grant');
            Contact kim = PW_HoursSpecData.person('Kim', 'Oduya');
            PW_Shift__c pantry = PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), kim.Id, null);
            PW_Shift__c tomorrow = PW_HoursSpecData.shift(
                PW_HoursSpecData.at(PW_HoursSpecData.today().addDays(1), 9 * 60),
                lee.Id,
                null
            );
            Map<Id, String> expected = new Map<Id, String>{
                pantry.Id => 'PW_Error_Hrs_Not_Your_Shift',
                tomorrow.Id => 'PW_Error_Hrs_Shift_Not_Today'
            };
            for (Id shiftId : expected.keySet()) {
                String refused;
                try {
                    roster().addLedWalkIn(lead(lee.Id), tia(shiftId));
                } catch (PW_Exception e) {
                    refused = e.getLabelKey();
                }
                Assert.areEqual(expected.get(shiftId), refused, 'The walk-in is refused');
            }
        }
        Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE Email = 'tia.moss@example.org'], 'No Contact is made');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Assignment__c], 'No Assignment is made');
    }

    @IsTest
    static void aLeadClosesOutTheirShiftWithinBudget() {
        Id shiftId;
        System.runAs(runner()) {
            Contact lee = PW_HoursSpecData.person('Lee', 'Grant');
            Datetime starts = PW_HoursSpecData.endedStart();
            shiftId = PW_HoursSpecData.shift(starts, lee.Id, null).Id;
            Id ana = PW_HoursSpecData.checkedIn(shiftId, PW_HoursSpecData.person('Ana', 'Ruiz').Id, starts).Id;
            Id ben = PW_HoursSpecData.checkedIn(shiftId, PW_HoursSpecData.person('Ben', 'Cole').Id, starts).Id;
            Id dee = PW_HoursSpecData.booking(shiftId, PW_HoursSpecData.person('Dee', 'Shah').Id, 'Confirmed').Id;
            PW_CloseOutRequestDto request = new PW_CloseOutRequestDto();
            request.shiftId = shiftId;
            request.attendedAssignmentIds = new List<Id>{ ana, ben };
            request.noShowAssignmentIds = new List<Id>{ dee };
            request.leftEarly = new List<PW_EarlyLeaveDto>();
            Test.startTest();
            roster().closeOutLedShift(lead(lee.Id), request);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(3.00, PW_HoursSpecData.reread(ana).PW_Hours__c, 'Ana has 3.00 hours');
            Assert.areEqual(3.00, PW_HoursSpecData.reread(ben).PW_Hours__c, 'Ben has 3.00 hours');
            Assert.areEqual('No Show', PW_HoursSpecData.reread(dee).PW_Status__c, 'Dee is a No Show');
            Assert.isTrue(queries <= 6, 'Within 6 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 4, 'Within 4 DML statements, took ' + statements);
        }
        Assert.areEqual('Completed', [SELECT PW_Status__c FROM PW_Shift__c WHERE Id = :shiftId].PW_Status__c, 'Shift');
        Assert.areEqual(
            2,
            [SELECT COUNT() FROM PW_Message__c WHERE PW_Template_Name__c = 'PW_Thank_You' AND PW_Status__c = 'Queued'],
            'A queued PW_Thank_You Message for Ana and for Ben. ' + PW_HoursSpecData.messagesAndErrors()
        );
    }

    @IsTest
    static void aLeadCannotCloseOutAnotherLeadsShift() {
        Id pantryId;
        String refused;
        System.runAs(runner()) {
            Contact lee = PW_HoursSpecData.person('Lee', 'Grant');
            pantryId = PW_HoursSpecData.shift(
                    PW_HoursSpecData.endedStart(),
                    PW_HoursSpecData.person('Kim', 'Oduya').Id,
                    null
                )
                .Id;
            PW_CloseOutRequestDto request = new PW_CloseOutRequestDto();
            request.shiftId = pantryId;
            request.attendedAssignmentIds = new List<Id>();
            request.noShowAssignmentIds = new List<Id>();
            request.leftEarly = new List<PW_EarlyLeaveDto>();
            try {
                roster().closeOutLedShift(lead(lee.Id), request);
            } catch (PW_Exception e) {
                refused = e.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Hrs_Not_Your_Shift', refused, 'Lee cannot close out Kim\'s shift');
        Assert.areEqual('Open', [SELECT PW_Status__c FROM PW_Shift__c WHERE Id = :pantryId].PW_Status__c, 'Unchanged');
    }

    private static PW_SelfCheckInRequestDto scan(String code, Decimal latitude, Decimal longitude) {
        PW_SelfCheckInRequestDto request = new PW_SelfCheckInRequestDto();
        request.shiftCode = code;
        request.latitude = latitude;
        request.longitude = longitude;
        return request;
    }

    private static String selfRefusal(Id contactId, PW_SelfCheckInRequestDto request) {
        try {
            roster().selfCheckIn(volunteer(contactId), request);
        } catch (PW_Exception e) {
            return e.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void aPersonChecksInByScanningInsideTheGeofenceWithinBudget() {
        System.runAs(runner()) {
            PW_Shift__c foodSort = PW_HoursSpecData.shift(
                PW_HoursSpecData.soonStart(),
                null,
                PW_HoursSpecData.warehouse().Id
            );
            Contact ana = PW_HoursSpecData.person('Ana', 'Ruiz');
            Id booking = PW_HoursSpecData.booking(foodSort.Id, ana.Id, 'Confirmed').Id;
            Test.startTest();
            PW_RosterActionResultDto result = roster()
                .selfCheckIn(
                    volunteer(ana.Id),
                    scan(PW_HoursSpecData.CODE, PW_HoursSpecData.LATITUDE + 0.00036, PW_HoursSpecData.LONGITUDE)
                );
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual('Checked In', result.status, 'The answer says Checked In');
            Assert.isNotNull(result.checkedInAt, 'The answer has checkedInAt');
            PW_Assignment__c anaNow = PW_HoursSpecData.reread(booking);
            Assert.areEqual('Checked In', anaNow.PW_Status__c, 'Ana is Checked In');
            Assert.areEqual(result.checkedInAt, anaNow.PW_Check_In_Time__c, 'At the time in the answer');
            Assert.isTrue(queries <= 5, 'Within 5 SOQL queries, took ' + queries);
            Assert.isTrue(statements <= 3, 'Within 3 DML statements, took ' + statements);
        }
    }

    @IsTest
    static void selfCheckInRefusesTwiceBadPointsAWrongCodeAndAShiftThePersonIsNotOn() {
        System.runAs(runner()) {
            PW_Shift__c foodSort = PW_HoursSpecData.shift(
                PW_HoursSpecData.soonStart(),
                null,
                PW_HoursSpecData.warehouse().Id
            );
            Contact ana = PW_HoursSpecData.person('Ana', 'Ruiz');
            Contact dee = PW_HoursSpecData.person('Dee', 'Shah');
            Datetime earlier = Datetime.now().addMinutes(-5);
            Id anaBooking = PW_HoursSpecData.checkedIn(foodSort.Id, ana.Id, earlier).Id;
            Id deeBooking = PW_HoursSpecData.booking(foodSort.Id, dee.Id, 'Confirmed').Id;
            Contact ben = PW_HoursSpecData.person('Ben', 'Cole');
            Decimal lat = PW_HoursSpecData.LATITUDE;
            Decimal lng = PW_HoursSpecData.LONGITUDE;
            String code = PW_HoursSpecData.CODE;
            Assert.areEqual('PW_Error_Hrs_Already_Checked_In', selfRefusal(ana.Id, scan(code, lat, lng)), 'Twice');
            Assert.areEqual(earlier, PW_HoursSpecData.reread(anaBooking).PW_Check_In_Time__c, 'Time unchanged');
            Assert.areEqual(
                PW_Exception.LABEL_VALIDATION,
                selfRefusal(dee.Id, scan(code, 41.88, null)),
                'No longitude'
            );
            Assert.areEqual('PW_Error_Hrs_Bad_Code', selfRefusal(dee.Id, scan('WRONG-000', lat, lng)), 'Wrong code');
            Assert.areEqual('PW_Error_Hrs_Too_Far', selfRefusal(dee.Id, scan(code, lat + 0.018, lng)), '2 km away');
            Assert.areEqual('Confirmed', PW_HoursSpecData.reread(deeBooking).PW_Status__c, 'Dee is still Confirmed');
            Assert.areEqual('PW_Error_Hrs_Bad_Code', selfRefusal(ben.Id, scan(code, lat, lng)), 'Ben is not on it');
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Contact__c = :ben.Id],
                'No Assignment is made for Ben'
            );
        }
    }
}
