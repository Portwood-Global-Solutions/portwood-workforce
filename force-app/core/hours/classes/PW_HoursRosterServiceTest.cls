/**
 * Tests for the Roster part of the Hours service, the staff operations: HRS-001 in
 * score/tasks/hrs.yaml and its scenarios in score/acceptance/hrs.feature.
 */
@IsTest(
    testFor='ApexClass:PW_HoursRosterService, ApexClass:PW_HoursRosterSelector, ApexClass:PW_HoursRosterRules, ApexClass:PW_HoursRosterChecks, ApexClass:PW_HoursRosterRun, ApexClass:PW_HoursRosterCloseOut, ApexClass:PW_HoursRosterWalkIn, ApexClass:PW_HoursPromoteNextJob, ApexClass:PW_HoursThankYouJob'
)
private class PW_HoursRosterServiceTest {
    private static final String ZONE = 'America/Chicago';

    // The coordinator the next shift belongs to. Programs are private and their shifts and
    // bookings follow them, so staff run the day of the shifts in programs they own.
    private static User staffOwner;

    private static PW_IHoursRosterService service() {
        return PW_HoursServices.roster();
    }

    private static User coordinator() {
        staffOwner = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        return staffOwner;
    }

    // A time today (or days from today) in the shift's time zone.
    private static Datetime localAt(Integer dayOffset, Integer hour, Integer minute) {
        Date localDay = Date.valueOf(Datetime.now().format('yyyy-MM-dd', ZONE)).addDays(dayOffset);
        Datetime asGmt = Datetime.newInstanceGmt(localDay, Time.newInstance(hour, minute, 0, 0));
        Integer offset = TimeZone.getTimeZone(ZONE).getOffset(asGmt);
        return asGmt.addSeconds(-offset / 1000);
    }

    private static PW_Shift__c shift(Integer dayOffset, String approvalMode) {
        PW_Program__c program = PW_TestDataFactoryPrograms.program()
            .put('PW_Hours_Approval_Mode__c', approvalMode)
            .put('OwnerId', staffOwner == null ? UserInfo.getUserId() : staffOwner.Id)
            .insertOne();
        PW_Role__c role = PW_TestDataFactoryPrograms.role().withProgram(program.Id).insertOne();
        PW_Location__c place = PW_TestDataFactoryPrograms.location().put('PW_Time_Zone__c', ZONE).insertOne();
        return PW_TestDataFactoryScheduling.shift()
            .withRole(role.Id)
            .withStart(localAt(dayOffset, 9, 0))
            .withEnd(localAt(dayOffset, 12, 0))
            .withCapacity(200)
            .withStatus('Open')
            .put('Name', 'Saturday Food Sort')
            .put('PW_Location__c', place.Id)
            .insertOne();
    }

    private static PW_Assignment__c booking(Id shiftId, Id contactId, String status) {
        return PW_TestDataFactoryScheduling.assignment()
            .withShift(shiftId)
            .withContact(contactId)
            .withStatus(status)
            .insertOne();
    }

    private static PW_RosterActionDto action(Id assignmentId, String kind, Datetime at) {
        PW_RosterActionDto tap = new PW_RosterActionDto();
        tap.assignmentId = assignmentId;
        tap.action = kind;
        tap.at = at;
        return tap;
    }

    private static PW_Assignment__c reload(Id assignmentId) {
        return [
            SELECT
                PW_Status__c,
                PW_Check_In_Time__c,
                PW_Check_Out_Time__c,
                PW_Hours__c,
                PW_Hours_Status__c,
                PW_Left_Early__c,
                PW_Source__c,
                PW_Contact__c
            FROM PW_Assignment__c
            WHERE Id = :assignmentId
            WITH SYSTEM_MODE
        ];
    }

    // Stands in for the Messaging and Waitlist services and records what they were asked.
    private class Recorder implements PW_IMessagingSendsService, PW_IWaitlistCoreService {
        final List<List<PW_TemplatedSendDto>> sent = new List<List<PW_TemplatedSendDto>>();
        final List<List<Id>> promoted = new List<List<Id>>();

