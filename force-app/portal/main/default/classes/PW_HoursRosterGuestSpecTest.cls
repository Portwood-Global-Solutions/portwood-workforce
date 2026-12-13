/**
 * HRS-013: tests of the portal paths of HRS-001 through PW_GuestHoursResource, with real portal sessions:
 * the session table of "Hours roster refuses a missing, expired, or forged session", the self check-in rate
 * limit, and the answers a signed-in person gets. Written apart from the code by a separate test writer
 * from score/contracts/hours.yaml, score/acceptance/hrs.feature, and the HRS-001 test plan.
 */
@IsTest(testFor='ApexClass:PW_GuestHoursResource')
private class PW_HoursRosterGuestSpecTest {
    private static final List<String> LEAD_OPERATIONS = new List<String>{
        'applyLedRosterActions',
        'addLedWalkIn',
        'closeOutLedShift'
    };

    private static RestResponse post(String operation, Map<String, Object> body) {
        PW_RestTestSupport.prepare('/portwood/v1/hours/' + operation, body);
        PW_GuestHoursResource.handle();
        return RestContext.response;
    }

    // The test runner stands in for the site guest user the portal calls run as.
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Map<String, Object> body(String operation, String session, PW_Assignment__c booking) {
        Id shiftId = booking?.PW_Shift__c;
        Id assignmentId = booking?.Id;
        Map<String, Object> request = new Map<String, Object>{ 'session' => session };
        if (operation == 'applyLedRosterActions') {
            request.put(
                'actions',
                new List<Object>{ new Map<String, Object>{ 'assignmentId' => assignmentId, 'action' => 'CheckIn' } }
            );
        } else if (operation == 'addLedWalkIn') {
            request.put(
                'request',
                new Map<String, Object>{ 'shiftId' => shiftId, 'firstName' => 'Tia', 'lastName' => 'Moss' }
            );
        } else if (operation == 'closeOutLedShift') {
            request.put(
                'request',
                new Map<String, Object>{
                    'shiftId' => shiftId,
                    'attendedAssignmentIds' => new List<Id>(),
                    'noShowAssignmentIds' => new List<Id>{ assignmentId },
                    'leftEarly' => new List<Object>()
                }
            );
        } else {
            request.put('request', new Map<String, Object>{ 'shiftCode' => PW_HoursSpecData.CODE });
        }
        return request;
    }

