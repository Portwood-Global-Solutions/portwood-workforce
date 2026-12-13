/**
 * HRS-013: tests of the portal paths of HRS-003 through PW_GuestHoursResource, with real portal sessions:
 * the session table of "Hours approval refuses a missing, expired, or forged session", and a lead session
 * that works. Written apart from the code by a separate test writer from score/contracts/hours.yaml,
 * score/acceptance/hrs.feature, and the HRS-003 test plan. Leads are let approve by the program's Who
 * Approves Hours, because custom metadata cannot change in a test.
 */
@IsTest(testFor='ApexClass:PW_GuestHoursResource')
private class PW_HoursApprovalGuestSpecTest {
    // The test runner stands in for the site guest user the portal calls run as.
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static RestResponse post(String operation, Map<String, Object> body) {
        PW_RestTestSupport.prepare('/portwood/v1/hours/' + operation, body);
        PW_GuestHoursResource.handle();
        return RestContext.response;
    }

    private static Map<String, Object> body(String operation, String session, PW_Assignment__c line) {
        Map<String, Object> request = new Map<String, Object>{ 'session' => session };
        if (operation == 'listLedHoursForApproval') {
            request.put('shiftId', line.PW_Shift__c);
        } else {
            request.put(
                'decision',
                new Map<String, Object>{ 'recordIds' => new List<Id>{ line.Id }, 'outcome' => 'Approved' }
            );
        }
        return request;
    }

    @IsTest
    static void everyLeadApprovalCallRefusesABadSessionBeforeAnyQuery() {
        PW_HoursApprovalSpecData.recordAwards();
        System.runAs(runner()) {
            Contact lee = PW_HoursApprovalSpecData.person('Lee', 'Grant');
            Contact ana = PW_HoursApprovalSpecData.person('Ana', 'Ruiz');
            PW_Shift__c foodSort = PW_HoursApprovalSpecData.shift(
                PW_HoursApprovalSpecData.program('Food Pantry', 'Shift Lead').Id,
                1,
                lee.Id
            );
            PW_Assignment__c line = PW_HoursApprovalSpecData.worked(foodSort, ana.Id, 3.00);
            String expired = PW_HoursApprovalSpecData.sessionValue('expired');
            String revoked = PW_HoursApprovalSpecData.sessionValue('revoked');
            String anaSelf = PW_HoursApprovalSpecData.sessionValue('anaself');
            PW_Portal_Session__c old = PW_HoursApprovalSpecData.session(lee.Id, expired, PW_Identity.MODE_LEAD);
            PW_Portal_Session__c gone = PW_HoursApprovalSpecData.session(lee.Id, revoked, PW_Identity.MODE_LEAD);
            Database.update(
                new List<PW_Portal_Session__c>{
                    new PW_Portal_Session__c(Id = old.Id, PW_Expires_At__c = Datetime.now().addMinutes(-1)),
                    new PW_Portal_Session__c(Id = gone.Id, PW_Revoked__c = true)
                },
                AccessLevel.SYSTEM_MODE
            );
            PW_HoursApprovalSpecData.session(ana.Id, anaSelf, PW_Identity.MODE_MAGIC_LINK);
            Map<String, String> sessions = new Map<String, String>{
                'no session' => null,
                'a blank session' => '',
                'an expired session' => expired,
                'a revoked session' => revoked,
                'a forged session' => PW_HoursApprovalSpecData.sessionValue('forged'),
                'Ana\'s session without the lead scope' => anaSelf
            };
            for (String operation : new List<String>{ 'listLedHoursForApproval', 'decideLedHours' }) {
                for (String name : sessions.keySet()) {
                    Integer queriesBefore = Limits.getQueries();
                    RestResponse response = post(operation, body(operation, sessions.get(name), line));
                    Assert.areEqual(401, response.statusCode, operation + ' with ' + name + ' answers 401');
                    Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, PW_RestTestSupport.labelOf(response), name);
                    if (String.isBlank(sessions.get(name))) {
                        Assert.areEqual(queriesBefore, Limits.getQueries(), 'No query runs for ' + name);
                    }
                }
            }
            Assert.areEqual('Pending', PW_HoursApprovalSpecData.reread(line.Id).PW_Hours_Status__c, 'Still Pending');
        }
    }

    @IsTest
    static void aLeadSessionListsAndDecidesHoursOnTheLeadsShift() {
        PW_HoursApprovalSpecData.recordAwards();
        System.runAs(runner()) {
            Contact lee = PW_HoursApprovalSpecData.person('Lee', 'Grant');
            PW_Shift__c foodSort = PW_HoursApprovalSpecData.shift(
                PW_HoursApprovalSpecData.program('Food Pantry', 'Shift Lead').Id,
                1,
                lee.Id
            );
            PW_Assignment__c line = PW_HoursApprovalSpecData.worked(
                foodSort,
                PW_HoursApprovalSpecData.person('Ana', 'Ruiz').Id,
                3.00
            );
            String leeLead = PW_HoursApprovalSpecData.sessionValue('leelead');
            PW_HoursApprovalSpecData.session(lee.Id, leeLead, PW_Identity.MODE_LEAD);
            RestResponse listed = post('listLedHoursForApproval', body('listLedHoursForApproval', leeLead, line));
            Assert.areEqual(200, listed.statusCode, 'Lee can list: ' + listed.responseBody);
            RestResponse decided = post('decideLedHours', body('decideLedHours', leeLead, line));
            Assert.areEqual(200, decided.statusCode, 'Lee can decide: ' + decided.responseBody);
            Assert.areEqual('Approved', PW_HoursApprovalSpecData.reread(line.Id).PW_Hours_Status__c, 'Approved');
        }
    }
}
