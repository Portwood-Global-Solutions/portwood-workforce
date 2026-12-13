/**
 * SHF-008: tests of SHF-012, sharing new and moved programs at once, written apart from the code by a
 * separate test writer, from saveProgramDraft in score/contracts/shift-generation.yaml, queueSharing in
 * score/contracts/chapters.yaml, the SHF-012 scenario in score/acceptance/shf.feature, and the SHF-012
 * test plan. A recording stand-in for the Chapters sharing service counts the queueSharing calls; the
 * scenario test uses the real service.
 */
@IsTest(testFor='ApexClass:PW_ShiftGenerationProgramsService')
private class PW_ShiftGenerationProgramsShareSpecTest {
    private static final String SHARING = 'PW_ChaptersSharingService';

    // Stands in for the Chapters sharing service and records each queueSharing call.
    private class RecordingSharing implements PW_IChaptersSharingService {
        private final List<List<Id>> queued = new List<List<Id>>();

        /**
         * Not used by Programs.
         * @param chapterIds ignored
         * @return 0
         */
        public Integer recalculateSharing(List<Id> chapterIds) {
            return 0;
        }

        /**
         * Not used by Programs.
         * @param recordIds ignored
         * @return 0
         */
        public Integer shareChapterRecords(List<Id> recordIds) {
            return 0;
        }

        /**
         * Records the call.
         * @param recordIds the records to share
         * @return how many were queued
         */
        public Integer queueSharing(List<Id> recordIds) {
            queued.add(new List<Id>(recordIds));
            return recordIds.size();
        }
    }

    private static RecordingSharing record() {
        RecordingSharing recorder = new RecordingSharing();
        PW_ServiceRegistry.setOverride(SHARING, recorder);
        return recorder;
    }

    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static PW_ProgramDraftDto draft(String name, Id chapterId) {
        PW_RoleDraftDto sorter = new PW_RoleDraftDto();
        sorter.name = 'Sorter';
        sorter.visibility = 'Public';
        sorter.requirementIds = new List<Id>();
        sorter.skillIds = new List<Id>();
        PW_ProgramDraftDto answers = new PW_ProgramDraftDto();
        answers.name = name;
        answers.chapterId = chapterId;
        answers.hoursApprover = 'Org Default';
        answers.roles = new List<PW_RoleDraftDto>{ sorter };
        return answers;
    }

    @IsTest
    static void aNewProgramIsQueuedForSharingOnce() {
        RecordingSharing recorder = record();
        PW_ProgramViewDto view;
        System.runAs(coordinator()) {
            view = PW_ShiftGenerationServices.programs().saveProgramDraft(draft('Book Drive', null));
        }
        Assert.areEqual(1, recorder.queued.size(), 'Saving a new program calls queueSharing once');
        Assert.areEqual(new List<Id>{ view.programId }, recorder.queued[0], 'The call names the new program');
    }

    @IsTest
    static void aSaveThatNeitherMakesNorMovesAProgramQueuesNothing() {
        PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne();
        RecordingSharing recorder = record();
        Integer afterResave;
        Integer afterPublish;
        System.runAs(coordinator()) {
            PW_ProgramDraftDto answers = draft('Book Drive', north.Id);
            PW_ProgramViewDto view = PW_ShiftGenerationServices.programs().saveProgramDraft(answers);
            answers.programId = view.programId;
            answers.name = 'Book Drive Saturdays';
            answers.roles[0].roleId = [SELECT Id FROM PW_Role__c WHERE PW_Program__c = :view.programId].Id;
            PW_ShiftGenerationServices.programs().saveProgramDraft(answers);
            afterResave = recorder.queued.size();
            PW_ShiftGenerationServices.programs().publishProgram(view.programId);
            afterPublish = recorder.queued.size();
        }
        Assert.areEqual(1, afterResave, 'Renaming a program in the same chapter queues nothing more');
        Assert.areEqual(1, afterPublish, 'Publishing a program that keeps its chapter queues nothing more');
    }