        /**
         * Records the sends and answers each with success.
         * @param sends the sends
         * @return one success per send
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.add(sends);
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.recordId = send.relatedRecordId;
                result.success = true;
                results.add(result);
            }
            return results;
        }

        /**
         * Not used here.
         * @param asOf ignored
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }

        /**
         * Not used here.
         * @param shiftId ignored
         * @return an empty list
         */
        public List<PW_WaitlistEntryDto> listWaitlist(Id shiftId) {
            return new List<PW_WaitlistEntryDto>();
        }

        /**
         * Records the shifts.
         * @param shiftIds the shifts
         * @return an empty list
         */
        public List<PW_PromotionResultDto> promoteNext(List<Id> shiftIds) {
            promoted.add(shiftIds);
            return new List<PW_PromotionResultDto>();
        }

        /**
         * Not used here.
         * @param assignmentIds ignored
         * @return an empty list
         */
        public List<PW_PromotionResultDto> promoteManually(List<Id> assignmentIds) {
            return new List<PW_PromotionResultDto>();
        }

        /**
         * Not used here.
         * @param shiftId ignored
         * @param orderedAssignmentIds ignored
         * @return an empty list
         */
        public List<PW_WaitlistEntryDto> reorderWaitlist(Id shiftId, List<Id> orderedAssignmentIds) {
            return new List<PW_WaitlistEntryDto>();
        }

        /**
         * Not used here.
         * @param identity ignored
         * @param shiftId ignored
         * @return null
         */
        public PW_MyWaitlistPlaceDto getMyWaitlistPlace(PW_Identity identity, Id shiftId) {
            return null;
        }
    }

    private static Recorder recordCollaborators() {
        Recorder recorder = new Recorder();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', recorder);
        PW_ServiceRegistry.setOverride('PW_WaitlistCoreService', recorder);
        return recorder;
    }

    // One service call that may be refused.
    private abstract class Attempt {
        protected abstract void run();

        String refusal() {
            try {
                run();
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }
    }

    private class Apply extends Attempt {
        private final List<PW_RosterActionDto> actions;
        Apply(List<PW_RosterActionDto> actions) {
            this.actions = actions;
        }
        protected override void run() {
            service().applyRosterActions(actions);
        }
    }

    private class AddWalkIn extends Attempt {
        private final PW_WalkInRequestDto request;
        AddWalkIn(PW_WalkInRequestDto request) {
            this.request = request;
        }
        protected override void run() {
            service().addWalkIn(request);
        }
    }

    private class CloseOutCall extends Attempt {
        private final PW_CloseOutRequestDto request;
        CloseOutCall(PW_CloseOutRequestDto request) {
            this.request = request;
        }
        protected override void run() {
            service().closeOutShift(request);
        }
    }

    private class PortalOperation extends Attempt {
        private final Integer which;
        PortalOperation(Integer which) {
            this.which = which;
        }
        protected override void run() {
            PW_HoursRosterService roster = new PW_HoursRosterService();
            switch on which {
                when 0 {
                    roster.applyLedRosterActions(null, null);
                }
                when 1 {
                    roster.addLedWalkIn(null, null);
                }
                when 2 {
                    roster.closeOutLedShift(null, null);
                }
                when else {
                    roster.selfCheckIn(null, null);
                }
            }
        }
    }

    // ------------------------------------------------------------- applyRosterActions

