@IsTest(
    testFor='ApexClass:PW_ChaptersCoreService, ApexClass:PW_ChaptersCoreViews, ApexClass:PW_ChaptersCoreFollows, ApexClass:PW_ChaptersCoreSystem, ApexClass:PW_ChaptersCoreSelector, ApexClass:PW_ChaptersSharingMembers'
)
private class PW_ChaptersCoreServiceTest {
    private static final PW_ChaptersCoreService SERVICE = new PW_ChaptersCoreService();
    private static final String VALIDATION = PW_Exception.LABEL_VALIDATION;
    private static final String NOT_AUTHORIZED = PW_Exception.LABEL_NOT_AUTHORIZED;
    private static List<Id> recalculated = new List<Id>();
    private static List<Id> shared = new List<Id>();

    /**
     * Stands in for the Sharing part, which another card builds, and records what it was asked.
     */
    public class SharingDouble implements PW_IChaptersSharingService {
        /**
         * Records the chapters whose sharing was recalculated.
         * @param chapterIds the chapters
         * @return how many
         */
        public Integer recalculateSharing(List<Id> chapterIds) {
            recalculated.addAll(chapterIds);
            return chapterIds.size();
        }

        /**
         * Records the records that were shared.
         * @param recordIds the records
         * @return how many
         */
        public Integer shareChapterRecords(List<Id> recordIds) {
            shared.addAll(recordIds);
            return recordIds.size();
        }

        /**
         * Records the records queued for sharing.
         * @param recordIds the records
         * @return how many
         */
        public Integer queueSharing(List<Id> recordIds) {
            shared.addAll(recordIds);
            return recordIds.size();
        }
    }

    private static void chaptersOn() {
        PW_ChaptersCoreViews.chaptersOnOverride = true;
        PW_ServiceRegistry.setOverride('PW_ChaptersSharingService', new SharingDouble());
    }