    private static void assertRefused(RestResponse response, String what) {
        Assert.areEqual(401, response.statusCode, what + ' answers 401');
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, PW_RestTestSupport.labelOf(response), what);
    }

    @IsTest
    static void everyLeadCallAndSelfCheckInRefusesABadSessionAndChangesNothing() {
        System.runAs(runner()) {
            Contact lee = PW_HoursSpecData.person('Lee', 'Grant');
            Contact ana = PW_HoursSpecData.person('Ana', 'Ruiz');
            PW_Shift__c foodSort = PW_HoursSpecData.shift(PW_HoursSpecData.soonStart(), lee.Id, null);
            PW_Assignment__c booking = PW_HoursSpecData.booking(foodSort.Id, ana.Id, 'Confirmed');
            String expired = PW_HoursSpecData.sessionValue('expired');
            String revoked = PW_HoursSpecData.sessionValue('revoked');
            String anaSelf = PW_HoursSpecData.sessionValue('anaself');
            String leeLead = PW_HoursSpecData.sessionValue('leelead');
            PW_Portal_Session__c old = PW_HoursSpecData.session(lee.Id, expired, PW_Identity.MODE_LEAD);
            PW_Portal_Session__c gone = PW_HoursSpecData.session(lee.Id, revoked, PW_Identity.MODE_LEAD);
            update new List<PW_Portal_Session__c>{
                new PW_Portal_Session__c(Id = old.Id, PW_Expires_At__c = Datetime.now().addMinutes(-1)),
                new PW_Portal_Session__c(Id = gone.Id, PW_Revoked__c = true)
            };
            PW_HoursSpecData.session(ana.Id, anaSelf, PW_Identity.MODE_MAGIC_LINK);
            PW_HoursSpecData.session(lee.Id, leeLead, PW_Identity.MODE_LEAD);
            Map<String, String> badLead = new Map<String, String>{
                'no session' => null,
                'a blank session' => '',
                'an expired session' => expired,
                'a revoked session' => revoked,
                'a forged session' => PW_HoursSpecData.sessionValue('forged'),
                'Ana\'s session without the lead scope' => anaSelf
            };
            for (String operation : LEAD_OPERATIONS) {
                for (String name : badLead.keySet()) {
                    assertRefused(
                        post(operation, body(operation, badLead.get(name), booking)),
                        operation + ' with ' + name
                    );
                }
            }
            for (String name : badLead.keySet()) {
                if (badLead.get(name) != anaSelf) {
                    assertRefused(
                        post('selfCheckIn', body('selfCheckIn', badLead.get(name), null)),
                        'selfCheckIn with ' + name
                    );
                }
            }
            assertRefused(
                post('selfCheckIn', body('selfCheckIn', leeLead, null)),
                'selfCheckIn with Lee\'s lead session'
            );
            Assert.areEqual('Confirmed', PW_HoursSpecData.reread(booking.Id).PW_Status__c, 'Ana is still Confirmed');
            Assert.areEqual(
                'Open',
                [SELECT PW_Status__c FROM PW_Shift__c WHERE Id = :foodSort.Id].PW_Status__c,
                'Shift'
            );
        }
        Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE LastName = 'Moss'], 'No walk-in Contact');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Message__c], 'No Message');
    }

    @IsTest
    static void aLeadSessionWorksOnTheLeadsOwnShift() {
        System.runAs(runner()) {
            Contact lee = PW_HoursSpecData.person('Lee', 'Grant');
            PW_Shift__c foodSort = PW_HoursSpecData.shift(PW_HoursSpecData.endedStart(), lee.Id, null);
            PW_Assignment__c booking = PW_HoursSpecData.booking(
                foodSort.Id,
                PW_HoursSpecData.person('Ana', 'Ruiz').Id,
                'Confirmed'
            );
            String leeLead = PW_HoursSpecData.sessionValue('leelead');
            PW_HoursSpecData.session(lee.Id, leeLead, PW_Identity.MODE_LEAD);
            RestResponse response = post('applyLedRosterActions', body('applyLedRosterActions', leeLead, booking));
            Assert.areEqual(200, response.statusCode, 'Lee\'s lead session works: ' + response.responseBody);
            Assert.areEqual('Checked In', PW_HoursSpecData.reread(booking.Id).PW_Status__c, 'Ana is Checked In');
        }
    }

    @IsTest
    static void selfCheckInAnswersInPlainErrorsAndKeepsThePersonSignedIn() {
        System.runAs(runner()) {
            PW_Shift__c foodSort = PW_HoursSpecData.shift(PW_HoursSpecData.soonStart(), null, null);
            Contact ana = PW_HoursSpecData.person('Ana', 'Ruiz');
            Contact ben = PW_HoursSpecData.person('Ben', 'Cole');
            Id benBooking = PW_HoursSpecData.booking(foodSort.Id, ben.Id, 'Confirmed').Id;
            String anaSelf = PW_HoursSpecData.sessionValue('anaself');
            PW_Portal_Session__c session = PW_HoursSpecData.session(ana.Id, anaSelf, PW_Identity.MODE_MAGIC_LINK);
            RestResponse response = post('selfCheckIn', body('selfCheckIn', anaSelf, null));
            Assert.areEqual(400, response.statusCode, 'A shift Ana is not on answers 400');
            Assert.areEqual('PW_Error_Hrs_Bad_Code', PW_RestTestSupport.labelOf(response), 'As a bad code');
            Assert.isFalse(
                [SELECT PW_Revoked__c FROM PW_Portal_Session__c WHERE Id = :session.Id].PW_Revoked__c,
                'Ana stays signed in'
            );
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Contact__c = :ana.Id], 'Nothing for Ana');
            Assert.areEqual('Confirmed', PW_HoursSpecData.reread(benBooking).PW_Status__c, 'Ben is still Confirmed');
        }
    }

    @IsTest
    static void selfCheckInIsRateLimitedAfterTenTriesInAnHour() {
        System.runAs(runner()) {
            PW_Shift__c foodSort = PW_HoursSpecData.shift(PW_HoursSpecData.soonStart(), null, null);
            Contact ana = PW_HoursSpecData.person('Ana', 'Ruiz');
            Id booking = PW_HoursSpecData.booking(foodSort.Id, ana.Id, 'Confirmed').Id;
            String anaSelf = PW_HoursSpecData.sessionValue('anaself');
            PW_HoursSpecData.session(ana.Id, anaSelf, PW_Identity.MODE_MAGIC_LINK);
            Map<String, Object> wrong = new Map<String, Object>{
                'session' => anaSelf,
                'request' => new Map<String, Object>{ 'shiftCode' => 'WRONG-000' }
            };
            for (Integer i = 0; i < 10; i++) {
                post('selfCheckIn', wrong);
            }
            RestResponse response = post('selfCheckIn', body('selfCheckIn', anaSelf, null));
            Assert.areEqual(429, response.statusCode, 'The 11th try in the hour answers 429');
            Assert.areEqual('PW_Error_Rate_Limited', PW_RestTestSupport.labelOf(response), 'Rate limited');
            Assert.areEqual('Confirmed', PW_HoursSpecData.reread(booking).PW_Status__c, 'Ana is still Confirmed');
        }
    }
}