    @IsTest
    static void staffCheckPeopleInOutAndMarkNoShows() {
        Recorder recorder = recordCollaborators();
        User staff = coordinator();
        PW_Shift__c foodSort = shift(0, 'Org Default');
        List<Contact> people;
        System.runAs(staff) {
            people = PW_TestDataFactory.createContacts(3);
        }
        PW_Assignment__c ana = booking(foodSort.Id, people[0].Id, 'Checked In');
        ana.PW_Check_In_Time__c = localAt(0, 9, 0);
        update as system ana;
        PW_Assignment__c ben = booking(foodSort.Id, people[1].Id, 'Confirmed');
        PW_Assignment__c dee = booking(foodSort.Id, people[2].Id, 'Confirmed');

        List<PW_RosterActionResultDto> results;
        Integer queries;
        Integer dml;
        System.runAs(staff) {
            Test.startTest();
            results = service()
                .applyRosterActions(
                    new List<PW_RosterActionDto>{
                        action(ben.Id, 'CheckIn', localAt(0, 9, 5)),
                        action(ana.Id, 'CheckOut', localAt(0, 12, 0)),
                        action(dee.Id, 'NoShow', null)
                    }
                );
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }

        Assert.areEqual(3, results.size(), 'One result per action');
        for (PW_RosterActionResultDto result : results) {
            Assert.isNull(result.errorKey, 'No action is refused');
        }
        PW_Assignment__c benAfter = reload(ben.Id);
        Assert.areEqual('Checked In', benAfter.PW_Status__c, 'Ben is checked in');
        Assert.areEqual(localAt(0, 9, 5), benAfter.PW_Check_In_Time__c, 'Ben checked in at 9:05');
        PW_Assignment__c anaAfter = reload(ana.Id);
        Assert.areEqual('Completed', anaAfter.PW_Status__c, 'Ana is done');
        Assert.areEqual(localAt(0, 12, 0), anaAfter.PW_Check_Out_Time__c, 'Ana left at 12:00');
        Assert.areEqual(3.00, anaAfter.PW_Hours__c, 'Ana served 3 hours');
        Assert.areEqual('Pending', anaAfter.PW_Hours_Status__c, 'Coordinator mode leaves the hours pending');
        Assert.isFalse(anaAfter.PW_Left_Early__c, 'Ana stayed to the end');
        Assert.areEqual('No Show', reload(dee.Id).PW_Status__c, 'Dee did not come');
        Assert.areEqual(3.00, results[1].hours, 'The result carries the hours');
        Assert.isTrue(queries <= 4, 'Within 4 SOQL: ' + queries);
        Assert.isTrue(dml <= 2, 'Within 2 DML (save and publish): ' + dml);
        Assert.areEqual(1, recorder.promoted.size(), 'The waitlist is asked once');
        Assert.areEqual(new List<Id>{ foodSort.Id }, recorder.promoted[0], 'For the shift Dee left open');
    }

    @IsTest
    static void checkingOutSomeoneNotCheckedInIsRefused() {
        User staff = coordinator();
        PW_Shift__c foodSort = shift(0, 'Org Default');
        PW_Assignment__c ben = booking(foodSort.Id, null, 'Confirmed');

        List<PW_RosterActionResultDto> results;
        System.runAs(staff) {
            results = service()
                .applyRosterActions(new List<PW_RosterActionDto>{ action(ben.Id, 'CheckOut', localAt(0, 12, 0)) });
        }

        Assert.areEqual('PW_Error_Hrs_Not_Checked_In', results[0].errorKey, 'Ben must check in first');
        PW_Assignment__c after = reload(ben.Id);
        Assert.areEqual('Confirmed', after.PW_Status__c, 'Ben is unchanged');
        Assert.isNull(after.PW_Check_Out_Time__c, 'No check-out time');
    }

    @IsTest
    static void checkingInOnAnotherDayIsRefused() {
        User staff = coordinator();
        PW_Shift__c pantry = shift(1, 'Org Default');
        PW_Assignment__c ana = booking(pantry.Id, null, 'Confirmed');

        List<PW_RosterActionResultDto> results;
        System.runAs(staff) {
            results = service()
                .applyRosterActions(
                    new List<PW_RosterActionDto>{ action(ana.Id, 'CheckIn', null), action(ana.Id, 'NoShow', null) }
                );
        }

        Assert.areEqual('PW_Error_Hrs_Shift_Not_Today', results[0].errorKey, 'Check-in waits for the day');
        Assert.areEqual('PW_Error_Hrs_Shift_Not_Today', results[1].errorKey, 'No-shows wait for the day');
        PW_Assignment__c after = reload(ana.Id);
        Assert.areEqual('Confirmed', after.PW_Status__c, 'Ana is unchanged');
        Assert.isNull(after.PW_Check_In_Time__c, 'No check-in time');
    }

    @IsTest
    static void moreThan200ActionsAreRefused() {
        User staff = coordinator();
        PW_Assignment__c ana = booking(shift(0, 'Org Default').Id, null, 'Confirmed');
        List<PW_RosterActionDto> actions = new List<PW_RosterActionDto>();
        for (Integer i = 0; i < 201; i++) {
            actions.add(action(ana.Id, 'CheckIn', null));
        }

        String key;
        System.runAs(staff) {
            key = new Apply(actions).refusal();
        }

        Assert.areEqual('PW_Error_Too_Many', key, 'At most 200 at once');
        Assert.areEqual('Confirmed', reload(ana.Id).PW_Status__c, 'Nothing changes');
    }