    private static User userWith(List<String> accessNames) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', accessNames);
    }

    private static PW_Chapter__c chapter(String name, Id coordinatorId) {
        return PW_TestDataFactoryPrograms.chapter()
            .put('Name', name)
            .put('PW_Region__c', 'East')
            .put('PW_Coordinator__c', coordinatorId)
            .insertOne();
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactory.contact().put('LastName', lastName).insertMany(1)[0];
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static PW_ChapterDraftDto draft(String name, Id coordinatorId) {
        PW_ChapterDraftDto draft = new PW_ChapterDraftDto();
        draft.name = name;
        draft.region = 'East';
        draft.coordinatorUserId = coordinatorId;
        return draft;
    }

    private static Set<String> namesOf(List<PW_PublicChapterDto> chapters) {
        Set<String> names = new Set<String>();
        for (PW_PublicChapterDto chapter : chapters) {
            names.add(chapter.name);
        }
        return names;
    }

    // Runs one operation and answers the label key it was refused with, or null when it worked.
    private static String refusal(String operation, Object first, Object second) {
        try {
            switch on operation {
                when 'save' {
                    SERVICE.saveChapter((PW_ChapterDraftDto) first);
                }
                when 'list' {
                    SERVICE.listChapters((PW_DateRangeDto) first);
                }
                when 'assign' {
                    SERVICE.assignToChapter((PW_ChapterAssignmentDto) first);
                }
                when 'mine' {
                    SERVICE.listMyChapters((PW_Identity) first);
                }
                when else {
                    SERVICE.followChapters((PW_Identity) first, (List<Id>) second);
                }
            }
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void saveChapterKeepsItsSharingGroupInStep() {
        User casey = userWith(new List<String>{ 'PW_Chapter_Coordinator' });
        PW_ChapterViewDto view;
        System.runAs(userWith(new List<String>{ 'PW_Admin' })) {
            chaptersOn();
            Test.startTest();
            view = SERVICE.saveChapter(draft('River City Chapter', casey.Id));
            Assert.isTrue(Limits.getQueries() <= 4, 'saveChapter should stay within 4 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 3, 'saveChapter should stay within 3 DML statements');
            Test.stopTest();
        }
        PW_Chapter__c saved = [
            SELECT Name, PW_Region__c, PW_Coordinator__c, PW_Active__c
            FROM PW_Chapter__c
            WHERE Id = :view.chapterId
        ];
        Assert.areEqual('River City Chapter', saved.Name, 'The chapter is saved');
        Assert.areEqual('East', saved.PW_Region__c, 'The region is saved');
        Assert.areEqual(casey.Id, saved.PW_Coordinator__c, 'Casey coordinates it');
        Assert.isTrue(saved.PW_Active__c, 'A new chapter is active');
        Assert.areEqual(new List<Id>{ saved.Id }, recalculated, 'The sharing group is brought in step');
        Assert.areEqual(
            [SELECT Name FROM User WHERE Id = :casey.Id].Name,
            view.coordinatorName,
            'The answer names Casey'
        );
        Assert.areEqual('East', view.region, 'The answer has the region');
    }

    @IsTest
    static void saveChapterRefusesABadDraft() {
        User dana = userWith(new List<String>());
        update new User(Id = dana.Id, IsActive = false);
        User casey = userWith(new List<String>{ 'PW_Chapter_Coordinator' });
        System.runAs(userWith(new List<String>{ 'PW_Admin' })) {
            chaptersOn();
            Contact ana = person('Ruiz');
            PW_ChapterDraftDto unseen = draft('Valley Chapter', casey.Id);
            unseen.chapterId =
                PW_Chapter__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() + '000000000009';
            Assert.areEqual(
                'PW_Error_Chp_Not_Coordinator_User',
                refusal('save', draft('Lakeside Chapter', dana.Id), null),
                'An inactive user cannot coordinate'
            );
            Assert.areEqual(
                'PW_Error_Chp_Not_Coordinator_User',
                refusal('save', draft('Lakeside Chapter', ana.Id), null),
                'A Contact cannot coordinate'
            );
            Assert.areEqual(VALIDATION, refusal('save', draft(' ', casey.Id), null), 'A chapter needs a name');
            Assert.areEqual(VALIDATION, refusal('save', null, null), 'A draft is required');
            Assert.areEqual(VALIDATION, refusal('save', unseen, null), 'A chapter the user cannot see is refused');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Chapter__c], 'No chapter is made');
        Assert.isTrue(recalculated.isEmpty(), 'No sharing group changes');
    }

    @IsTest
    static void saveChapterRunsInUserMode() {
        Boolean refused = false;
        System.runAs(userWith(new List<String>())) {
            chaptersOn();
            try {
                SERVICE.saveChapter(draft('Valley Chapter', null));
            } catch (Exception error) {
                refused = true;
            }
        }
        Assert.isTrue(refused, 'A user with no Portwood access cannot save a chapter');
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Chapter__c], 'No chapter is made');
    }

    @IsTest
    static void listChaptersShowsEachScorecard() {
        User casey = userWith(new List<String>{ 'PW_Chapter_Coordinator' });
        List<PW_ChapterViewDto> rows;
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            chaptersOn();
            PW_Chapter__c north = chapter('North Chapter', casey.Id);
            chapter('Lakeside Chapter', null);
            List<Contact> volunteers = PW_TestDataFactory.contact().put('PW_Chapter__c', north.Id).insertMany(3);
            List<Contact> others = PW_TestDataFactory.contact().insertMany(5);
            List<PW_Program__c> programs = PW_TestDataFactoryPrograms.program()
                .put('PW_Chapter__c', north.Id)
                .insertMany(2);
            PW_Role__c role = PW_TestDataFactoryPrograms.role().put('PW_Program__c', programs[0].Id).insertOne();
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .put('PW_Role__c', role.Id)
                .put('PW_Capacity__c', 10)
                .put('PW_Start__c', Datetime.now())
                .put('PW_End__c', Datetime.now().addHours(3))
                .insertOne();
            List<Decimal> hours = new List<Decimal>{ 10, 10, 5 };
            List<Map<SObjectField, Object>> rowsToSave = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < 8; index++) {
                Boolean inChapter = index < 3;
                rowsToSave.add(
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => shift.Id,
                        PW_Assignment__c.PW_Contact__c => inChapter ? volunteers[index].Id : others[index - 3].Id,
                        PW_Assignment__c.PW_Status__c => 'Confirmed',
                        PW_Assignment__c.PW_Hours__c => inChapter ? hours[index] : 0,
                        PW_Assignment__c.PW_Hours_Status__c => inChapter ? 'Approved' : 'Pending'
                    }
                );
            }
            PW_TestDataFactoryScheduling.assignment().insertRows(rowsToSave);

            Test.startTest();
            rows = SERVICE.listChapters(null);
            Assert.isTrue(Limits.getQueries() <= 6, 'listChapters should stay within 6 SOQL queries');
            Assert.areEqual(0, Limits.getDmlStatements(), 'listChapters should not write');
            Test.stopTest();

            PW_DateRangeDto backwards = new PW_DateRangeDto();
            backwards.startDate = Date.today().addDays(10);
            backwards.endDate = Date.today();
            Assert.areEqual(
                VALIDATION,
                refusal('list', backwards, null),
                'A range that ends before it starts is refused'
            );
        }
        Assert.areEqual(2, rows.size(), 'Both chapters are listed');
        Assert.areEqual('Lakeside Chapter', rows[0].name, 'Chapters are by name');
        Assert.areEqual(0, rows[0].volunteers, 'Lakeside has no volunteers');
        Assert.areEqual(0, rows[0].programs, 'Lakeside has no programs');
        Assert.areEqual(0, rows[0].hoursThisYear, 'Lakeside has no hours');
        Assert.areEqual(3, rows[1].volunteers, 'North has 3 volunteers');
        Assert.areEqual(2, rows[1].programs, 'North has 2 programs');
        Assert.areEqual(25, rows[1].hoursThisYear, 'North has 25 Approved hours');
        Assert.areEqual(0.80, rows[1].fillRate, 'North filled 8 of 10 spots');
        Assert.isNotNull(rows[1].coordinatorName, 'North names its coordinator');
    }

    @IsTest
    static void aChapterCoordinatorSeesOnlyTheirChapter() {
        User casey = userWith(new List<String>{ 'PW_Chapter_Coordinator' });
        System.runAs(userWith(new List<String>{ 'PW_Admin' })) {
            chapter('North Chapter', casey.Id);
            chapter('Lakeside Chapter', null);
        }
        System.runAs(casey) {
            chaptersOn();
            List<PW_ChapterViewDto> rows = SERVICE.listChapters(null);
            Assert.areEqual(1, rows.size(), 'Casey sees only the chapter she coordinates');
            Assert.areEqual('North Chapter', rows[0].name, 'It is North Chapter');
        }
    }

    @IsTest
    static void everyOrgWideStaffGroupSeesEveryChapter() {
        Map<String, User> staff = new Map<String, User>();
        for (String groupName : PW_ChaptersSharingMembers.staffGroups()) {
            staff.put(groupName, userWith(new List<String>{ groupName }));
        }
        System.runAs(userWith(new List<String>{ 'PW_Admin' })) {
            chapter('North Chapter', null);
            chapter('Lakeside Chapter', null);
        }
        Test.startTest();
        for (String groupName : staff.keySet()) {
            Assert.areEqual(2, chaptersSeenBy(staff.get(groupName)), groupName + ' sees every chapter');
        }
        Test.stopTest();
        Assert.areEqual(5, staff.size(), 'Five org-wide staff groups');
    }

    private static Integer chaptersSeenBy(User person) {
        Integer seen;
        System.runAs(person) {
            chaptersOn();
            Integer before = Limits.getQueries();
            seen = SERVICE.listChapters(null).size();
            Assert.isTrue(Limits.getQueries() - before <= 6, 'listChapters should stay within 6 SOQL queries');
        }
        return seen;
    }

    @IsTest
    static void chapterStaffSeeTheirChaptersAndNothingMore() {
        User casey = userWith(new List<String>{ 'PW_Chapter_Coordinator' });
        User dana = PW_TestDataFactory.user()
            .withAccess('PW_Chapter_Coordinator')
            .withAccess('PW_Grants_Admin_Coord')
            .insertOne();
        System.runAs(userWith(new List<String>{ 'PW_Admin' })) {
            chapter('North Chapter', casey.Id);
            PW_Chapter__c lakeside = chapter('Lakeside Chapter', null);
            chapter('River City Chapter', null);
            PW_TestDataFactoryPrograms.chapterStaff()
                .put('PW_Chapter__c', lakeside.Id)
                .put('PW_User__c', dana.Id)
                .insertOne();
        }
        System.runAs(dana) {
            chaptersOn();
            Assert.isTrue(Schema.SObjectType.PW_Program__c.isDeletable(), 'Dana may delete programs');
            Assert.isFalse(PW_ChaptersCoreSystem.isNationalStaff(), 'Dana is not national staff');
            List<PW_ChapterViewDto> rows = SERVICE.listChapters(null);
            Assert.areEqual(1, rows.size(), 'Dana sees only the chapter she is staff of');
            Assert.areEqual('Lakeside Chapter', rows[0].name, 'It is Lakeside Chapter');
        }
        System.runAs(casey) {
            Assert.isFalse(PW_ChaptersCoreSystem.isNationalStaff(), 'Only Casey\'s own assignments count');
        }
    }

    @IsTest
    static void listChaptersTakes200Chapters() {
        User casey = userWith(new List<String>{ 'PW_Chapter_Coordinator' });
        User runner = userWith(new List<String>{ 'PW_Admin' });
        System.runAs(runner) {
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < 200; index++) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Chapter__c.PW_Coordinator__c => Math.mod(index, 2) == 0 ? casey.Id : null
                    }
                );
            }
            PW_TestDataFactoryPrograms.chapter().insertRows(rows);
        }
        Test.startTest();
        Assert.areEqual(200, chaptersSeenBy(runner), 'National staff see all 200');
        Assert.areEqual(100, chaptersSeenBy(casey), 'Casey sees the 100 she coordinates');
        Test.stopTest();
        System.runAs(runner) {
            Assert.isTrue(Limits.getCpuTime() <= 3000, 'listChapters should stay within 3000 ms of CPU');
        }
    }

    @IsTest
    static void assignToChapterMovesProgramsAndVolunteers() {
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            chaptersOn();
            PW_Chapter__c riverCity = chapter('River City Chapter', null);
            PW_Program__c tutoring = PW_TestDataFactoryPrograms.program().insertOne();
            Contact ana = person('Ruiz');
            PW_ChapterAssignmentDto request = new PW_ChapterAssignmentDto();
            request.chapterId = riverCity.Id;
            request.recordIds = new List<Id>{ tutoring.Id, ana.Id };

            List<PW_RecordResultDto> results = SERVICE.assignToChapter(request);

            Assert.areEqual(2, results.size(), 'One result per record');
            for (PW_RecordResultDto result : results) {
                Assert.isTrue(result.success, 'Each record moved: ' + result.recordId);
            }
            Assert.areEqual(
                riverCity.Id,
                [SELECT PW_Chapter__c FROM PW_Program__c WHERE Id = :tutoring.Id].PW_Chapter__c,
                'The program moved'
            );
            Assert.areEqual(
                riverCity.Id,
                [SELECT PW_Chapter__c FROM Contact WHERE Id = :ana.Id].PW_Chapter__c,
                'Ana moved'
            );
            Assert.areEqual(
                new Set<Id>{ tutoring.Id, ana.Id },
                new Set<Id>(shared),
                'Both are shared with the chapter'
            );
        }
    }

    @IsTest
    static void assignToChapterRefusesWhatCannotMove() {
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            chaptersOn();
            PW_Chapter__c riverCity = chapter('River City Chapter', null);
            PW_ChapterAssignmentDto wrong = new PW_ChapterAssignmentDto();
            wrong.chapterId = riverCity.Id;
            wrong.recordIds = new List<Id>{ PW_TestDataFactory.account().insertMany(1)[0].Id };
            PW_ChapterAssignmentDto tooMany = new PW_ChapterAssignmentDto();
            tooMany.chapterId = riverCity.Id;
            tooMany.recordIds = new List<Id>(new Map<Id, Contact>(PW_TestDataFactory.createContacts(201)).keySet());
            PW_ChapterAssignmentDto noChapter = new PW_ChapterAssignmentDto();
            noChapter.recordIds = new List<Id>();

            Assert.areEqual(
                'PW_Error_Chp_Wrong_Object',
                refusal('assign', wrong, null),
                'An Account cannot belong to a chapter'
            );
            Assert.areEqual('PW_Error_Too_Many', refusal('assign', tooMany, null), 'More than 200 records is too many');
            Assert.areEqual(VALIDATION, refusal('assign', noChapter, null), 'A chapter is required');
            Assert.areEqual(0, [SELECT COUNT() FROM Contact WHERE PW_Chapter__c != NULL], 'No volunteer moved');
        }
    }

    @IsTest
    static void assignToChapterTakes200InOneCall() {
        System.runAs(userWith(new List<String>{ 'PW_Coordinator' })) {
            chaptersOn();
            PW_ChapterAssignmentDto request = new PW_ChapterAssignmentDto();
            request.chapterId = chapter('River City Chapter', null).Id;
            request.recordIds = new List<Id>(new Map<Id, Contact>(PW_TestDataFactory.createContacts(200)).keySet());

            Test.startTest();
            List<PW_RecordResultDto> results = SERVICE.assignToChapter(request);
            Assert.isTrue(Limits.getQueries() <= 5, 'assignToChapter should stay within 5 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 6, 'assignToChapter should stay within 6 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 2500, 'assignToChapter should stay within 2500 ms of CPU');
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'One result per volunteer');
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM Contact WHERE PW_Chapter__c = :request.chapterId],
                'All 200 moved'
            );
        }
    }

    @IsTest
    static void everyOperationAnswersFeatureOffWhileChaptersAreOff() {
        System.runAs(userWith(new List<String>{ 'PW_Admin' })) {
            PW_ChaptersCoreViews.chaptersOnOverride = false;
            Contact ana = person('Ruiz');
            PW_Chapter__c north = chapter('North Chapter', null);
            PW_ChapterAssignmentDto request = new PW_ChapterAssignmentDto();
            request.chapterId = north.Id;
            request.recordIds = new List<Id>{ ana.Id };
            String off = 'PW_Error_Feature_Off';
            Assert.areEqual(off, refusal('save', draft('Valley Chapter', null), null), 'saveChapter is off');
            Assert.areEqual(off, refusal('list', null, null), 'listChapters is off');
            Assert.areEqual(off, refusal('assign', request, null), 'assignToChapter is off');
            Assert.areEqual(off, refusal('mine', signedIn(ana.Id), null), 'listMyChapters is off');
            Assert.areEqual(
                off,
                refusal('follow', signedIn(ana.Id), new List<Id>{ north.Id }),
                'followChapters is off'
            );
            Assert.isTrue(SERVICE.listPublicChapters().isEmpty(), 'No public chapters while off');
            PW_ChaptersCoreViews.chaptersOnOverride = null;
            Assert.isNotNull(SERVICE.listPublicChapters(), 'The setting decides without an override');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Chapter_Follow__c], 'No follow is made');
    }

    @IsTest
    static void publicChaptersShowOnlyActiveChapters() {
        System.runAs(userWith(new List<String>{ 'PW_Admin' })) {
            chapter('North Chapter', null);
            chapter('River City Chapter', null);
            PW_TestDataFactoryPrograms.chapter().put('Name', 'Old Town Chapter').put('PW_Active__c', false).insertOne();
        }
        System.runAs(userWith(new List<String>())) {
            chaptersOn();
            Test.startTest();
            List<PW_PublicChapterDto> chapters = SERVICE.listPublicChapters();
            Assert.isTrue(Limits.getQueries() <= 1, 'listPublicChapters should stay within 1 SOQL query');
            Test.stopTest();
            Assert.areEqual(
                new Set<String>{ 'North Chapter', 'River City Chapter' },
                namesOf(chapters),
                'Only active chapters'
            );
            Assert.areEqual('East', chapters[0].region, 'The region is shown');
        }
    }

    @IsTest
    static void aVolunteerListsAndReplacesTheChaptersTheyFollow() {
        Contact ana;
        Contact ben;
        List<PW_Chapter__c> chapters;
        System.runAs(userWith(new List<String>{ 'PW_Admin' })) {
            chapters = new List<PW_Chapter__c>{
                chapter('North Chapter', null),
                chapter('River City Chapter', null),
                chapter('Lakeside Chapter', null)
            };
            ana = person('Ruiz');
            ben = person('Cole');
            PW_TestDataFactoryPrograms.chapterFollow()
                .put('PW_Chapter__c', chapters[0].Id)
                .put('PW_Contact__c', ana.Id)
                .insertOne();
            PW_TestDataFactoryPrograms.chapterFollow()
                .put('PW_Chapter__c', chapters[1].Id)
                .put('PW_Contact__c', ana.Id)
                .insertOne();
            PW_TestDataFactoryPrograms.chapterFollow()
                .put('PW_Chapter__c', chapters[2].Id)
                .put('PW_Contact__c', ben.Id)
                .insertOne();
        }
        System.runAs(userWith(new List<String>())) {
            chaptersOn();
            Assert.areEqual(
                new Set<String>{ 'North Chapter', 'River City Chapter' },
                namesOf(SERVICE.listMyChapters(signedIn(ana.Id))),
                'Ana follows North and River City'
            );

            List<PW_PublicChapterDto> now = SERVICE.followChapters(
                signedIn(ana.Id),
                new List<Id>{ chapters[1].Id, chapters[2].Id }
            );

            Assert.areEqual(
                new Set<String>{ 'Lakeside Chapter', 'River City Chapter' },
                namesOf(now),
                'The answer lists the new set'
            );
            Assert.areEqual('Lakeside Chapter', now[0].name, 'The answer is by name');
            Assert.areEqual(
                NOT_AUTHORIZED,
                refusal('follow', signedIn(ana.Id), new List<Id>{ ben.Id }),
                'A Contact Id is not a chapter'
            );
            Assert.areEqual(NOT_AUTHORIZED, refusal('mine', null, null), 'No identity is refused');
            Assert.areEqual(VALIDATION, refusal('follow', signedIn(ana.Id), null), 'A list is required');
        }
        Assert.areEqual(
            2,
            [SELECT COUNT() FROM PW_Chapter_Follow__c WHERE PW_Contact__c = :ana.Id],
            'Ana follows two chapters'
        );
        Assert.areEqual(
            0,
            [
                SELECT COUNT()
                FROM PW_Chapter_Follow__c
                WHERE PW_Contact__c = :ana.Id AND PW_Chapter__c = :chapters[0].Id
            ],
            'North is gone'
        );
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Chapter_Follow__c WHERE PW_Contact__c = :ben.Id],
            'Ben is unchanged'
        );
    }

    @IsTest
    static void aVolunteerFollows20ChaptersInOneCall() {
        Contact ana;
        List<Id> twenty;
        System.runAs(userWith(new List<String>{ 'PW_Admin' })) {
            ana = person('Ruiz');
            List<PW_Chapter__c> chapters = PW_TestDataFactoryPrograms.chapter().insertMany(26);
            twenty = new List<Id>();
            for (Integer index = 0; index < 20; index++) {
                twenty.add(chapters[index].Id);
            }
            List<Map<SObjectField, Object>> old = new List<Map<SObjectField, Object>>();
            for (Integer index = 20; index < 25; index++) {
                old.add(
                    new Map<SObjectField, Object>{
                        PW_Chapter_Follow__c.PW_Chapter__c => chapters[index].Id,
                        PW_Chapter_Follow__c.PW_Contact__c => ana.Id
                    }
                );
            }
            PW_TestDataFactoryPrograms.chapterFollow().insertRows(old);
            twenty.add(chapters[25].Id);
        }
        System.runAs(userWith(new List<String>())) {
            chaptersOn();
            Assert.areEqual(VALIDATION, refusal('follow', signedIn(ana.Id), twenty), '21 chapters is too many');
            twenty.remove(20);
            Test.startTest();
            List<PW_PublicChapterDto> now = SERVICE.followChapters(signedIn(ana.Id), twenty);
            Assert.isTrue(Limits.getQueries() <= 2, 'followChapters should stay within 2 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'followChapters should stay within 2 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 300, 'followChapters should stay within 300 ms of CPU');
            Test.stopTest();
            Assert.areEqual(20, now.size(), 'The answer lists 20 chapters');
        }
        Assert.areEqual(
            20,
            [SELECT COUNT() FROM PW_Chapter_Follow__c WHERE PW_Contact__c = :ana.Id],
            'Ana follows exactly 20'
        );
    }
}