    @IsTest
    static void movingAProgramToAnotherChapterQueuesItOnce() {
        PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne();
        PW_Chapter__c south = PW_TestDataFactoryPrograms.chapter().put('Name', 'South').insertOne();
        RecordingSharing recorder = record();
        Id programId;
        System.runAs(coordinator()) {
            PW_ProgramDraftDto answers = draft('Book Drive', north.Id);
            programId = PW_ShiftGenerationServices.programs().saveProgramDraft(answers).programId;
            answers.programId = programId;
            answers.chapterId = south.Id;
            answers.roles[0].roleId = [SELECT Id FROM PW_Role__c WHERE PW_Program__c = :programId].Id;
            PW_ShiftGenerationServices.programs().saveProgramDraft(answers);
        }
        Assert.areEqual(2, recorder.queued.size(), 'Making and then moving the program queue it once each');
        Assert.areEqual(new List<Id>{ programId }, recorder.queued[1], 'The move names the moved program');
    }

    @IsTest
    static void aSaveThatFailsRollsBackAndQueuesNothing() {
        PW_Location__c gone = PW_TestDataFactoryPrograms.location().insertOne();
        delete gone;
        RecordingSharing recorder = record();
        Boolean refused = false;
        System.runAs(coordinator()) {
            PW_ProgramDraftDto answers = draft('Book Drive', null);
            answers.roles[0].locationId = gone.Id;
            try {
                PW_ShiftGenerationServices.programs().saveProgramDraft(answers);
            } catch (PW_Exception e) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'A role at a deleted location is refused');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Program__c], 'The failed save leaves no program behind');
        Assert.areEqual(0, recorder.queued.size(), 'A failed save queues nothing');
    }

    @IsTest
    static void aProgramWithManyRolesIsQueuedInOneCallWithinTheSaveBudget() {
        RecordingSharing recorder = record();
        Integer queries;
        Integer statements;
        System.runAs(coordinator()) {
            PW_ProgramDraftDto answers = draft('Book Drive', null);
            for (Integer i = 1; i < 20; i++) {
                PW_RoleDraftDto extra = draft('x', null).roles[0];
                extra.name = 'Role ' + i;
                answers.roles.add(extra);
            }
            Test.startTest();
            PW_ShiftGenerationServices.programs().saveProgramDraft(answers);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(1, recorder.queued.size(), 'One queueSharing call for the save');
        Assert.areEqual(1, recorder.queued[0].size(), 'It names the one program, not its roles');
        Assert.isTrue(queries <= 5, 'Within the save budget of 5 SOQL queries, took ' + queries);
        Assert.isTrue(statements <= 4, 'Within the save budget of 4 DML statements, took ' + statements);
    }

    @IsTest
    static void anotherCoordinatorCanEditAProgramAsSoonAsItIsSaved() {
        User kim = coordinator();
        User lee = coordinator();
        Id waiverId = PW_TestDataFactoryCompliance.requirement()
            .put('Name', 'General waiver')
            .put('PW_Active__c', true)
            .insertOne()
            .Id;
        Id programId;
        Test.startTest();
        System.runAs(kim) {
            PW_ProgramDraftDto answers = draft('Book Drive', null);
            answers.roles[0].requirementIds = new List<Id>{ waiverId };
            programId = PW_ShiftGenerationServices.programs().saveProgramDraft(answers).programId;
        }
        Test.stopTest();
        Id roleId = [SELECT Id FROM PW_Role__c WHERE PW_Program__c = :programId].Id;
        System.runAs(lee) {
            Database.update(
                new PW_Program__c(Id = programId, PW_Description__c = 'Changed by Lee Park'),
                AccessLevel.USER_MODE
            );
        }
        Assert.areEqual(
            'Changed by Lee Park',
            [SELECT PW_Description__c FROM PW_Program__c WHERE Id = :programId].PW_Description__c,
            'Lee Park can change Book Drive'
        );
        // Shifts and Role Requirements are controlled by the role, so Edit on Sorter lets Lee Park add a
        // Shift to it and link General waiver to it; General waiver itself needs only Read.
        Map<Id, UserRecordAccess> access = new Map<Id, UserRecordAccess>(
            [
                SELECT RecordId, HasEditAccess, HasReadAccess
                FROM UserRecordAccess
                WHERE UserId = :lee.Id AND RecordId IN (:roleId, :waiverId)
            ]
        );
        Assert.isTrue(access.get(roleId).HasEditAccess, 'Lee Park can add a Shift to Sorter and link a requirement');
        Assert.isTrue(access.get(waiverId).HasReadAccess, 'Lee Park can read General waiver to link it');
    }
}