    @IsTest
    static void aUserWithoutPortwoodAccessChangesNothing() {
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        PW_Assignment__c ana = booking(shift(0, 'Org Default').Id, null, 'Confirmed');

        String key;
        System.runAs(outsider) {
            key = new Apply(new List<PW_RosterActionDto>{ action(ana.Id, 'CheckIn', null) }).refusal();
        }

        Assert.areEqual('PW_Error_Not_Authorized', key, 'Refused');
        Assert.areEqual('Confirmed', reload(ana.Id).PW_Status__c, 'Nothing changes');
    }

    @IsTest
    static void undoAndUnknownActionsAnswerPerRow() {
        recordCollaborators();
        User staff = coordinator();
        PW_Shift__c foodSort = shift(0, 'Automatic');
        PW_Assignment__c ana = booking(foodSort.Id, null, 'Confirmed');
        PW_Assignment__c ben = booking(foodSort.Id, null, 'Confirmed');

        List<PW_RosterActionResultDto> results;
        System.runAs(staff) {
            results = service()
                .applyRosterActions(
                    new List<PW_RosterActionDto>{
                        action(ana.Id, 'CheckIn', localAt(0, 9, 0)),
                        action(ana.Id, 'CheckOut', localAt(0, 10, 0)),
                        action(ana.Id, 'Undo', null),
                        action(ben.Id, 'NoShow', null),
                        action(ben.Id, 'Undo', null),
                        action(ben.Id, 'Dance', null),
                        null
                    }
                );
        }

        Assert.areEqual('Completed', results[1].status, 'Checked out before the undo');
        Assert.areEqual(1.00, results[1].hours, 'One hour before the undo');
        PW_Assignment__c anaAfter = reload(ana.Id);
        Assert.areEqual('Checked In', anaAfter.PW_Status__c, 'Undo after check-out goes back to checked in');
        Assert.isNull(anaAfter.PW_Hours__c, 'Undo clears the hours');
        Assert.areEqual('Confirmed', reload(ben.Id).PW_Status__c, 'Undo after a no-show goes back to confirmed');
        Assert.areEqual('PW_Error_Validation', results[5].errorKey, 'An unknown action is refused');
        Assert.areEqual('PW_Error_Not_Found', results[6].errorKey, 'A blank action finds nothing');
    }

    @IsTest
    static void automaticApprovalSavesHoursApproved() {
        User staff = coordinator();
        PW_Shift__c foodSort = shift(0, 'Automatic');
        PW_Assignment__c ana = booking(foodSort.Id, null, 'Confirmed');

        System.runAs(staff) {
            service()
                .applyRosterActions(
                    new List<PW_RosterActionDto>{
                        action(ana.Id, 'CheckIn', localAt(0, 9, 0)),
                        action(ana.Id, 'CheckOut', localAt(0, 10, 30))
                    }
                );
        }

        PW_Assignment__c after = reload(ana.Id);
        Assert.areEqual('Approved', after.PW_Hours_Status__c, 'Automatic approves at check-out');
        Assert.areEqual(1.50, after.PW_Hours__c, 'An hour and a half');
        Assert.isTrue(after.PW_Left_Early__c, 'Left well before noon');
    }

