/**
 * Tests for the staff operations of the Core part of the Placements service: PLC-001 in
 * score/tasks/plc.yaml and its scenarios in score/acceptance/plc.feature.
 */
@IsTest(testFor='ApexClass:PW_PlacementsCoreService, ApexClass:PW_PlacementsCoreSelector')
private class PW_PlacementsCoreServiceTest {
    private static Id mentorId;
    // Placements, people, and programs are private, so the coordinator who acts owns them.
    private static Id ownerId;

    private static PW_IPlacementsCoreService service() {
        return PW_PlacementsServices.core();
    }

    private static User staff(String firstName, String lastName) {
        User person = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            update new User(Id = person.Id, FirstName = firstName, LastName = lastName);
        }
        return person;
    }

    private static User actingCoordinator() {
        User coordinator = staff('Casey', 'Coordinator');
        ownerId = coordinator.Id;
        return coordinator;
    }

    private static Id owner() {
        return ownerId ?? UserInfo.getUserId();
    }

    private static Contact person(String firstName, String lastName) {
        return PW_TestDataFactoryPeople.contact()
            .put('FirstName', firstName)
            .put('LastName', lastName)
            .withEmail(firstName.toLowerCase() + '@example.org')
            .put('OwnerId', owner())
            .insertOne();
    }

    private static PW_Role__c mentor() {
        PW_Program__c program = PW_TestDataFactoryPrograms.program()
            .put('Name', 'Youth Mentoring')
            .put('PW_Status__c', 'Active')
            .put('OwnerId', owner())
            .insertOne();
        PW_Role__c role = PW_TestDataFactoryPrograms.role().withProgram(program.Id).put('Name', 'Mentor').insertOne();
        mentorId = role.Id;
        return role;
    }

    private static PW_Placement__c placement(Id contactId, Id roleId, String status) {
        return PW_TestDataFactoryScheduling.placement()
            .withContact(contactId)
            .withRole(roleId)
            .put('PW_Status__c', status)
            .put('PW_Schedule__c', 'Tuesdays 4 to 6 pm')
            .put('OwnerId', owner())
            .insertOne();
    }

    private static PW_PlacementDraftDto draft(Id contactId, Id roleId) {
        PW_PlacementDraftDto result = new PW_PlacementDraftDto();
        result.contactId = contactId;
        result.roleId = roleId;
        result.scheduleText = 'Tuesdays 4 to 6 pm';
        result.startDate = Date.today();
        result.endDate = Date.today().addMonths(6);
        result.hoursPerWeek = 2;
        return result;
    }

    private static PW_Placement__c reload(Id placementId) {
        return [
            SELECT
                PW_Contact__c,
                PW_Role__c,
                PW_Supervisor_User__c,
                PW_Schedule__c,
                PW_Start_Date__c,
                PW_End_Date__c,
                PW_Hours_Per_Week__c,
                PW_Status__c,
                PW_End_Reason__c,
                PW_Thanked_On__c
            FROM PW_Placement__c
            WHERE Id = :placementId
            WITH SYSTEM_MODE
        ];
    }

    private static Integer placementCount() {
        return [SELECT COUNT() FROM PW_Placement__c WITH SYSTEM_MODE LIMIT 2000];
    }

    private static Recorder recorder() {
        Recorder result = new Recorder();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', result);
        return result;
    }

    private class Recorder implements PW_IMessagingSendsService {
        final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();
        Boolean refuse = false;

        /**
         * Records the sends and answers each with success, or refuses the call.
         * @param sends the sends
         * @return one success per send
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            if (refuse) {
                throw new PW_Exception('refused').withLabelKey('PW_Error_Msg_Daily_Limit');
            }
            sent.addAll(sends);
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
    }

    @IsTest
    static void savePlacementSavesAProposedPlacement() {
        User casey = actingCoordinator();
        User morgan = staff('Morgan', 'Supervisor');
        PW_Role__c role = mentor();
        Contact ava = person('Ava', 'Reed');
        PW_PlacementDraftDto answers = draft(ava.Id, role.Id);
        answers.supervisorUserId = morgan.Id;
        PW_PlacementViewDto view;
        System.runAs(casey) {
            Test.startTest();
            view = service().savePlacement(answers);
            Assert.isTrue(Limits.getQueries() <= 3, 'savePlacement stays within 3 queries');
            Assert.isTrue(Limits.getDmlStatements() <= 1, 'savePlacement stays within 1 DML statement');
            Test.stopTest();
        }
        Assert.areEqual('Proposed', view.status, 'A new placement is Proposed');
        Assert.areEqual('Mentor', view.roleName, 'The view names the role');
        Assert.areEqual('Morgan Supervisor', view.supervisorName, 'The view names the supervisor');
        Assert.areEqual('Ava Reed', view.contactName, 'The view names the person');
        Assert.areEqual(0, view.hoursThisTerm, 'A new placement has no hours');
        PW_Placement__c saved = reload(view.placementId);
        Assert.areEqual(ava.Id, saved.PW_Contact__c, 'Person');
        Assert.areEqual(role.Id, saved.PW_Role__c, 'Role');
        Assert.areEqual(morgan.Id, saved.PW_Supervisor_User__c, 'Staff Supervisor');
        Assert.areEqual('Tuesdays 4 to 6 pm', saved.PW_Schedule__c, 'Schedule');
        Assert.areEqual(Date.today().addMonths(6), saved.PW_End_Date__c, 'End Date');
        Assert.areEqual(2, saved.PW_Hours_Per_Week__c, 'Hours per Week');
    }

    @IsTest
    static void savePlacementChangesTheOneWhoseIdIsGiven() {
        User casey = actingCoordinator();
        PW_Role__c role = mentor();
        Contact ava = person('Ava', 'Reed');
        PW_Placement__c existing = placement(ava.Id, role.Id, 'Active');
        PW_PlacementDraftDto answers = draft(ava.Id, role.Id);
        answers.placementId = existing.Id;
        answers.scheduleText = 'Thursdays 3 to 5 pm';
        System.runAs(casey) {
            service().savePlacement(answers);
        }
        Assert.areEqual(1, placementCount(), 'Ava still has one placement');
        PW_Placement__c saved = reload(existing.Id);
        Assert.areEqual('Thursdays 3 to 5 pm', saved.PW_Schedule__c, 'The schedule changed');
        Assert.areEqual('Active', saved.PW_Status__c, 'A change keeps the status');
    }

    @IsTest
    static void savePlacementRefusesAnswersThatNeedAFix() {
        User casey = actingCoordinator();
        PW_Role__c role = mentor();
        Contact ava = person('Ava', 'Reed');
        List<PW_PlacementDraftDto> cases = new List<PW_PlacementDraftDto>();
        for (Integer i = 0; i < 6; i++) {
            cases.add(draft(ava.Id, role.Id));
        }
        cases[0].startDate = null;
        cases[1].endDate = Date.today().addDays(-1);
        cases[2].scheduleText = ' ';
        cases[3].scheduleText = 'x'.repeat(256);
        cases[4].hoursPerWeek = -4;
        cases[5].placementId = ava.Id;
        List<String> keys = new List<String>();
        System.runAs(casey) {
            for (PW_PlacementDraftDto answers : cases) {
                try {
                    service().savePlacement(answers);
                    keys.add('saved');
                } catch (PW_Exception refused) {
                    keys.add(refused.getLabelKey());
                }
            }
            try {
                service().savePlacement(null);
            } catch (PW_Exception refused) {
                keys.add(refused.getLabelKey());
            }
        }
        for (String key : keys) {
            Assert.areEqual('PW_Error_Validation', key, 'Each case is refused as needing a fix');
        }
        Assert.areEqual(7, keys.size(), 'Every case was tried');
        Assert.areEqual(0, placementCount(), 'No placement is saved');
    }

    @IsTest
    static void savePlacementRefusesAnOverlap() {
        User casey = actingCoordinator();
        PW_Role__c role = mentor();
        Contact ava = person('Ava', 'Reed');
        PW_TestDataFactoryScheduling.placement()
            .withContact(ava.Id)
            .withRole(role.Id)
            .put('PW_Status__c', 'Active')
            .put('PW_Start_Date__c', Date.today().addMonths(-1))
            .put('PW_End_Date__c', Date.today().addMonths(5))
            .put('OwnerId', owner())
            .insertOne();
        String key;
        System.runAs(casey) {
            try {
                service().savePlacement(draft(ava.Id, role.Id));
            } catch (PW_Exception refused) {
                key = refused.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Plc_Overlap', key, 'An overlapping placement is refused');
        Assert.areEqual(1, placementCount(), 'Ava still has one placement');
    }

    @IsTest
    static void savePlacementRunsInUserMode() {
        PW_Role__c role = mentor();
        Contact ava = person('Ava', 'Reed');
        User una = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Boolean refused = false;
        System.runAs(una) {
            try {
                service().savePlacement(draft(ava.Id, role.Id));
            } catch (Exception error) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'A user with no Portwood group is refused');
        Assert.areEqual(0, placementCount(), 'No placement is saved');
    }

    @IsTest
    static void listPlacementsFiltersAndAddsTheHours() {
        User casey = actingCoordinator();
        User morgan = staff('Morgan', 'Supervisor');
        PW_Role__c role = mentor();
        Contact ava = person('Ava', 'Reed');
        PW_Placement__c avas = placement(ava.Id, role.Id, 'Active');
        PW_Placement__c bens = placement(person('Ben', 'Ortiz').Id, role.Id, 'Active');
        PW_Placement__c cys = placement(person('Cy', 'Lane').Id, role.Id, 'Ended');
        update new List<PW_Placement__c>{
            new PW_Placement__c(Id = avas.Id, PW_Supervisor_User__c = morgan.Id),
            new PW_Placement__c(Id = bens.Id, PW_Supervisor_User__c = casey.Id),
            new PW_Placement__c(Id = cys.Id, PW_Supervisor_User__c = morgan.Id)
        };
        PW_TestDataFactoryScheduling.timeEntry()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    hoursRow(avas, 3, 'Approved'),
                    hoursRow(avas, 2, 'Pending'),
                    hoursRow(avas, 4, 'Rejected')
                }
            );
        PW_PlacementFilterDto filter = new PW_PlacementFilterDto();
        filter.statuses = new List<String>{ 'Active' };
        filter.roleIds = new List<Id>{ role.Id };
        filter.supervisorUserId = morgan.Id;
        List<PW_PlacementViewDto> views;
        System.runAs(casey) {
            views = service().listPlacements(filter);
        }
        Assert.areEqual(1, views.size(), 'Only Ava matches');
        Assert.areEqual('Ava Reed', views[0].contactName, 'Ava is listed');
        Assert.areEqual(5, views[0].hoursThisTerm, 'Rejected hours do not count');
    }

    @IsTest
    static void listPlacementsRefusesABadStatus() {
        PW_PlacementFilterDto filter = new PW_PlacementFilterDto();
        filter.statuses = new List<String>{ 'Someday' };
        String key;
        System.runAs(actingCoordinator()) {
            try {
                service().listPlacements(filter);
            } catch (PW_Exception refused) {
                key = refused.getLabelKey();
            }
        }
        Assert.areEqual('PW_Error_Validation', key, 'An unknown status is refused');
    }

    @IsTest
    static void list200PlacementsInOneCall() {
        User casey = actingCoordinator();
        PW_Role__c role = mentor();
        List<PW_Placement__c> many = PW_TestDataFactoryScheduling.placement()
            .withRole(role.Id)
            .put('PW_Status__c', 'Active')
            .put('PW_Schedule__c', 'Weekly')
            .put('OwnerId', owner())
            .insertMany(200);
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (PW_Placement__c each : many) {
            rows.add(hoursRow(each, 1, 'Approved'));
            rows.add(hoursRow(each, 1, 'Approved'));
        }
        PW_TestDataFactoryScheduling.timeEntry().insertRows(rows);
        PW_PlacementFilterDto filter = new PW_PlacementFilterDto();
        filter.statuses = new List<String>{ 'Active' };
        List<PW_PlacementViewDto> views;
        System.runAs(casey) {
            Test.startTest();
            views = service().listPlacements(filter);
            Assert.isTrue(Limits.getQueries() <= 3, 'listPlacements stays within 3 queries');
            Assert.areEqual(0, Limits.getDmlStatements(), 'listPlacements changes nothing');
            Test.stopTest();
        }
        Assert.areEqual(200, views.size(), 'Every placement is listed');
        Assert.areEqual(2, views[199].hoursThisTerm, 'Each has its 2 hours');
    }

    @IsTest
    static void endPlacementEndsWithAReasonAndThanksOnce() {
        User casey = actingCoordinator();
        PW_Role__c role = mentor();
        Contact ava = person('Ava', 'Reed');
        PW_Placement__c moving = placement(ava.Id, role.Id, 'Active');
        PW_Placement__c finishing = placement(person('Ben', 'Ortiz').Id, role.Id, 'Active');
        Recorder sends = recorder();
        PW_PlacementViewDto view;
        System.runAs(casey) {
            Test.startTest();
            view = service().endPlacement(moving.Id, Date.today(), 'Moved Away');
            service().endPlacement(finishing.Id, Date.today(), 'Term Complete');
            Test.stopTest();
        }
        Assert.areEqual('Ended', view.status, 'Moved Away ends it');
        Assert.areEqual('Moved Away', view.endReason, 'The view has the reason');
        Assert.areEqual(Date.today(), view.endDate, 'The view has the end date');
        PW_Placement__c saved = reload(moving.Id);
        Assert.areEqual('Ended', saved.PW_Status__c, 'Status');
        Assert.areEqual('Moved Away', saved.PW_End_Reason__c, 'End Reason');
        Assert.isNotNull(saved.PW_Thanked_On__c, 'Thanked On is set');
        Assert.areEqual('Completed', reload(finishing.Id).PW_Status__c, 'Term Complete completes it');
        Assert.areEqual(2, sends.sent.size(), 'One thank-you per placement');
        Assert.areEqual('PW_Placement_Thank_You', sends.sent[0].templateKey, 'The thank-you template');
        Assert.areEqual(ava.Id, sends.sent[0].contactId, 'Ava is thanked');
        Assert.areEqual(moving.Id, sends.sent[0].relatedRecordId, 'The email is about the placement');
        Assert.areEqual('Mentor', sends.sent[0].mergeValues.get('role'), 'The email names the role');
    }

    @IsTest
    static void aFailedThankYouNeverUndoesTheEnd() {
        User casey = actingCoordinator();
        PW_Placement__c moving = placement(person('Ava', 'Reed').Id, mentor().Id, 'Active');
        recorder().refuse = true;
        System.runAs(casey) {
            service().endPlacement(moving.Id, Date.today(), 'Other');
        }
        PW_Placement__c saved = reload(moving.Id);
        Assert.areEqual('Ended', saved.PW_Status__c, 'The placement still ends');
        Assert.isNull(saved.PW_Thanked_On__c, 'Thanked On waits for a thank-you that went out');
    }

    @IsTest
    static void endPlacementRefusesWhatCannotEnd() {
        User casey = actingCoordinator();
        PW_Role__c role = mentor();
        Contact ava = person('Ava', 'Reed');
        PW_Placement__c gone = placement(ava.Id, role.Id, 'Active');
        delete gone;
        PW_Placement__c ended = placement(ava.Id, role.Id, 'Ended');
        PW_Placement__c open = PW_TestDataFactoryScheduling.placement()
            .withContact(ava.Id)
            .withRole(role.Id)
            .put('PW_Status__c', 'Active')
            .put('PW_Start_Date__c', Date.today().addMonths(-1))
            .put('OwnerId', owner())
            .insertOne();
        recorder();
        Map<String, String> keys = new Map<String, String>();
        System.runAs(casey) {
            keys.put('gone', endingKey(gone.Id, Date.today(), 'Other'));
            keys.put('null', endingKey(null, Date.today(), 'Other'));
            keys.put('ended', endingKey(ended.Id, Date.today(), 'Other'));
            keys.put('early', endingKey(open.Id, Date.today().addMonths(-2), 'Other'));
            keys.put('reason', endingKey(open.Id, Date.today(), 'Bored'));
        }
        Assert.areEqual('PW_Error_Not_Found', keys.get('gone'), 'A deleted placement is not found');
        Assert.areEqual('PW_Error_Not_Found', keys.get('null'), 'No Id is not found');
        Assert.areEqual('PW_Error_Plc_Ended', keys.get('ended'), 'An ended placement cannot end again');
        Assert.areEqual('PW_Error_Validation', keys.get('early'), 'An end before the start is refused');
        Assert.areEqual('PW_Error_Validation', keys.get('reason'), 'An unknown reason is refused');
        PW_Placement__c kept = reload(open.Id);
        Assert.areEqual('Active', kept.PW_Status__c, 'The placement keeps its status');
        Assert.isNull(kept.PW_End_Date__c, 'The placement keeps its end date');
    }

    @IsTest
    static void remindEndingPlacementsEmailsEachSupervisorOnce() {
        User coordinator = actingCoordinator();
        User morgan = staff('Morgan', 'Supervisor');
        mentor();
        PW_Placement__c avas = ending(person('Ava', 'Reed'), 'Active', 20);
        ending(person('Ben', 'Ortiz'), 'Active', 45);
        ending(person('Cy', 'Lane'), 'Ended', 10);
        PW_Placement__c unsupervised = ending(person('Dee', 'Moss'), 'Active', 5);
        update new PW_Placement__c(Id = avas.Id, PW_Supervisor_User__c = morgan.Id);
        Recorder sends = recorder();
        Integer sent;
        System.runAs(coordinator) {
            Test.startTest();
            sent = service().remindEndingPlacements(Date.today());
            Test.stopTest();
        }
        Assert.areEqual(2, sent, 'Ava and Dee end within 30 days');
        Assert.areEqual(unsupervised.Id, sends.sent[0].relatedRecordId, 'The soonest end comes first');
        Assert.areEqual(coordinator.Id, sends.sent[0].userId, 'With no supervisor, the owner hears');
        Assert.areEqual(avas.Id, sends.sent[1].relatedRecordId, 'Ava\'s placement is next');
        Assert.areEqual(morgan.Id, sends.sent[1].userId, 'Morgan supervises Ava');
        Assert.areEqual('PW_Placement_Ending', sends.sent[1].templateKey, 'The ending template');
        Assert.areEqual('Ava Reed', sends.sent[1].mergeValues.get('who'), 'The email names the person');
        Assert.areEqual(0, service().remindEndingPlacements(Date.today().addYears(5)), 'Nothing ends then');
    }

    private static PW_Placement__c ending(Contact who, String status, Integer days) {
        return PW_TestDataFactoryScheduling.placement()
            .withContact(who.Id)
            .withRole(mentorId)
            .put('PW_Status__c', status)
            .put('PW_End_Date__c', Date.today().addDays(days))
            .put('OwnerId', owner())
            .insertOne();
    }

    private static String endingKey(Id placementId, Date endDate, String reason) {
        try {
            service().endPlacement(placementId, endDate, reason);
            return 'ended';
        } catch (PW_Exception refused) {
            return refused.getLabelKey();
        }
    }

    private static Map<SObjectField, Object> hoursRow(PW_Placement__c placement, Decimal hours, String status) {
        return new Map<SObjectField, Object>{
            PW_Time_Entry__c.PW_Contact__c => placement.PW_Contact__c,
            PW_Time_Entry__c.PW_Placement__c => placement.Id,
            PW_Time_Entry__c.PW_Hours__c => hours,
            PW_Time_Entry__c.PW_Status__c => status,
            PW_Time_Entry__c.OwnerId => owner()
        };
    }
}
