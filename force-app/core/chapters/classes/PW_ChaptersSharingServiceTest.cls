@IsTest(
    testFor='ApexClass:PW_ChaptersSharingService, ApexClass:PW_ChaptersSharingPlan, ApexClass:PW_ChaptersSharingMembers, ApexClass:PW_ChaptersSharingPeople'
)
private class PW_ChaptersSharingServiceTest {
    private static final PW_ChaptersSharingService SERVICE = new PW_ChaptersSharingService();

    private static User userWith(List<String> accessNames) {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', accessNames);
    }

    private static User coordinatorUser() {
        return userWith(new List<String>{ 'PW_Chapter_Coordinator' });
    }

    private static User admin() {
        return userWith(new List<String>{ 'PW_Admin' });
    }

    private static PW_Chapter__c chapter(String name, Id coordinatorId) {
        return PW_TestDataFactoryPrograms.chapter()
            .put('Name', name)
            .put('PW_Coordinator__c', coordinatorId)
            .insertOne();
    }

    private static Id groupOf(Id chapterId) {
        return (Id) [SELECT PW_Sharing_Group_Id__c FROM PW_Chapter__c WHERE Id = :chapterId].PW_Sharing_Group_Id__c;
    }

    private static Set<Id> membersOf(Id groupId) {
        Set<Id> userIds = new Set<Id>();
        for (GroupMember member : [SELECT UserOrGroupId FROM GroupMember WHERE GroupId = :groupId]) {
            userIds.add(member.UserOrGroupId);
        }
        return userIds;
    }

    private static Id allStaffGroup() {
        return [SELECT Id FROM Group WHERE DeveloperName = 'PW_All_Staff'].Id;
    }

