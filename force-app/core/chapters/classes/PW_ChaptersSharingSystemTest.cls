@IsTest(testFor='ApexClass:PW_ChaptersSharingSystem')
private class PW_ChaptersSharingSystemTest {
    @IsTest
    static void writesGroupsMembersAndShares() {
        User casey = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Chapter_Coordinator' }
        );
        User runner = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Group made = new Group(Name = 'Chapter Test', DeveloperName = 'PW_Chapter_Test', Type = 'Regular');
        System.runAs(runner) {
            PW_ChaptersSharingSystem.saveGroups(new List<Group>{ made }, new List<PW_Chapter__c>());
            PW_ChaptersSharingSystem.replaceMembers(
                new List<GroupMember>(),
                new List<GroupMember>{ new GroupMember(GroupId = made.Id, UserOrGroupId = casey.Id) }
            );
            Assert.areEqual(
                made.Id,
                PW_ChaptersSharingSystem.groupsNamed(new Set<String>{ 'PW_Chapter_Test' }).get('PW_Chapter_Test').Id,
                'The group is read by name'
            );
            List<GroupMember> members = PW_ChaptersSharingSystem.membersOf(new Set<Id>{ made.Id });
            Assert.areEqual(1, members.size(), 'Casey is a member');
            PW_ChaptersSharingSystem.replaceMembers(members, new List<GroupMember>());
            Assert.isTrue(PW_ChaptersSharingSystem.membersOf(new Set<Id>{ made.Id }).isEmpty(), 'Casey is removed');
        }
        System.runAs(runner) {
            PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().insertOne();
            PW_ChaptersSharingSystem.saveGroups(
                new List<Group>(),
                new List<PW_Chapter__c>{ new PW_Chapter__c(Id = north.Id, PW_Sharing_Group_Id__c = made.Id) }
            );
            PW_Program__c program = PW_TestDataFactoryPrograms.program().put('PW_Chapter__c', north.Id).insertOne();
            Set<Id> groupIds = new Set<Id>{ made.Id };
            List<SObject> records = new List<SObject>{
                PW_TestDataFactory.contact().insertMany(1)[0],
                program,
                PW_TestDataFactoryScheduling.timeEntry().insertMany(1)[0],
                PW_TestDataFactoryIntake.application().insertMany(1)[0],
                PW_TestDataFactoryScheduling.placement().insertMany(1)[0],
                PW_TestDataFactoryPartners.teamDayRequest().insertMany(1)[0]
            };
            for (SObject record : records) {
                List<SObject> found = PW_ChaptersSharingSystem.recordsWithShares(
                    record.getSObjectType(),
                    new Set<Id>{ record.Id },
                    groupIds
                );
                Assert.areEqual(1, found.size(), 'Each kind of chapter record is read: ' + record.getSObjectType());
            }
            SObject share = new PW_Program__Share(
                ParentId = program.Id,
                UserOrGroupId = made.Id,
                AccessLevel = 'Edit',
                RowCause = PW_ChaptersSharingSystem.REASON
            );
            Assert.areEqual(
                1,
                PW_ChaptersSharingSystem.replaceShares(new List<SObject>(), new List<SObject>{ share }),
                'The share is written'
            );
            Assert.areEqual(
                1,
                PW_ChaptersSharingSystem.replaceShares(new List<SObject>{ share }, new List<SObject>()),
                'The share is removed'
            );
        }
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Program__Share WHERE RowCause = 'PW_Chapter_Member__c'],
            'No chapter share is left'
        );
    }
}