    @IsTest
    static void staffApply200ActionsInOneCall() {
        recordCollaborators();
        User staff = coordinator();
        PW_Shift__c blitz = shift(0, 'Org Default');
        List<PW_Assignment__c> bookings = PW_TestDataFactoryScheduling.assignment()
            .withShift(blitz.Id)
            .withStatus('Confirmed')
            .insertMany(200);
        List<PW_RosterActionDto> actions = new List<PW_RosterActionDto>();
        for (PW_Assignment__c record : bookings) {
            actions.add(action(record.Id, 'CheckIn', null));
        }

        Integer queries;
        Integer dml;
        Integer cpu;
        System.runAs(staff) {
            Test.startTest();
            service().applyRosterActions(actions);
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }

        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c = 'Checked In' WITH SYSTEM_MODE],
            'All 200 are checked in'
        );
        Assert.isTrue(queries <= 4, 'Within 4 SOQL: ' + queries);
        Assert.isTrue(dml <= 2, 'Within 2 DML: ' + dml);
        Assert.isTrue(cpu <= 2000, 'Within 2000 ms CPU: ' + cpu);
    }

    // ------------------------------------------------------------- addWalkIn

    // A walk-in by full name, with an email address or (when it has no @) a phone number.
    private static PW_WalkInRequestDto walkIn(Id shiftId, String fullName, String reach) {
        PW_WalkInRequestDto request = new PW_WalkInRequestDto();
        request.shiftId = shiftId;
        request.firstName = fullName.substringBefore(' ');
        request.lastName = fullName.substringAfter(' ');
        if (reach?.contains('@') == true) {
            request.email = reach;
        } else {
            request.phone = reach;
        }
        return request;
    }

    @IsTest
    static void walkInsMatchByEmailOrNameAndPhone() {
        User staff = coordinator();
        PW_Shift__c foodSort = shift(0, 'Org Default');
        Contact rosa;
        Contact sam;
        System.runAs(staff) {
            rosa = PW_TestDataFactory.contact()
                .withEmail('rosa.diaz@example.org')
                .put('FirstName', 'Rosa')
                .put('LastName', 'Diaz')
                .insertOne();
            sam = PW_TestDataFactory.contact()
                .put('FirstName', 'Sam')
                .put('LastName', 'Lee')
                .put('Phone', '555-0142')
                .insertOne();
            PW_TestDataFactoryCompliance.waiverAcceptance()
                .withContact(rosa.Id)
                .withStatus('Valid')
                .withExpiresOn(Date.today().addDays(100))
                .insertOne();
        }

        List<PW_WalkInResultDto> answers = new List<PW_WalkInResultDto>();
        System.runAs(staff) {
            Test.startTest();
            answers.add(service().addWalkIn(walkIn(foodSort.Id, 'Rosa Diaz', 'rosa.diaz@example.org')));
            answers.add(service().addWalkIn(walkIn(foodSort.Id, 'Sam Lee', '555-0142')));
            answers.add(service().addWalkIn(walkIn(foodSort.Id, 'Tia Moss', 'tia.moss@example.org')));
            Test.stopTest();
        }

        Assert.isTrue(answers[0].matchedExisting, 'Rosa is found by email');
        Assert.areEqual(rosa.Id, answers[0].contactId, 'Rosa keeps her own record');
        Assert.isFalse(answers[0].waiverNeeded, 'Rosa has a current waiver');
        Assert.isTrue(answers[1].matchedExisting, 'Sam is found by name and phone');
        Assert.areEqual(sam.Id, answers[1].contactId, 'Sam keeps his own record');
        Assert.isTrue(answers[1].waiverNeeded, 'Sam has no waiver');
        Assert.isFalse(answers[2].matchedExisting, 'Tia is new');
        Assert.isTrue(answers[2].waiverNeeded, 'Tia still signs a waiver');
        Assert.areEqual(
            'tia.moss@example.org',
            [SELECT Email FROM Contact WHERE Id = :answers[2].contactId WITH SYSTEM_MODE].Email,
            'Tia is saved'
        );
        for (PW_WalkInResultDto answer : answers) {
            PW_Assignment__c record = reload(answer.assignmentId);
            Assert.areEqual('Checked In', record.PW_Status__c, 'Each walk-in is checked in');
            Assert.areEqual('Walk-In', record.PW_Source__c, 'Each walk-in is marked Walk-In');
            Assert.areEqual(answer.contactId, record.PW_Contact__c, 'On the right person');
        }
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM Contact WHERE Email = 'rosa.diaz@example.org' WITH SYSTEM_MODE],
            'No duplicate Rosa'
        );
        Assert.areEqual(1, [SELECT COUNT() FROM Contact WHERE LastName = 'Lee' WITH SYSTEM_MODE], 'No duplicate Sam');
    }

    @IsTest
    static void aWalkInAlreadyBookedIsCheckedInOnTheirBooking() {
        User staff = coordinator();
        PW_Shift__c foodSort = shift(0, 'Org Default');
        Contact rosa;
        System.runAs(staff) {
            rosa = PW_TestDataFactory.contact().withEmail('rosa.diaz@example.org').insertOne();
        }
        PW_Assignment__c booked = booking(foodSort.Id, rosa.Id, 'Confirmed');

        PW_WalkInResultDto answer;
        System.runAs(staff) {
            answer = service().addWalkIn(walkIn(foodSort.Id, 'Rosa Diaz', 'rosa.diaz@example.org'));
        }

        Assert.areEqual(booked.Id, answer.assignmentId, 'Her booking is used');
        Assert.areEqual('Checked In', reload(booked.Id).PW_Status__c, 'Her booking is checked in');
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Assignment__c WITH SYSTEM_MODE], 'No second booking');
    }

    @IsTest
    static void walkInsThatCannotBeAddedAreRefused() {
        User staff = coordinator();
        PW_Shift__c foodSort = shift(0, 'Org Default');
        PW_Shift__c pantry = shift(1, 'Org Default');
        PW_Shift__c gone = shift(0, 'Org Default');
        delete as system gone;
        Integer contactsBefore = [SELECT COUNT() FROM Contact WITH SYSTEM_MODE];

        List<String> keys = new List<String>();
        System.runAs(staff) {
            keys.add(new AddWalkIn(walkIn(foodSort.Id, 'Tia ', null)).refusal());
            keys.add(new AddWalkIn(walkIn(foodSort.Id, 'Tia Moss', 'not-an@email')).refusal());
            keys.add(new AddWalkIn(walkIn(pantry.Id, 'Tia Moss', null)).refusal());
            keys.add(new AddWalkIn(walkIn(gone.Id, 'Tia Moss', null)).refusal());
        }

        Assert.areEqual('PW_Error_Validation', keys[0], 'A last name is needed');
        Assert.areEqual('PW_Error_Validation', keys[1], 'The email must look like one');
        Assert.areEqual('PW_Error_Hrs_Shift_Not_Today', keys[2], 'Walk-ins are added on the day');
        Assert.areEqual('PW_Error_Not_Found', keys[3], 'A removed shift is not found');
        Assert.areEqual(contactsBefore, [SELECT COUNT() FROM Contact WITH SYSTEM_MODE], 'No Contact is made');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Assignment__c WITH SYSTEM_MODE], 'No Assignment is made');
    }

    // ------------------------------------------------------------- closeOutShift

    private static PW_CloseOutRequestDto closeOut(Id shiftId, List<Id> attended, List<Id> noShows) {
        PW_CloseOutRequestDto request = new PW_CloseOutRequestDto();
        request.shiftId = shiftId;
        request.attendedAssignmentIds = attended;
        request.noShowAssignmentIds = noShows;
        request.leftEarly = new List<PW_EarlyLeaveDto>();
        return request;
    }

    private static PW_EarlyLeaveDto leave(Id assignmentId, Datetime leftAt) {
        PW_EarlyLeaveDto early = new PW_EarlyLeaveDto();
        early.assignmentId = assignmentId;
        early.leftAt = leftAt;
        return early;
    }

    private static PW_Assignment__c checkedInAtNine(Id shiftId, Id contactId) {
        PW_Assignment__c record = booking(shiftId, contactId, 'Checked In');
        record.PW_Check_In_Time__c = localAt(0, 9, 0);
        update as system record;
        return record;
    }

    @IsTest
    static void staffCloseOutAShiftAndQueueThankYous() {
        Recorder recorder = recordCollaborators();
        User staff = coordinator();
        PW_Shift__c foodSort = shift(0, 'Org Default');
        List<Contact> people;
        System.runAs(staff) {
            people = PW_TestDataFactory.createContacts(3);
        }
        PW_Assignment__c ana = checkedInAtNine(foodSort.Id, people[0].Id);
        PW_Assignment__c ben = checkedInAtNine(foodSort.Id, people[1].Id);
        PW_Assignment__c dee = booking(foodSort.Id, people[2].Id, 'Confirmed');
        PW_CloseOutRequestDto request = closeOut(foodSort.Id, new List<Id>{ ana.Id, ben.Id }, new List<Id>{ dee.Id });
        request.leftEarly.add(leave(ben.Id, localAt(0, 11, 0)));
        request.thankYouNote = 'Thanks for sorting 2 tons of food today!';

        PW_CloseOutResultDto result;
        Integer queries;
        Integer dml;
        System.runAs(staff) {
            Test.startTest();
            result = service().closeOutShift(request);
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }

        PW_Assignment__c anaAfter = reload(ana.Id);
        Assert.areEqual('Completed', anaAfter.PW_Status__c, 'Ana is completed');
        Assert.areEqual(3.00, anaAfter.PW_Hours__c, 'Ana gets the shift length');
        Assert.areEqual('Pending', anaAfter.PW_Hours_Status__c, 'Hours wait for approval');
        Assert.areEqual(
            2.00,
            [SELECT PW_Hours__c FROM PW_Assignment__c WHERE Id = :ben.Id AND PW_Left_Early__c = TRUE WITH SYSTEM_MODE]
            .PW_Hours__c,
            'Ben left early after 2 hours'
        );
        Assert.areEqual('No Show', reload(dee.Id).PW_Status__c, 'Dee did not come');
        Assert.areEqual(
            'Completed',
            [SELECT PW_Status__c FROM PW_Shift__c WHERE Id = :foodSort.Id WITH SYSTEM_MODE].PW_Status__c,
            'Shift done'
        );
        Assert.areEqual(2, result.completed, 'Two came');
        Assert.areEqual(1, result.noShows, 'One no-show');
        Assert.areEqual(5.00, result.hoursRecorded, 'Five hours in all');
        Assert.areEqual(2, result.thankYousQueued, 'Two thank-yous');
        List<PW_TemplatedSendDto> sends = recorder.sent[0];
        Assert.areEqual(2, sends.size(), 'Thank-yous for Ana and Ben only, none for Dee');
        Assert.areEqual('PW_Thank_You', sends[0].templateKey, 'The thank-you template');
        Assert.areEqual(request.thankYouNote, sends[0].mergeValues.get('note'), 'The note goes in');
        Assert.isTrue(sends[0].mergeValues.containsKey('hoursLink'), 'The My hours link goes in');
        Assert.isTrue(queries <= 5, 'Within 5 SOQL: ' + queries);
        Assert.isTrue(dml <= 3, 'Within 3 DML: ' + dml);
    }

    @IsTest
    static void theThankYouLinksToMyHoursOnThePortal() {
        String link;
        String none;
        System.runAs(coordinator()) {
            link = PW_HoursThankYouJob.hoursLink('https://pantry.my.site.com/volunteers/');
            none = PW_HoursThankYouJob.hoursLink(null);
        }
        Assert.areEqual('https://pantry.my.site.com/volunteers/#/hours', link, 'The portal My hours page');
        Assert.areEqual('', none, 'No portal address, no link');
    }

    @IsTest
    static void closingOutPeopleWhoNeverCheckedInGivesTheShiftLength() {
        recordCollaborators();
        User staff = coordinator();
        PW_Shift__c foodSort = shift(0, 'Automatic');
        List<PW_Assignment__c> bookings = PW_TestDataFactoryScheduling.assignment()
            .withShift(foodSort.Id)
            .withStatus('Confirmed')
            .insertMany(3);
        List<Id> ids = new List<Id>(new Map<Id, PW_Assignment__c>(bookings).keySet());

        PW_CloseOutResultDto result;
        System.runAs(staff) {
            result = service().closeOutShift(closeOut(foodSort.Id, ids, null));
        }

        Assert.areEqual(3, result.completed, 'Three came');
        Assert.areEqual(0, result.noShows, 'No no-shows');
        Assert.areEqual(9.00, result.hoursRecorded, 'Three hours each');
        Assert.areEqual('Approved', reload(ids[0]).PW_Hours_Status__c, 'Automatic approves at close-out');
    }

    @IsTest
    static void aFailedThankYouNeverUndoesTheCloseOut() {
        User staff = coordinator();
        PW_Shift__c foodSort = shift(0, 'Org Default');
        Contact ana;
        System.runAs(staff) {
            ana = PW_TestDataFactory.contact().insertOne();
        }
        PW_Assignment__c booked = booking(foodSort.Id, ana.Id, 'Checked In');
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', new PW_MessagingSendsServiceStub());

        PW_CloseOutResultDto result;
        System.runAs(staff) {
            Test.startTest();
            result = service().closeOutShift(closeOut(foodSort.Id, new List<Id>{ booked.Id }, null));
            Test.stopTest();
        }

        Assert.areEqual(1, result.thankYousQueued, 'The thank-you was queued; its failure is logged by the job');
        Assert.areEqual('Completed', reload(booked.Id).PW_Status__c, 'The close-out stands');
    }

    @IsTest
    static void closeOutsThatCannotBeDoneAreRefused() {
        User staff = coordinator();
        PW_Shift__c foodSort = shift(0, 'Org Default');
        PW_Shift__c pantry = shift(1, 'Org Default');
        PW_Shift__c gone = shift(0, 'Org Default');
        delete as system gone;
        PW_Assignment__c ana = booking(foodSort.Id, null, 'Confirmed');
        PW_Assignment__c elsewhere = booking(pantry.Id, null, 'Confirmed');
        PW_CloseOutRequestDto badLeave = closeOut(foodSort.Id, null, null);
        badLeave.leftEarly.add(new PW_EarlyLeaveDto());

        List<String> keys = new List<String>();
        System.runAs(staff) {
            keys.add(new CloseOutCall(closeOut(gone.Id, null, null)).refusal());
            keys.add(new CloseOutCall(closeOut(pantry.Id, new List<Id>{ elsewhere.Id }, null)).refusal());
            keys.add(new CloseOutCall(closeOut(foodSort.Id, new List<Id>{ ana.Id }, new List<Id>{ ana.Id })).refusal());
            keys.add(new CloseOutCall(closeOut(foodSort.Id, new List<Id>{ elsewhere.Id }, null)).refusal());
            keys.add(new CloseOutCall(closeOut(null, null, null)).refusal());
            keys.add(new CloseOutCall(badLeave).refusal());
        }

        Assert.areEqual('PW_Error_Not_Found', keys[0], 'A removed shift is not found');
        Assert.areEqual('PW_Error_Hrs_Shift_Not_Today', keys[1], 'Not before its day');
        for (Integer i = 2; i < keys.size(); i++) {
            Assert.areEqual('PW_Error_Validation', keys[i], 'Answers that do not add up are refused: ' + i);
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Message__c WITH SYSTEM_MODE], 'No Message is queued');
        Assert.areEqual(
            2,
            [SELECT COUNT() FROM PW_Shift__c WHERE PW_Status__c = 'Open' WITH SYSTEM_MODE],
            'No shift changes'
        );
    }

    // ------------------------------------------------------------- later operations

    @IsTest
    static void noShowsOnManyShiftsGoToTheWaitlist50AtATime() {
        Recorder recorder = recordCollaborators();
        List<Id> shiftIds = new List<Id>(
            new Map<Id, PW_Shift__c>(PW_TestDataFactoryScheduling.shift().insertMany(120)).keySet()
        );

        System.runAs(coordinator()) {
            Test.startTest();
            System.enqueueJob(new PW_HoursPromoteNextJob(shiftIds));
            Test.stopTest();
        }

        Assert.areEqual(1, recorder.promoted.size(), 'One promoteNext call a job');
        Assert.areEqual(50, recorder.promoted[0].size(), 'At most 50 shifts a call');
        Assert.areEqual(
            70,
            PW_HoursPromoteNextJob.chainedInTest.shifts().size(),
            'The next job takes the other 70, 50 of them in its own call'
        );
    }

    @IsTest
    static void leadAndSelfCheckInNeedASession() {
        User staff = coordinator();
        List<String> keys = new List<String>();
        List<PW_RosterActionResultDto> none;
        System.runAs(staff) {
            for (Integer i = 0; i < 4; i++) {
                keys.add(new PortalOperation(i).refusal());
            }
            none = service().applyRosterActions(null);
        }

        for (String key : keys) {
            Assert.areEqual('PW_Error_Not_Authorized', key, 'Each needs a portal session with the right scope');
        }
        Assert.areEqual(0, none.size(), 'No actions, no results');
    }
}
