@IsTest(
    testFor='ApexClass:PW_SwapsCoverageService, ApexClass:PW_SwapsCoverageSelector, ApexClass:PW_SwapsCoverageSystem, ApexClass:PW_SwapsCoverageWaves, ApexClass:PW_SwapsCoverageRules, ApexClass:PW_SwapsCoverageBatch, ApexClass:PW_SwapsCoverageClosing, ApexClass:PW_SwapsCoverageSettings'
)
private class PW_SwapsCoverageServiceTest {
    private static Doubles fakes;

    // Stands in for Matching and Messaging, so each test sets the scores and reads the sends.
    private class Doubles implements PW_IMatchingRankingService, PW_IMessagingSendsService {
        private final Map<Id, Integer> scores = new Map<Id, Integer>();
        private final Set<Id> blocked = new Set<Id>();
        private final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();
        private List<Id> scoredPool = new List<Id>();
        private Integer bulkCalls = 0;
        private Integer singleCalls = 0;

        /**
         * Scores each person with the set score.
         * @param shiftId the shift
         * @param contactIds the people
         * @return one candidate each
         */
        public List<PW_MatchCandidateDto> scoreForShift(Id shiftId, List<Id> contactIds) {
            singleCalls++;
            scoredPool = contactIds;
            List<PW_MatchCandidateDto> answer = new List<PW_MatchCandidateDto>();
            for (Id contactId : contactIds) {
                PW_MatchCandidateDto candidate = new PW_MatchCandidateDto();
                candidate.contactId = contactId;
                candidate.name = String.valueOf(contactId);
                candidate.score = scores.containsKey(contactId) ? scores.get(contactId) : 1;
                candidate.eligible = !blocked.contains(contactId);
                answer.add(candidate);
            }
            return answer;
        }

        /**
         * Scores each person the same way for every shift, best first.
         * @param shiftIds the shifts
         * @param contactIds the people
         * @return one entry per shift
         */
        public List<PW_ShiftScoresDto> scoreForShifts(List<Id> shiftIds, List<Id> contactIds) {
            bulkCalls++;
            List<PW_ShiftScoresDto> answer = new List<PW_ShiftScoresDto>();
            for (Id shiftId : shiftIds) {
                PW_ShiftScoresDto entry = new PW_ShiftScoresDto();
                entry.shiftId = shiftId;
                entry.candidates = scoreForShift(shiftId, contactIds);
                singleCalls--;
                entry.candidates.sort(new BestFirst());
                answer.add(entry);
            }
            return answer;
        }

        /**
         * Records the sends.
         * @param sends the emails
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used here.
         * @param shiftId the shift
         * @param limitCount how many
         * @return null
         */
        public List<PW_MatchCandidateDto> rankCandidates(Id shiftId, Integer limitCount) {
            return null;
        }

        /**
         * Not used here.
         * @param invite the invite
         * @return null
         */
        public PW_InviteResultDto inviteCandidates(PW_FillShiftInviteDto invite) {
            return null;
        }

        /**
         * Not used here.
         * @param inviteKey the key
         * @return null
         */
        public PW_AssignmentResultDto acceptInvite(String inviteKey) {
            return null;
        }

        /**
         * Not used here.
         * @param identity the volunteer
         * @param limitCount how many
         * @param chapters All or Followed
         * @return null
         */
        public List<PW_RecommendedShiftDto> recommendShifts(PW_Identity identity, Integer limitCount, String chapters) {
            return null;
        }

        /**
         * Not used here.
         * @param asOf the time
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }

        // The people who got an email.
        private Set<Id> recipients() {
            Set<Id> ids = new Set<Id>();
            for (PW_TemplatedSendDto email : sent) {
                ids.add(email.contactId);
            }
            return ids;
        }
    }

    // Highest score first, as Matching answers.
    private class BestFirst implements Comparator<PW_MatchCandidateDto> {
        /**
         * Orders two candidates.
         * @param left one candidate
         * @param right the other
         * @return negative when left comes first
         */
        public Integer compare(PW_MatchCandidateDto left, PW_MatchCandidateDto right) {
            return right.score - left.score;
        }
    }