    private static String refusal(String operation, List<Id> ids) {
        try {
            if (operation == 'recalculate') {
                SERVICE.recalculateSharing(ids);
            } else {
                SERVICE.shareChapterRecords(ids);
            }
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void recalculateKeepsTheCoordinatorAsTheGroupsOnlyMember() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        User casey = coordinatorUser();
        User dana = coordinatorUser();
        User runner = admin();
        PW_Chapter__c riverCity;
        System.runAs(runner) {
            riverCity = chapter('River City Chapter', casey.Id);
        }
        System.runAs(runner) {
            Test.startTest();
            Assert.areEqual(
                1,
                SERVICE.recalculateSharing(new List<Id>{ riverCity.Id }),
                'One chapter is brought in step'
            );
            Assert.isTrue(Limits.getQueries() <= 5, 'recalculateSharing should stay within 5 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 3, 'recalculateSharing should stay within 3 DML statements');
            Test.stopTest();
        }
        Id groupId = groupOf(riverCity.Id);
        Assert.areEqual('Regular', [SELECT Type FROM Group WHERE Id = :groupId].Type, 'The chapter has a public group');
        Assert.areEqual(
            casey.Id,
            [SELECT UserOrGroupId FROM GroupMember WHERE GroupId = :groupId].UserOrGroupId,
            'Casey is the only member'
        );
        System.runAs(runner) {
            update new PW_Chapter__c(Id = riverCity.Id, PW_Coordinator__c = dana.Id);
        }
        System.runAs(runner) {
            Assert.areEqual(2, SERVICE.syncMembers(new List<Id>{ riverCity.Id }), 'Casey leaves and Dana joins');
            Assert.areEqual(
                1,
                SERVICE.recalculateSharing(new List<Id>{ riverCity.Id }),
                'Asking again changes no group'
            );
        }
        Assert.areEqual(
            dana.Id,
            [SELECT UserOrGroupId FROM GroupMember WHERE GroupId = :groupId].UserOrGroupId,
            'Dana is the only member'
        );
        Assert.areEqual(groupId, groupOf(riverCity.Id), 'The chapter keeps its group');
    }

    @IsTest
    static void recalculateTakes200ChaptersInOneCall() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        List<User> coordinators = new List<User>{ coordinatorUser(), coordinatorUser(), coordinatorUser() };
        User runner = admin();
        List<Id> chapterIds = new List<Id>();
        System.runAs(runner) {
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < 200; index++) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Chapter__c.PW_Coordinator__c => coordinators[Math.mod(index, 3)].Id
                    }
                );
            }
            chapterIds.addAll(
                new Map<Id, PW_Chapter__c>(PW_TestDataFactoryPrograms.chapter().insertRows(rows)).keySet()
            );
        }
        System.runAs(runner) {
            Test.startTest();
            Assert.areEqual(200, SERVICE.recalculateSharing(chapterIds), 'All 200 chapters are brought in step');
            Assert.isTrue(Limits.getQueries() <= 5, 'recalculateSharing should stay within 5 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 3, 'recalculateSharing should stay within 3 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 3000, 'recalculateSharing should stay within 3000 ms of CPU');
            Test.stopTest();
        }
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM GroupMember WHERE Group.DeveloperName LIKE 'PW_Chapter_%'],
            'Each group has one member'
        );
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Chapter__c WHERE PW_Sharing_Group_Id__c = NULL],
            'Each chapter has its group'
        );
    }

    @IsTest
    static void tooManyOrWrongIdsAreRefused() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        System.runAs(admin()) {
            List<Id> chapterIds = new List<Id>(
                new Map<Id, PW_Chapter__c>(PW_TestDataFactoryPrograms.chapter().insertMany(201)).keySet()
            );
            Assert.areEqual(
                'PW_Error_Too_Many',
                refusal('recalculate', chapterIds),
                'More than 200 chapters is too many'
            );
            Assert.areEqual('PW_Error_Too_Many', refusal('share', chapterIds), 'More than 200 records is too many');
            Id acme = PW_TestDataFactory.account().insertMany(1)[0].Id;
            Assert.areEqual(
                'PW_Error_Chp_Wrong_Object',
                refusal('share', new List<Id>{ acme }),
                'An Account cannot be shared'
            );
            Assert.areEqual(0, SERVICE.recalculateSharing(null), 'No chapters, nothing to do');
            Assert.areEqual(0, SERVICE.shareChapterRecords(new List<Id>()), 'No records, nothing to do');
        }
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Program__Share WHERE RowCause = 'PW_Chapter_Member__c'],
            'No share is written'
        );
    }

    @IsTest
    static void recordsAreSharedWithTheirChapterAndOldSharesTakenBack() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        User runner = admin();
        User casey = coordinatorUser();
        PW_Chapter__c riverCity;
        PW_Chapter__c north;
        PW_Program__c tutoring;
        Contact ana;
        PW_Time_Entry__c entry;
        System.runAs(runner) {
            riverCity = chapter('River City Chapter', casey.Id);
            north = chapter('North Chapter', null);
            SERVICE.recalculateSharing(new List<Id>{ riverCity.Id, north.Id });
        }
        System.runAs(runner) {
            tutoring = PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', north.Id).insertOne();
            SERVICE.shareChapterRecords(new List<Id>{ tutoring.Id });
            update new PW_Program__c(Id = tutoring.Id, PW_Chapter__c = riverCity.Id);
            ana = PW_TestDataFactory.contact().put('PW_Chapter__c', riverCity.Id).insertMany(1)[0];
            entry = PW_TestDataFactoryScheduling.timeEntry()
                .withContact(ana.Id)
                .put('PW_Chapter__c', riverCity.Id)
                .insertMany(1)[0];

            Test.startTest();
            Integer changed = SERVICE.shareChapterRecords(new List<Id>{ tutoring.Id, entry.Id });
            Assert.isTrue(Limits.getQueries() <= 8, 'shareChapterRecords should stay within 8 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'shareChapterRecords should stay within 2 DML statements');
            Test.stopTest();
            Assert.areEqual(3, changed, 'One old share removed and two new ones written');
        }
        Id riverGroup = groupOf(riverCity.Id);
        Id northGroup = groupOf(north.Id);
        Assert.areEqual(
            'Edit',
            [
                SELECT AccessLevel
                FROM PW_Program__Share
                WHERE ParentId = :tutoring.Id AND UserOrGroupId = :riverGroup AND RowCause = 'PW_Chapter_Member__c'
            ]
            .AccessLevel,
            'River City shares the program'
        );
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Program__Share WHERE ParentId = :tutoring.Id AND UserOrGroupId = :northGroup],
            'North no longer does'
        );
        Assert.areEqual(
            1,
            [SELECT COUNT() FROM PW_Time_Entry__Share WHERE ParentId = :entry.Id AND UserOrGroupId = :riverGroup],
            'River City shares the time entry'
        );
    }

    @IsTest
    static void twoHundredRecordsAreSharedInOneCall() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        User runner = admin();
        PW_Chapter__c riverCity;
        System.runAs(runner) {
            riverCity = chapter('River City Chapter', null);
            SERVICE.recalculateSharing(new List<Id>{ riverCity.Id });
        }
        System.runAs(runner) {
            List<Id> records = new List<Id>(
                new Map<Id, PW_Program__c>(
                        PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', riverCity.Id).insertMany(150)
                    )
                    .keySet()
            );
            records.addAll(
                new Map<Id, Contact>(
                        PW_TestDataFactory.contact()
                            .put('PW_Chapter__c', riverCity.Id)
                            .put('PW_Volunteer_Status__c', null)
                            .insertMany(50)
                    )
                    .keySet()
            );
            Test.startTest();
            Integer changed = SERVICE.shareChapterRecords(records);
            Assert.isTrue(Limits.getQueries() <= 8, 'shareChapterRecords should stay within 8 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'shareChapterRecords should stay within 2 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 3000, 'shareChapterRecords should stay within 3000 ms of CPU');
            Test.stopTest();
            Assert.areEqual(150, changed, 'One share per program; Contacts that are not volunteers get none');
        }
        Assert.areEqual(
            150,
            [SELECT COUNT() FROM PW_Program__Share WHERE RowCause = 'PW_Chapter_Member__c'],
            'Each program is shared'
        );
    }

    @IsTest
    static void aChaptersStaffJoinTheChaptersGroup() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        User casey = coordinatorUser();
        User sam = userWith(new List<String>{ 'PW_Shift_Lead' });
        User lee = userWith(new List<String>{ 'PW_Event_Staff' });
        User runner = admin();
        PW_Chapter__c north;
        PW_Chapter_Staff__c leeStaff;
        System.runAs(runner) {
            north = chapter('North Chapter', casey.Id);
            SERVICE.recalculateSharing(new List<Id>{ north.Id });
            PW_TestDataFactoryPrograms.chapterStaff().withChapter(north.Id).withUser(sam.Id).insertOne();
            leeStaff = PW_TestDataFactoryPrograms.chapterStaff().withChapter(north.Id).withUser(lee.Id).insertOne();
        }
        System.runAs(runner) {
            SERVICE.syncMembers(new List<Id>{ north.Id });
        }
        Id groupId = groupOf(north.Id);
        Assert.areEqual(new Set<Id>{ casey.Id, sam.Id, lee.Id }, membersOf(groupId), 'Casey and the staff are members');
        System.runAs(runner) {
            delete leeStaff;
        }
        System.runAs(runner) {
            SERVICE.syncMembers(new List<Id>{ north.Id });
        }
        Assert.areEqual(new Set<Id>{ casey.Id, sam.Id }, membersOf(groupId), 'Lee leaves with the staff record');
    }

    @IsTest
    static void theAllStaffGroupFollowsTheStaffGroupsEvenWithChaptersOff() {
        PW_ChaptersSharingService.chaptersOnOverride = false;
        User sam = userWith(new List<String>{ 'PW_Shift_Lead' });
        User casey = coordinatorUser();
        User pat = userWith(new List<String>{ 'PW_Chapter_Coordinator', 'PW_Coordinator' });
        User runner = admin();
        Id allStaff = allStaffGroup();
        System.runAs(runner) {
            new PW_TestDataFactoryEngine(GroupMember.SObjectType)
                .saveRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            GroupMember.GroupId => allStaff,
                            GroupMember.UserOrGroupId => casey.Id
                        }
                    }
                );
        }
        System.runAs(runner) {
            Test.startTest();
            Assert.areEqual(0, SERVICE.recalculateSharing(new List<Id>()), 'With Chapters off no chapter is touched');
            Test.stopTest();
        }
        Set<Id> members = membersOf(allStaff);
        Assert.isTrue(members.containsAll(new Set<Id>{ sam.Id, pat.Id, runner.Id }), 'Org-wide staff are members');
        Assert.isFalse(members.contains(casey.Id), 'A user with only Chapter Coordinator never is');
    }

    @IsTest
    static void aRecordWithNoChapterIsSharedWithAllStaffUntilItHasOne() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        User runner = admin();
        PW_Chapter__c north;
        PW_Program__c tutoring;
        System.runAs(runner) {
            north = chapter('North Chapter', null);
            SERVICE.recalculateSharing(new List<Id>{ north.Id });
        }
        System.runAs(runner) {
            tutoring = PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', null).insertOne();
            List<Id> ids = new List<Id>{ tutoring.Id };
            Assert.areEqual(1, SERVICE.shareChapterRecords(ids), 'One all-staff share is written');
            Assert.areEqual(0, SERVICE.shareChapterRecords(ids), 'Sharing again changes nothing');
            Assert.areEqual(
                allStaffGroup(),
                [
                    SELECT UserOrGroupId
                    FROM PW_Program__Share
                    WHERE ParentId = :tutoring.Id AND RowCause = 'PW_All_Staff__c'
                ]
                .UserOrGroupId,
                'All staff share the program'
            );
            update new PW_Program__c(Id = tutoring.Id, PW_Chapter__c = north.Id);
            Assert.areEqual(2, SERVICE.shareChapterRecords(ids), 'The all-staff share goes and North\'s comes');
        }
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Program__Share WHERE ParentId = :tutoring.Id AND RowCause = 'PW_All_Staff__c'],
            'No all-staff share is left'
        );
    }

    @IsTest
    static void withChaptersOffEveryRecordIsSharedWithAllStaff() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        User runner = admin();
        PW_Chapter__c north;
        PW_Program__c tutoring;
        System.runAs(runner) {
            north = chapter('North Chapter', null);
            SERVICE.recalculateSharing(new List<Id>{ north.Id });
        }
        System.runAs(runner) {
            tutoring = PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', north.Id).insertOne();
            SERVICE.shareChapterRecords(new List<Id>{ tutoring.Id });
            PW_ChaptersSharingService.chaptersOnOverride = false;
            Assert.areEqual(
                2,
                SERVICE.shareChapterRecords(new List<Id>{ tutoring.Id }),
                'North\'s share goes and the all-staff share comes'
            );
        }
        PW_Program__Share share = [
            SELECT UserOrGroupId, AccessLevel, RowCause
            FROM PW_Program__Share
            WHERE ParentId = :tutoring.Id AND RowCause IN ('PW_Chapter_Member__c', 'PW_All_Staff__c')
        ];
        Assert.areEqual(allStaffGroup(), share.UserOrGroupId, 'All staff share the program');
        Assert.areEqual('Edit', share.AccessLevel, 'All staff can edit it');
    }

    @IsTest
    static void keep200ChaptersStaffInStepInOneCall() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        List<User> staff = new List<User>();
        for (Integer index = 0; index < 5; index++) {
            staff.add(userWith(new List<String>{ 'PW_Shift_Lead' }));
        }
        User runner = admin();
        List<Id> chapterIds;
        System.runAs(runner) {
            chapterIds = new List<Id>(
                new Map<Id, PW_Chapter__c>(PW_TestDataFactoryPrograms.chapter().insertMany(200)).keySet()
            );
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Id chapterId : chapterIds) {
                for (User member : staff) {
                    rows.add(
                        new Map<SObjectField, Object>{
                            PW_Chapter_Staff__c.PW_Chapter__c => chapterId,
                            PW_Chapter_Staff__c.PW_User__c => member.Id
                        }
                    );
                }
            }
            PW_TestDataFactoryPrograms.chapterStaff().insertRows(rows);
        }
        System.runAs(runner) {
            Test.startTest();
            Assert.areEqual(200, SERVICE.recalculateSharing(chapterIds), 'All 200 chapters are brought in step');
            Assert.isTrue(Limits.getQueries() <= 5, 'recalculateSharing should stay within 5 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 3, 'recalculateSharing should stay within 3 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 3000, 'recalculateSharing should stay within 3000 ms of CPU');
            Test.stopTest();
        }
        Assert.areEqual(
            1000,
            [SELECT COUNT() FROM GroupMember WHERE Group.DeveloperName LIKE 'PW_Chapter_%'],
            'Each chapter group holds its five staff'
        );
    }

    private static Contact volunteer(Id accountId, Boolean managesHousehold, Id chapterId) {
        return PW_TestDataFactory.contact()
            .put('AccountId', accountId)
            .put('PW_Manages_Household__c', managesHousehold)
            .put('PW_Chapter__c', chapterId)
            .insertMany(1)[0];
    }

    private static Integer volunteerShares(Set<Id> recordIds, Id groupId, String level) {
        if (PW_ChaptersSharingSystem.contactDefault() == 'ControlledByParent') {
            return [
                SELECT COUNT()
                FROM AccountShare
                WHERE
                    AccountId IN :recordIds
                    AND UserOrGroupId = :groupId
                    AND RowCause = 'Manual'
                    AND AccountAccessLevel = :level
            ];
        }
        return Database.countQueryWithBinds(
            'SELECT COUNT() FROM ContactShare WHERE ContactId IN :recordIds AND UserOrGroupId = :groupId AND RowCause = \'Manual\'',
            new Map<String, Object>{ 'recordIds' => recordIds, 'groupId' => groupId },
            AccessLevel.SYSTEM_MODE
        );
    }

    @IsTest
    static void volunteersAreSharedWithAllStaffAndTheirChapter() {
        PW_ChaptersSharingService.chaptersOnOverride = true;
        User runner = admin();
        PW_Chapter__c north;
        Contact ana;
        Contact ben;
        System.runAs(runner) {
            north = chapter('North Chapter', null);
            SERVICE.recalculateSharing(new List<Id>{ north.Id });
        }
        Boolean byAccount = PW_ChaptersSharingSystem.contactDefault() == 'ControlledByParent';
        System.runAs(runner) {
            List<Account> accounts = PW_TestDataFactory.account().insertMany(2);
            ana = volunteer(accounts[0].Id, true, north.Id);
            ben = volunteer(accounts[1].Id, false, null);
            Test.startTest();
            Integer changed = SERVICE.shareChapterRecords(new List<Id>{ ana.Id, ben.Id });
            Assert.isTrue(Limits.getQueries() <= 12, 'shareChapterRecords should stay within 12 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'shareChapterRecords should stay within 2 DML statements');
            Test.stopTest();
            Assert.areEqual(3, changed, 'Ana gets all staff and North, Ben gets all staff');
            Assert.areEqual(0, SERVICE.shareChapterRecords(new List<Id>{ ana.Id, ben.Id }), 'Nothing changes again');
            update new Contact(Id = ana.Id, PW_Chapter__c = null);
            Assert.areEqual(1, SERVICE.shareChapterRecords(new List<Id>{ ana.Id }), 'North\'s share goes with Ana');
        }
        Set<Id> anaRecord = new Set<Id>{ byAccount ? ana.AccountId : ana.Id };
        Set<Id> benRecord = new Set<Id>{ byAccount ? ben.AccountId : ben.Id };
        Assert.areEqual(1, volunteerShares(anaRecord, allStaffGroup(), 'Edit'), 'All staff can edit Ana\'s household');
        Assert.areEqual(0, volunteerShares(anaRecord, groupOf(north.Id), 'Edit'), 'North no longer shares Ana');
        Assert.areEqual(
            1,
            volunteerShares(benRecord, allStaffGroup(), byAccount ? 'Read' : 'Edit'),
            'A company Account is only read, so its other Contacts stay closed'
        );
    }

    @IsTest
    static void aVolunteerWithNoAccountGetsNoShare() {
        System.runAs(admin()) {
            PW_TriggerHandler.bypass('Contact');
            Contact noa = PW_TestDataFactory.contact().insertMany(1)[0];
            Contact visitor = PW_TestDataFactory.contact()
                .put('PW_Volunteer_Status__c', null)
                .put('AccountId', PW_TestDataFactory.account().insertMany(1)[0].Id)
                .insertMany(1)[0];
            Assert.areEqual(
                0,
                SERVICE.shareChapterRecords(new List<Id>{ noa.Id, visitor.Id }),
                'No Account, or not a volunteer: no share, and no error'
            );
        }
    }

    @IsTest
    static void twoHundredVolunteersWithHouseholdsAreSharedInOneCall() {
        System.runAs(admin()) {
            List<Account> households = PW_TestDataFactory.account().insertMany(200);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Account household : households) {
                rows.add(
                    new Map<SObjectField, Object>{
                        Contact.AccountId => household.Id,
                        Contact.PW_Manages_Household__c => true
                    }
                );
            }
            List<Id> people = new List<Id>(
                new Map<Id, Contact>(PW_TestDataFactory.contact().insertRows(rows)).keySet()
            );
            Test.startTest();
            Integer changed = SERVICE.shareChapterRecords(people);
            Assert.isTrue(Limits.getQueries() <= 12, 'shareChapterRecords should stay within 12 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'shareChapterRecords should stay within 2 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 3000, 'shareChapterRecords should stay within 3000 ms of CPU');
            Test.stopTest();
            Assert.areEqual(200, changed, 'Each volunteer is shared with all staff');
        }
    }
}
