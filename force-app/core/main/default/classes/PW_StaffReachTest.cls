/**
 * Tests what chapter and All Staff sharing shows staff on Placements and Team Day Requests (PLT-015,
 * A42). A share never gives more than a persona's object access, and the model gives shift leads
 * nothing on Placement and event staff nothing on Team Day Request. So neither the All Staff share nor
 * a chapter's Chapter Member share shows them these rows, even one that names them, while a
 * coordinator in the same groups still reads and edits them. Groups and shares are set up the way
 * CHP-007 keeps them, as PW_StaffSharingTest does; every read and write runs as the persona in user mode.
 */
@IsTest(critical=true)
private class PW_StaffReachTest {
    private static final Integer MANY = 200;
    private static final String PROFILE = 'Minimum Access - Salesforce';
    private static final String EDIT = 'Edit';

    private static User persona(String groupName) {
        return PW_TestDataFactory.createUser(PROFILE, new List<String>{ groupName });
    }

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static List<Id> idsOf(List<User> users) {
        List<Id> ids = new List<Id>();
        for (User member : users) {
            ids.add(member.Id);
        }
        return ids;
    }

    private static void addMembers(Id groupId, List<Id> memberIds) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Id memberId : memberIds) {
            rows.add(
                new Map<SObjectField, Object>{ GroupMember.GroupId => groupId, GroupMember.UserOrGroupId => memberId }
            );
        }
        new PW_TestDataFactoryEngine(GroupMember.SObjectType).saveRows(rows);
    }

    // The packaged PW_All_Staff group, filled as CHP-007 keeps it: every user with a staff group.
    private static Id allStaffGroup(List<User> staff) {
        Id groupId = [SELECT Id FROM Group WHERE DeveloperName = 'PW_All_Staff' WITH SYSTEM_MODE LIMIT 1].Id;
        System.runAs(runner()) {
            addMembers(groupId, idsOf(staff));
        }
        return groupId;
    }

    // A chapter's group as CHP-007 keeps it: its Chapter Staff users.
    private static Id chapterGroup(PW_Chapter__c chapter, List<User> staff) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (User member : staff) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Chapter_Staff__c.PW_Chapter__c => chapter.Id,
                    PW_Chapter_Staff__c.PW_User__c => member.Id
                }
            );
        }
        PW_TestDataFactoryPrograms.chapterStaff().insertRows(rows);
        Id groupId;
        System.runAs(runner()) {
            groupId = new PW_TestDataFactoryEngine(Group.SObjectType)
                    .saveRows(
                        new List<Map<SObjectField, Object>>{
                            new Map<SObjectField, Object>{
                                Group.Name => 'Chapter ' + chapter.Name,
                                Group.DeveloperName => 'PW_Chapter_' + chapter.Id,
                                Group.Type => 'Regular'
                            }
                        }
                    )[0]
                .Id;
            addMembers(groupId, idsOf(staff));
        }
        return groupId;
    }

    // Shares every record with every group, Read/Edit, for the reason given per group.
    private static void share(SObjectType shareType, List<SObject> records, Map<Id, String> reasonByGroup) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        Map<String, SObjectField> fields = shareType.getDescribe().fields.getMap();
        for (SObject record : records) {
            for (Id groupId : reasonByGroup.keySet()) {
                rows.add(
                    new Map<SObjectField, Object>{
                        fields.get('ParentId') => record.Id,
                        fields.get('UserOrGroupId') => groupId,
                        fields.get('AccessLevel') => EDIT,
                        fields.get('RowCause') => reasonByGroup.get(groupId)
                    }
                );
            }
        }
        new PW_TestDataFactoryEngine(shareType).saveRows(rows);
    }

    private static List<PW_Placement__c> placements(Integer count, Id supervisorId) {
        Contact ana = PW_TestDataFactory.contact().insertOne();
        PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < count; index++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Placement__c.PW_Contact__c => ana.Id,
                    PW_Placement__c.PW_Role__c => role.Id,
                    PW_Placement__c.PW_Supervisor_User__c => supervisorId
                }
            );
        }
        return PW_TestDataFactoryScheduling.placement().insertRows(rows);
    }

    private static List<PW_Team_Day_Request__c> requests(Integer count, Id chapterId) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer index = 0; index < count; index++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Team_Day_Request__c.PW_Company_Name__c => 'Acme Builders',
                    PW_Team_Day_Request__c.PW_Chapter__c => chapterId
                }
            );
        }
        return PW_TestDataFactoryPartners.teamDayRequest().insertRows(rows);
    }

    // How many rows a user-mode query finds. A persona with no access to the object finds none.
    private static Integer visible(String soql, Set<Id> ids) {
        try {
            return Database.countQueryWithBinds(soql, new Map<String, Object>{ 'ids' => ids }, AccessLevel.USER_MODE);
        } catch (QueryException noAccess) {
            return 0;
        }
    }

    private static Integer visiblePlacements(Set<Id> ids) {
        return visible('SELECT COUNT() FROM PW_Placement__c WHERE Id IN :ids', ids);
    }

    private static Integer visibleRequests(Set<Id> ids) {
        return visible('SELECT COUNT() FROM PW_Team_Day_Request__c WHERE Id IN :ids', ids);
    }

    private static Boolean trySave(List<SObject> records) {
        try {
            Database.update(records, true, AccessLevel.USER_MODE);
            return true;
        } catch (Exception refused) {
            return false;
        }
    }

    private static Set<Id> idSet(List<SObject> records) {
        return new Map<Id, SObject>(records).keySet();
    }

    @IsTest
    static void aShiftLeadCannotReadAnotherLeadsPlacementThroughAllStaff() {
        User leo = persona('PW_Shift_Lead');
        User lee = persona('PW_Shift_Lead');
        User casey = persona('PW_Coordinator');
        Id allStaff = allStaffGroup(new List<User>{ leo, lee, casey });
        List<PW_Placement__c> ana = placements(1, lee.Id);
        share(
            PW_Placement__Share.SObjectType,
            ana,
            new Map<Id, String>{ allStaff => Schema.PW_Placement__Share.RowCause.PW_All_Staff__c }
        );
        Set<Id> ids = idSet(ana);

        Integer leoFinds;
        Integer leeFinds;
        Boolean leoCanRead;
        Integer caseyFinds;
        Boolean caseySaved;
        Test.startTest();
        System.runAs(leo) {
            leoFinds = visiblePlacements(ids);
            leoCanRead = Schema.SObjectType.PW_Placement__c.isAccessible();
        }
        System.runAs(lee) {
            leeFinds = visiblePlacements(ids);
        }
        System.runAs(casey) {
            caseyFinds = visiblePlacements(ids);
            caseySaved = trySave(new List<SObject>{ new PW_Placement__c(Id = ana[0].Id, PW_Hours_Per_Week__c = 6) });
        }
        Test.stopTest();

        Assert.isFalse(leoCanRead, 'Shift leads have no Placement access (A42)');
        Assert.areEqual(0, leoFinds, 'Leo finds no Placement, and cannot open Ana\'s by its Id');
        Assert.areEqual(0, leeFinds, 'Lee does not see it either, though he is its Staff Supervisor: no own row (A42)');
        Assert.areEqual(1, caseyFinds, 'Casey still opens Ana\'s Placement');
        Assert.isTrue(caseySaved, 'Casey still edits it');
        Assert.areEqual(
            6,
            [SELECT PW_Hours_Per_Week__c FROM PW_Placement__c WHERE Id = :ana[0].Id WITH SYSTEM_MODE]
            .PW_Hours_Per_Week__c,
            'Casey\'s change is saved'
        );
    }

    @IsTest
    static void eventStaffCannotReadOrEditAnotherEventsTeamDayRequest() {
        User evan = persona('PW_Event_Staff');
        User casey = persona('PW_Coordinator');
        PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne();
        Id northGroup = chapterGroup(north, new List<User>{ evan, casey });
        Id allStaff = allStaffGroup(new List<User>{ evan, casey });
        List<PW_Team_Day_Request__c> acme = requests(1, north.Id);
        share(
            PW_Team_Day_Request__Share.SObjectType,
            acme,
            new Map<Id, String>{
                northGroup => Schema.PW_Team_Day_Request__Share.RowCause.PW_Chapter_Member__c,
                allStaff => Schema.PW_Team_Day_Request__Share.RowCause.PW_All_Staff__c
            }
        );
        Set<Id> ids = idSet(acme);

        Integer evanFinds;
        Boolean evanSaved;
        Integer caseyFinds;
        Boolean caseySaved;
        Test.startTest();
        System.runAs(evan) {
            evanFinds = visibleRequests(ids);
            evanSaved = trySave(new List<SObject>{ new PW_Team_Day_Request__c(Id = acme[0].Id, PW_Headcount__c = 25) });
        }
        System.runAs(casey) {
            caseyFinds = visibleRequests(ids);
            caseySaved = trySave(
                new List<SObject>{ new PW_Team_Day_Request__c(Id = acme[0].Id, PW_Headcount__c = 30) }
            );
        }
        Test.stopTest();

        Assert.areEqual(0, evanFinds, 'Evan finds no request');
        Assert.isFalse(evanSaved, 'Evan\'s save is refused for lack of access');
        Assert.areEqual(1, caseyFinds, 'Casey still opens Acme\'s request');
        Assert.isTrue(caseySaved, 'Casey still edits it');
        Assert.areEqual(
            30,
            [SELECT PW_Headcount__c FROM PW_Team_Day_Request__c WHERE Id = :acme[0].Id WITH SYSTEM_MODE]
            .PW_Headcount__c,
            'Only Casey\'s headcount is saved'
        );
    }

    @IsTest
    static void neitherShareShowsTwoHundredRowsToALeadOrEventStaff() {
        User leo = persona('PW_Shift_Lead');
        User evan = persona('PW_Event_Staff');
        User casey = persona('PW_Coordinator');
        PW_Chapter__c north = PW_TestDataFactoryPrograms.chapter().put('Name', 'North').insertOne();
        Id northGroup = chapterGroup(north, new List<User>{ leo, evan, casey });
        Id allStaff = allStaffGroup(new List<User>{ leo, evan, casey });
        List<PW_Placement__c> placed = placements(MANY, leo.Id);
        List<PW_Team_Day_Request__c> asked = requests(MANY, north.Id);
        share(
            PW_Placement__Share.SObjectType,
            placed,
            new Map<Id, String>{
                northGroup => Schema.PW_Placement__Share.RowCause.PW_Chapter_Member__c,
                allStaff => Schema.PW_Placement__Share.RowCause.PW_All_Staff__c
            }
        );
        share(
            PW_Team_Day_Request__Share.SObjectType,
            asked,
            new Map<Id, String>{
                northGroup => Schema.PW_Team_Day_Request__Share.RowCause.PW_Chapter_Member__c,
                allStaff => Schema.PW_Team_Day_Request__Share.RowCause.PW_All_Staff__c
            }
        );
        Set<Id> placementIds = idSet(placed);
        Set<Id> requestIds = idSet(asked);
        List<SObject> placementEdits = new List<SObject>();
        List<SObject> requestEdits = new List<SObject>();
        for (Integer index = 0; index < MANY; index++) {
            placementEdits.add(new PW_Placement__c(Id = placed[index].Id, PW_Hours_Per_Week__c = 4));
            requestEdits.add(new PW_Team_Day_Request__c(Id = asked[index].Id, PW_Headcount__c = 12));
        }

        Integer leoFinds;
        Integer evanFinds;
        Integer caseyPlacements;
        Integer caseyRequests;
        Boolean caseySaved;
        Test.startTest();
        System.runAs(leo) {
            leoFinds = visiblePlacements(placementIds);
        }
        System.runAs(evan) {
            evanFinds = visibleRequests(requestIds);
        }
        System.runAs(casey) {
            caseyPlacements = visiblePlacements(placementIds);
            caseyRequests = visibleRequests(requestIds);
            caseySaved = trySave(placementEdits) && trySave(requestEdits);
        }
        Test.stopTest();

        Assert.areEqual(0, leoFinds, 'The shift lead finds none of 200 Placements, even those he supervises');
        Assert.areEqual(0, evanFinds, 'The event staff member finds none of 200 Team Day Requests');
        Assert.areEqual(MANY, caseyPlacements, 'The coordinator reads every Placement');
        Assert.areEqual(MANY, caseyRequests, 'The coordinator reads every Team Day Request');
        Assert.isTrue(caseySaved, 'The coordinator edits all 400 rows');
        Assert.areEqual(
            MANY,
            [SELECT COUNT() FROM PW_Team_Day_Request__c WHERE PW_Headcount__c = 12 WITH SYSTEM_MODE],
            'Every request has the new headcount'
        );
    }
}