    private static void useDoubles() {
        fakes = new Doubles();
        PW_ServiceRegistry.setOverride('PW_MatchingRankingService', fakes);
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', fakes);
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static User nobody() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_SwapsCoverageService service() {
        return new PW_SwapsCoverageService();
    }

    private static PW_CoverageRequestInputDto ask(Id shiftId, Integer spots) {
        PW_CoverageRequestInputDto request = new PW_CoverageRequestInputDto();
        request.shiftId = shiftId;
        request.spotsNeeded = spots;
        request.reason = 'Two people are sick';
        return request;
    }

    private static Contact volunteer(String lastName) {
        return PW_TestDataFactoryPeople.contact().withVolunteerStatus('Active').put('LastName', lastName).insertOne();
    }

    // A shift in two days for six people, with four Confirmed people already on it.
    private static PW_Shift__c foodSort(Id leadId) {
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
            .withStart(Datetime.now().addDays(2))
            .withEnd(Datetime.now().addDays(2).addHours(3))
            .withCapacity(6)
            .put('Name', 'Saturday Food Sort')
            .put('PW_Lead_Contact__c', leadId)
            .insertOne();
        for (Contact booked : PW_TestDataFactoryPeople.contact().withVolunteerStatus('Active').insertMany(4)) {
            PW_TestDataFactoryScheduling.assignment()
                .withShift(shift.Id)
                .withContact(booked.Id)
                .withStatus('Confirmed')
                .insertOne();
        }
        return shift;
    }

    private static Integer requestCount() {
        return [SELECT COUNT() FROM PW_Coverage_Request__c WITH SYSTEM_MODE LIMIT 10000];
    }

    private static String refusal(PW_Identity identity, PW_CoverageRequestInputDto request) {
        try {
            if (identity == null && request.reason == 'staff') {
                service().requestCoverage(request);
            } else {
                service().requestLedCoverage(identity, request);
            }
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void staffFlagAGapAndTheFirstWaveGoesToTheBestFit() {
        System.runAs(coordinator()) {
            PW_Shift__c shift = foodSort(null);
            Contact ben = volunteer('Ben Cole');
            Contact cara = volunteer('Cara Diaz');
            Contact dev = volunteer('Dev Shah');
            useDoubles();
            fakes.scores.putAll(new Map<Id, Integer>{ ben.Id => 90, cara.Id => 80, dev.Id => 95 });
            fakes.blocked.add(dev.Id);

            Test.startTest();
            PW_CoverageViewDto view = service().requestCoverage(ask(shift.Id, 2));
            Assert.isTrue(Limits.getQueries() <= 10, 'Within 10 queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'Within 2 saves');
            Test.stopTest();

            PW_Coverage_Request__c saved = [
                SELECT PW_Status__c, PW_Spots_Needed__c, PW_Reason__c, PW_Waves_Sent__c, PW_Last_Wave_At__c
                FROM PW_Coverage_Request__c
                WITH SYSTEM_MODE
                LIMIT 1
            ];
            Assert.areEqual('Open', saved.PW_Status__c, 'Open');
            Assert.areEqual(2, saved.PW_Spots_Needed__c, 'Two spots');
            Assert.areEqual(1, saved.PW_Waves_Sent__c, 'One wave');
            Assert.isNotNull(saved.PW_Last_Wave_At__c, 'Last wave at now');
            Assert.areEqual(new Set<Id>{ ben.Id, cara.Id }, fakes.recipients(), 'Ben and Cara, not Dev');
            Assert.areEqual(3, fakes.scoredPool.size(), 'The four people on the shift are not scored');
            Assert.areEqual(PW_SwapsCoverageWaves.TEMPLATE, fakes.sent[0].templateKey, 'Cover needed email');
            Assert.areEqual(saved.Id, fakes.sent[0].relatedRecordId, 'Tied to the request');
            Assert.areEqual('Saturday Food Sort', fakes.sent[0].mergeValues.get('shiftName'), 'Names the shift');
            Assert.areEqual(2, view.spotsNeeded, 'spotsNeeded 2');
            Assert.areEqual(0, view.spotsFilled, 'spotsFilled 0');
            Assert.areEqual(1, view.wavesSent, 'wavesSent 1');
            Assert.areEqual('Open', view.status, 'status Open');
        }
    }

    @IsTest
    static void staffRequestsAreRefusedForBadInput() {
        System.runAs(coordinator()) {
            PW_Shift__c shift = foodSort(null);
            useDoubles();
            PW_CoverageRequestInputDto zero = ask(shift.Id, 0);
            zero.reason = 'staff';
            Assert.areEqual('PW_Error_Validation', refusal(null, zero), 'Zero spots');
            PW_CoverageRequestInputDto longReason = ask(shift.Id, 1);
            longReason.reason = 'x'.repeat(1001);
            Assert.areEqual('PW_Error_Validation', refusal(leadIdentity(), longReason), 'Reason too long');
            Database.delete(shift.Id, true, AccessLevel.SYSTEM_MODE);
            PW_CoverageRequestInputDto gone = ask(shift.Id, 1);
            gone.reason = 'staff';
            Assert.areEqual('PW_Error_Not_Found', refusal(null, gone), 'A deleted shift is not found');
            Assert.areEqual(0, requestCount(), 'No Coverage Request');
            Assert.isTrue(fakes.sent.isEmpty(), 'No email');
        }
    }

    @IsTest
    static void aUserWithoutAPortwoodPermissionSetChangesNothing() {
        PW_Shift__c shift;
        System.runAs(coordinator()) {
            shift = foodSort(null);
        }
        System.runAs(nobody()) {
            useDoubles();
            PW_CoverageRequestInputDto request = ask(shift.Id, 2);
            request.reason = 'staff';
            Assert.areEqual('PW_Error_Not_Authorized', refusal(null, request), 'Refused');
            Assert.isTrue(fakes.sent.isEmpty(), 'No email');
        }
        Assert.areEqual(0, requestCount(), 'No Coverage Request');
    }

    @IsTest
    static void aShiftLeadFlagsAGapOnAShiftTheyLead() {
        Contact lee;
        Contact ben;
        PW_Shift__c shift;
        System.runAs(coordinator()) {
            lee = volunteer('Lee Park');
            ben = volunteer('Ben Cole');
            shift = foodSort(lee.Id);
        }
        System.runAs(nobody()) {
            useDoubles();
            fakes.scores.put(ben.Id, 99);
            PW_CoverageRequestInputDto request = ask(shift.Id, 1);
            request.reason = 'One person cancelled';
            Test.startTest();
            PW_CoverageViewDto view = service()
                .requestLedCoverage(new PW_Identity(lee.Id, PW_Identity.MODE_LEAD, null), request);
            Assert.isTrue(Limits.getQueries() <= 11, 'Within 11 queries');
            Test.stopTest();
            Assert.areEqual('Open', view.status, 'status Open');
            Assert.isTrue(fakes.recipients().contains(ben.Id), 'Ben gets the cover email');
            Assert.isFalse(fakes.recipients().contains(lee.Id), 'Not Lee, who leads the shift');
        }
        PW_Coverage_Request__c saved = [
            SELECT PW_Requested_By__c, PW_Spots_Needed__c
            FROM PW_Coverage_Request__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(lee.Id, saved.PW_Requested_By__c, 'Requested by Lee');
        Assert.areEqual(1, saved.PW_Spots_Needed__c, 'One spot');
    }

    @IsTest
    static void aShiftLeadCannotFlagAGapOnAnotherLeadsShift() {
        Contact lee;
        PW_Shift__c pantry;
        System.runAs(coordinator()) {
            lee = volunteer('Lee Park');
            Contact devLead = volunteer('Dev Shah');
            foodSort(lee.Id);
            pantry = foodSort(devLead.Id);
        }
        System.runAs(nobody()) {
            useDoubles();
            PW_Identity leeAsLead = new PW_Identity(lee.Id, PW_Identity.MODE_LEAD, null);
            Assert.areEqual('PW_Error_Hrs_Not_Your_Shift', refusal(leeAsLead, ask(pantry.Id, 1)), 'Not Lee shift');
            Assert.areEqual('PW_Error_Validation', refusal(leeAsLead, ask(pantry.Id, 0)), 'Zero spots');
            Assert.isTrue(fakes.sent.isEmpty(), 'No email');
        }
        Assert.areEqual(0, requestCount(), 'No Coverage Request');
    }

    @IsTest
    static void aFailedSessionIsRefusedBeforeAnyQuery() {
        Contact lee;
        PW_Shift__c shift;
        System.runAs(coordinator()) {
            lee = volunteer('Lee Park');
            shift = foodSort(lee.Id);
        }
        System.runAs(nobody()) {
            useDoubles();
            Integer before = Limits.getQueries();
            Assert.areEqual('PW_Error_Not_Authorized', refusal(null, ask(shift.Id, 1)), 'No session');
            PW_Identity magicLink = new PW_Identity(lee.Id, PW_Identity.MODE_MAGIC_LINK, null);
            Assert.areEqual('PW_Error_Not_Authorized', refusal(magicLink, ask(shift.Id, 1)), 'No lead scope');
            Assert.areEqual(before, Limits.getQueries(), 'No query ran');
        }
        Assert.areEqual(0, requestCount(), 'No Coverage Request');
    }

    @IsTest
    static void listsCoverageRequestsAndTheirWaves() {
        System.runAs(coordinator()) {
            List<String> names = new List<String>{ 'Saturday Food Sort', 'Pantry Greeter', 'Warehouse Lift' };
            List<String> statuses = new List<String>{ 'Open', 'Filled', 'Cancelled' };
            for (Integer index = 0; index < 3; index++) {
                PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                    .withStart(Datetime.now().addDays(index + 2))
                    .withCapacity(6)
                    .put('Name', names[index])
                    .insertOne();
                PW_TestDataFactoryScheduling.coverageRequest()
                    .withShift(shift.Id)
                    .put('PW_Spots_Needed__c', 3 - index)
                    .put('PW_Waves_Sent__c', 2 - index)
                    .put('PW_Status__c', statuses[index])
                    .insertOne();
            }
            PW_CoverageFilterDto filter = new PW_CoverageFilterDto();
            filter.statuses = new List<String>{ 'Open', 'Filled' };
            filter.range = new PW_DateRangeDto();
            filter.range.startDate = Date.today();
            filter.range.endDate = Date.today().addDays(7);

            Test.startTest();
            List<PW_CoverageViewDto> views = service().listCoverage(filter);
            Assert.isTrue(Limits.getQueries() <= 2, 'Within 2 queries');
            Test.stopTest();

            Assert.areEqual(2, views.size(), 'Warehouse Lift is not listed');
            Assert.areEqual('Saturday Food Sort', views[0].shiftName, 'Soonest first');
            Assert.areEqual(2, views[0].wavesSent, 'Two waves');
            Assert.areEqual('Filled', views[1].status, 'Pantry Greeter is Filled');
            Assert.areEqual(views[1].spotsNeeded, views[1].spotsFilled, 'A filled request has every spot filled');
            Assert.isNotNull(views[0].startsAt, 'With the shift start');
            Assert.areEqual(3, service().listCoverage(null).size(), 'No filter lists them all');
        }
    }

    @IsTest
    static void listCoverageRefusesABackwardsRangeOrUnknownStatus() {
        System.runAs(coordinator()) {
            PW_CoverageFilterDto filter = new PW_CoverageFilterDto();
            filter.statuses = new List<String>{ 'Open' };
            filter.range = new PW_DateRangeDto();
            filter.range.startDate = Date.today().addDays(7);
            filter.range.endDate = Date.today();
            Integer refused = 0;
            for (Integer attempt = 0; attempt < 3; attempt++) {
                if (attempt == 1) {
                    filter.range.endDate = Date.today().addDays(400);
                } else if (attempt == 2) {
                    filter.range = null;
                    filter.statuses = new List<String>{ 'Lost' };
                }
                try {
                    service().listCoverage(filter);
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'Validation');
                    refused++;
                }
            }
            Assert.areEqual(3, refused, 'Backwards, too long, and unknown status are refused');
        }
    }

    @IsTest
    static void aCoverRequestRanksTwoHundredCandidatesInsideItsBudget() {
        System.runAs(coordinator()) {
            PW_Shift__c shift = foodSort(null);
            PW_TestDataFactoryPeople.contact().withVolunteerStatus('Active').insertMany(200);
            useDoubles();
            Test.startTest();
            PW_CoverageViewDto view = service().requestCoverage(ask(shift.Id, 2));
            Assert.isTrue(Limits.getQueries() <= 10, 'Within 10 queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'Within 2 saves');
            Assert.isTrue(Limits.getCpuTime() <= 5000, 'Within 5000 ms of CPU');
            Test.stopTest();
            Assert.areEqual(1, view.wavesSent, 'Waves Sent 1');
            Assert.areEqual(PW_SwapsCoverageSelector.MAX_POOL, fakes.scoredPool.size(), '200 people scored');
            Assert.areEqual(10, fakes.sent.size(), 'One round of People per Coverage Round');
        }
    }

    // A request whose first wave went out to the given people two hours ago.
    private static PW_Coverage_Request__c waitedRequest(PW_Shift__c shift, List<Contact> asked) {
        PW_Coverage_Request__c request = PW_TestDataFactoryScheduling.coverageRequest()
            .withShift(shift.Id)
            .put('PW_Status__c', 'Open')
            .put('PW_Spots_Needed__c', 2)
            .put('PW_Waves_Sent__c', 1)
            .put('PW_Last_Wave_At__c', Datetime.now().addHours(-2))
            .insertOne();
        for (Contact person : asked) {
            PW_TestDataFactoryEngagement.message()
                .put('PW_Contact__c', person.Id)
                .put('PW_Template_Name__c', PW_SwapsCoverageWaves.TEMPLATE)
                .put('PW_Related_Record_Id__c', String.valueOf(request.Id))
                .insertOne();
        }
        return request;
    }

    private static PW_Coverage_Request__c saved(Id requestId) {
        return [
            SELECT PW_Status__c, PW_Waves_Sent__c, PW_Last_Wave_At__c, PW_Filled_By__c
            FROM PW_Coverage_Request__c
            WHERE Id = :requestId
            WITH SYSTEM_MODE
        ];
    }

    @IsTest
    static void sendsTheNextWaveForRequestsWhoseWaitHasPassed() {
        System.runAs(coordinator()) {
            PW_Shift__c foodSort = foodSort(null);
            Contact ben = volunteer('Ben Cole');
            Contact cara = volunteer('Cara Diaz');
            Contact dev = volunteer('Dev Shah');
            PW_Coverage_Request__c waited = waitedRequest(foodSort, new List<Contact>{ ben, cara });
            PW_Coverage_Request__c recent = waitedRequest(foodSort(null), new List<Contact>());
            recent.PW_Last_Wave_At__c = Datetime.now().addMinutes(-1);
            Database.update(recent, AccessLevel.SYSTEM_MODE);
            useDoubles();
            fakes.scores.putAll(new Map<Id, Integer>{ ben.Id => 90, cara.Id => 80, dev.Id => 70 });
            Datetime asOf = Datetime.now();

            Test.startTest();
            Integer waves = service().sendCoverageWaves(asOf);
            Test.stopTest();

            Assert.areEqual(1, waves, 'One wave went out');
            Assert.isTrue(fakes.recipients().contains(dev.Id), 'Dev is asked next');
            Assert.isFalse(fakes.recipients().contains(ben.Id), 'Ben was asked before');
            Assert.isFalse(fakes.recipients().contains(cara.Id), 'Cara was asked before');
            Assert.areEqual(1, fakes.bulkCalls, 'Matching.scoreForShifts once for the batch');
            Assert.areEqual(0, fakes.singleCalls, 'Never scoreForShift');
            Assert.areEqual(2, saved(waited.Id).PW_Waves_Sent__c, 'Waves Sent 2');
            Assert.areEqual(asOf, saved(waited.Id).PW_Last_Wave_At__c, 'Last Wave At now');
            Assert.areEqual(1, saved(recent.Id).PW_Waves_Sent__c, 'The recent request still waits');
            String link = fakes.sent[0].mergeValues.get(PW_SwapsCoverageWaves.CLAIM_LINK);
            Assert.isTrue(link == '' || link.contains('/#/shifts?shift=' + foodSort.Id + '&on='), 'Opens the shift');
        }
    }

    @IsTest
    static void closesRequestsWhoseShiftFilledStartedOrWasCancelled() {
        System.runAs(coordinator()) {
            PW_Shift__c full = foodSort(null);
            PW_Coverage_Request__c filled = waitedRequest(full, new List<Contact>());
            Contact ben = volunteer('Ben Cole');
            for (Contact late : new List<Contact>{ volunteer('Ana Ruiz'), ben }) {
                PW_TestDataFactoryScheduling.assignment()
                    .withShift(full.Id)
                    .withContact(late.Id)
                    .withStatus('Confirmed')
                    .insertOne();
            }
            PW_Shift__c cancelled = foodSort(null);
            cancelled.PW_Status__c = 'Cancelled';
            Database.update(cancelled, AccessLevel.SYSTEM_MODE);
            PW_Coverage_Request__c dropped = waitedRequest(cancelled, new List<Contact>());
            PW_Coverage_Request__c open = waitedRequest(foodSort(null), new List<Contact>());
            volunteer('Dev Shah');
            useDoubles();

            Assert.areEqual(1, service().sendCoverageWaves(null), 'Only the open shift gets a wave');
            Assert.areEqual('Filled', saved(filled.Id).PW_Status__c, 'The full shift closes its request');
            Assert.isNotNull(saved(filled.Id).PW_Filled_By__c, 'Filled by the last person who booked');
            Assert.areEqual('Cancelled', saved(dropped.Id).PW_Status__c, 'A cancelled shift is skipped');
            Assert.areEqual(2, saved(open.Id).PW_Waves_Sent__c, 'The rest still get their wave');

            PW_Coverage_Request__c started = new PW_Coverage_Request__c(
                PW_Shift__r = new PW_Shift__c(PW_Start__c = Datetime.now().addMinutes(-5), PW_Status__c = 'Open')
            );
            Assert.areEqual(
                'Expired',
                PW_SwapsCoverageClosing.close(started, new List<PW_Assignment__c>(), Datetime.now()).PW_Status__c,
                'A shift that started expires its request'
            );
        }
    }

    @IsTest
    static void aCoverageLinkOpensTheShiftOnThePortal() {
        System.runAs(coordinator()) {
            String zone = 'America/Chicago';
            Datetime nineAm = Datetime.newInstanceGmt(Date.newInstance(2027, 3, 1), Time.newInstance(15, 0, 0, 0));
            PW_Shift__c monday = new PW_Shift__c(
                Id = PW_TestDataFactoryScheduling.shift().withStart(nineAm).insertOne().Id,
                PW_Start__c = nineAm
            );
            Assert.areEqual(
                'https://volunteer.example.org/#/shifts?shift=' + monday.Id + '&on=2027-03-01',
                PW_SwapsCoverageWaves.shiftLink('https://volunteer.example.org/', monday, zone),
                'The portal address, then the shift and its day'
            );
            Assert.areEqual('', PW_SwapsCoverageWaves.shiftLink(null, monday, zone), 'No address, no link');
        }
    }

    @IsTest
    static void autoFillOffersOpenShiftsSoonToTheBestFit() {
        System.runAs(coordinator()) {
            PW_SwapsCoverageSettings.settingsInUse = new PW_Settings__mdt(
                PW_Auto_Fill_Enabled__c = true,
                PW_Auto_Fill_Hours__c = 72,
                PW_Coverage_Wave_Size__c = 2
            );
            List<String> names = new List<String>{ 'Sunday Pantry', 'Next Month Sort', 'Full Shift' };
            List<Integer> hoursAway = new List<Integer>{ 30, 480, 40 };
            List<Integer> capacities = new List<Integer>{ 2, 3, 0 };
            Map<String, Id> shiftIds = new Map<String, Id>();
            for (Integer index = 0; index < 3; index++) {
                shiftIds.put(
                    names[index],
                    PW_TestDataFactoryScheduling.shift()
                        .withStart(Datetime.now().addHours(hoursAway[index]))
                        .withCapacity(capacities[index])
                        .put('Name', names[index])
                        .insertOne()
                        .Id
                );
            }
            Contact ana = volunteer('Ana Ruiz');
            Contact ben = volunteer('Ben Cole');
            Contact cy = volunteer('Cy Lane');
            useDoubles();
            fakes.scores.putAll(new Map<Id, Integer>{ ana.Id => 90, ben.Id => 80, cy.Id => 10 });

            Assert.areEqual(1, service().runAutoFill(72), 'One shift offered');
            Assert.areEqual(new Set<Id>{ ana.Id, ben.Id }, fakes.recipients(), 'Ana and Ben, the best two');
            Assert.areEqual(PW_SwapsCoverageWaves.OFFER_TEMPLATE, fakes.sent[0].templateKey, 'Open shift offer');
            Assert.areEqual(shiftIds.get('Sunday Pantry'), fakes.sent[0].relatedRecordId, 'About Sunday Pantry');
            Assert.areEqual(1, fakes.bulkCalls, 'Matching.scoreForShifts once');
        }
    }

    @IsTest
    static void autoFillIsRefusedWhileTurnedOff() {
        System.runAs(coordinator()) {
            PW_SwapsCoverageSettings.settingsInUse = new PW_Settings__mdt(PW_Auto_Fill_Enabled__c = false);
            PW_TestDataFactoryScheduling.shift().withStart(Datetime.now().addHours(30)).withCapacity(2).insertOne();
            volunteer('Ana Ruiz');
            useDoubles();
            try {
                service().runAutoFill(72);
                Assert.fail('Auto-fill is off');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Feature_Off', error.getLabelKey(), 'Feature off');
            }
            Assert.isTrue(fakes.sent.isEmpty(), 'No email');
        }
    }

    // A lead identity for checks that fail before the identity matters.
    private static PW_Identity leadIdentity() {
        Id someone = Id.valueOf(
            Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000001'
        );
        return new PW_Identity(someone, PW_Identity.MODE_LEAD, null);
    }
}
