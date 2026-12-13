@IsTest(testFor='ApexClass:PW_ChaptersSharingService, ApexClass:PW_ChaptersSharingPlan')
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

    // Contact shares can be written only where the org's Contact default is Private or Read.
    private static Boolean contactSharesWork() {
        String contactAccess = [SELECT DefaultContactAccess FROM Organization LIMIT 1].DefaultContactAccess;
        return contactAccess == 'None' || contactAccess == 'Read';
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
            Assert.isTrue(Limits.getQueries() <= 3, 'recalculateSharing should stay within 3 SOQL queries');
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
            Assert.isTrue(Limits.getQueries() <= 3, 'recalculateSharing should stay within 3 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 3, 'recalculateSharing should stay within 3 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 2000, 'recalculateSharing should stay within 2000 ms of CPU');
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
        User runner = admin();
        PW_Chapter__c riverCity;
        PW_Chapter__c north;
        PW_Program__c tutoring;
        Contact ana;
        PW_Time_Entry__c entry;
        System.runAs(runner) {
            riverCity = chapter('River City Chapter', coordinatorUser().Id);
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
            Integer changed = SERVICE.shareChapterRecords(new List<Id>{ tutoring.Id, ana.Id, entry.Id });
            Assert.isTrue(Limits.getQueries() <= 8, 'shareChapterRecords should stay within 8 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'shareChapterRecords should stay within 2 DML statements');
            Test.stopTest();
            Assert.areEqual(contactSharesWork() ? 4 : 3, changed, 'One old share removed and the new ones written');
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
        Assert.areEqual(
            contactSharesWork() ? 1 : 0,
            [
                SELECT COUNT()
                FROM ContactShare
                WHERE ContactId = :ana.Id AND UserOrGroupId = :riverGroup AND RowCause = 'Manual'
            ],
            'River City shares Ana where the org allows Contact shares'
        );
    }

    @IsTest
    static void twoHundredVolunteersAreSharedInOneCall() {
        User runner = admin();
        PW_Chapter__c riverCity;
        System.runAs(runner) {
            riverCity = chapter('River City Chapter', null);
            SERVICE.recalculateSharing(new List<Id>{ riverCity.Id });
        }
        System.runAs(runner) {
            List<Id> people = new List<Id>(
                new Map<Id, Contact>(PW_TestDataFactory.contact().put('PW_Chapter__c', riverCity.Id).insertMany(200))
                    .keySet()
            );
            Test.startTest();
            Integer changed = SERVICE.shareChapterRecords(people);
            Assert.isTrue(Limits.getQueries() <= 8, 'shareChapterRecords should stay within 8 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() <= 2, 'shareChapterRecords should stay within 2 DML statements');
            Assert.isTrue(Limits.getCpuTime() <= 3000, 'shareChapterRecords should stay within 3000 ms of CPU');
            Test.stopTest();
            Assert.areEqual(
                contactSharesWork() ? 200 : 0,
                changed,
                'One share per volunteer where the org allows Contact shares'
            );
        }
    }
}
