/**
 * Tests the staff sharing model (PLT-002, option A): who can read and change programs and the records
 * they control. Each chapter's public group holds its Chapter Coordinator and its Chapter Staff, and
 * programs in the chapter are shared with it Read/Edit; programs with no chapter (and every program
 * while Chapters is off) are shared Read/Edit with the packaged PW_All_Staff group. Group membership
 * and shares are set up here the way Chapters.recalculateSharing and shareChapterRecords keep them
 * (CHP-007), so these tests prove the model and the persona access, not the sharing service. Writes
 * run as each persona in user mode through PW_UnitOfWork, the path every service saves through.
 */
@IsTest(critical=true)
private class PW_StaffSharingTest {
    private static final Integer MANY = 200;
    private static final String PROFILE = 'Minimum Access - Salesforce';
    private static final String EDIT = 'Edit';
    private static final String CHECKED_IN = 'Checked In';

    // A program with one role, its shifts, and one Confirmed Assignment on each shift.
    private class ProgramTree {
        PW_Program__c program;
        PW_Role__c role;
        List<PW_Shift__c> shifts;
        List<PW_Assignment__c> assignments;
    }

    private static User persona(String groupName) {
        return PW_TestDataFactory.createUser(PROFILE, new List<String>{ groupName });
    }

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_Chapter__c chapter(String name, Id chapterCoordinatorId) {
        return PW_TestDataFactoryPrograms.chapter()
            .put('Name', name)
            .put('PW_Coordinator__c', chapterCoordinatorId)
            .insertOne();
    }

    private static void addChapterStaff(Id chapterId, List<User> staff) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (User member : staff) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Chapter_Staff__c.PW_Chapter__c => chapterId,
                    PW_Chapter_Staff__c.PW_User__c => member.Id
                }
            );
        }
        PW_TestDataFactoryPrograms.chapterStaff().insertRows(rows);
    }

    // Makes a chapter's group as CHP-007 keeps it: the Chapter Coordinator plus every Chapter Staff user.
    private static Id chapterGroup(PW_Chapter__c chapter) {
        Set<Id> memberIds = new Set<Id>();
        if (chapter.PW_Coordinator__c != null) {
            memberIds.add(chapter.PW_Coordinator__c);
        }
        for (PW_Chapter_Staff__c staff : [
            SELECT PW_User__c
            FROM PW_Chapter_Staff__c
            WHERE PW_Chapter__c = :chapter.Id
            WITH SYSTEM_MODE
        ]) {
            memberIds.add(staff.PW_User__c);
        }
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
            addMembers(groupId, new List<Id>(memberIds));
        }
        return groupId;
    }

    // Fills the packaged PW_All_Staff group as CHP-007 keeps it: users with a staff permission set group.
    private static Id allStaffGroup(List<User> staff) {
        Id groupId = [SELECT Id FROM Group WHERE DeveloperName = 'PW_All_Staff' WITH SYSTEM_MODE LIMIT 1].Id;
        List<Id> memberIds = new List<Id>();
        for (User member : staff) {
            memberIds.add(member.Id);
        }
        System.runAs(runner()) {
            addMembers(groupId, memberIds);
        }
        return groupId;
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

    private static void shareProgram(Id programId, Id groupId, String rowCause) {
        new PW_TestDataFactoryEngine(PW_Program__Share.SObjectType)
            .saveRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Program__Share.ParentId => programId,
                        PW_Program__Share.UserOrGroupId => groupId,
                        PW_Program__Share.AccessLevel => EDIT,
                        PW_Program__Share.RowCause => rowCause
                    }
                }
            );
    }

    private static ProgramTree programTree(Id ownerId, Id chapterId, Integer shiftCount) {
        ProgramTree tree = new ProgramTree();
        tree.program = PW_TestDataFactoryPrograms.program()
            .put('OwnerId', ownerId)
            .put('PW_Chapter__c', chapterId)
            .insertOne();
        tree.role = PW_TestDataFactoryPrograms.role().withProgram(tree.program.Id).insertOne();
        tree.shifts = PW_TestDataFactoryScheduling.shift().withRole(tree.role.Id).insertMany(shiftCount);
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (PW_Shift__c shift : tree.shifts) {
            rows.add(new Map<SObjectField, Object>{ PW_Assignment__c.PW_Shift__c => shift.Id });
        }
        tree.assignments = PW_TestDataFactoryScheduling.assignment().insertRows(rows);
        return tree;
    }

    // Renames the program, sets every shift to 8 People Needed, and checks everyone in, in one unit.
    private static void changeEverything(ProgramTree tree) {
        PW_UnitOfWork unit = new PW_UnitOfWork(
            new List<Schema.SObjectType>{
                PW_Program__c.SObjectType,
                PW_Shift__c.SObjectType,
                PW_Assignment__c.SObjectType
            }
        );
        unit.registerDirty(new PW_Program__c(Id = tree.program.Id, Name = 'Renamed Program'));
        for (PW_Shift__c shift : tree.shifts) {
            unit.registerDirty(new PW_Shift__c(Id = shift.Id, PW_Capacity__c = 8));
        }
        for (PW_Assignment__c assignment : tree.assignments) {
            unit.registerDirty(new PW_Assignment__c(Id = assignment.Id, PW_Status__c = CHECKED_IN));
        }
        unit.commitWork();
    }

    private static Boolean tryChange(SObject record) {
        PW_UnitOfWork unit = new PW_UnitOfWork(new List<Schema.SObjectType>{ record.getSObjectType() });
        unit.registerDirty(record);
        try {
            unit.commitWork();
            return true;
        } catch (Exception refused) {
            return false;
        }
    }

    private static void assertAllChanged(ProgramTree tree) {
        Assert.areEqual(
            'Renamed Program',
            [SELECT Name FROM PW_Program__c WHERE Id = :tree.program.Id WITH SYSTEM_MODE].Name,
            'The program is renamed'
        );
        Assert.areEqual(
            MANY,
            [SELECT COUNT() FROM PW_Shift__c WHERE PW_Role__c = :tree.role.Id AND PW_Capacity__c = 8 WITH SYSTEM_MODE],
            'Every shift needs 8 people'
        );
        Assert.areEqual(
            MANY,
            [
                SELECT COUNT()
                FROM PW_Assignment__c
                WHERE PW_Shift__r.PW_Role__c = :tree.role.Id AND PW_Status__c = :CHECKED_IN
                WITH SYSTEM_MODE
            ],
            'Everyone is checked in'
        );
    }

    @IsTest
    static void coordinatorChangesAProgramInTheirChapterThatAnotherCoordinatorMade() {
        User kim = persona('PW_Coordinator');
        User lee = persona('PW_Coordinator');
        PW_Chapter__c north = chapter('North', null);
        addChapterStaff(north.Id, new List<User>{ kim, lee });
        Id northGroup = chapterGroup(north);
        ProgramTree pantry = programTree(kim.Id, north.Id, MANY);
        shareProgram(pantry.program.Id, northGroup, Schema.PW_Program__Share.RowCause.PW_Chapter_Member__c);

        Test.startTest();
        System.runAs(lee) {
            changeEverything(pantry);
        }
        Test.stopTest();

        assertAllChanged(pantry);
        Assert.areEqual(
            kim.Id,
            [SELECT OwnerId FROM PW_Program__c WHERE Id = :pantry.program.Id WITH SYSTEM_MODE].OwnerId,
            'Kim still owns the program'
        );
    }

    @IsTest
    static void coordinatorOfAnotherChapterReadsButCannotChange() {
        User lee = persona('PW_Coordinator');
        User sam = persona('PW_Coordinator');
        PW_Chapter__c north = chapter('North', null);
        PW_Chapter__c south = chapter('South', null);
        addChapterStaff(north.Id, new List<User>{ lee });
        addChapterStaff(south.Id, new List<User>{ sam });
        chapterGroup(north);
        Id southGroup = chapterGroup(south);
        ProgramTree southPantry = programTree(sam.Id, south.Id, MANY);
        shareProgram(southPantry.program.Id, southGroup, Schema.PW_Program__Share.RowCause.PW_Chapter_Member__c);

        Boolean programChanged;
        Boolean shiftChanged;
        Boolean checkedIn;
        Integer shiftsRead;
        Integer assignmentsRead;
        Test.startTest();
        System.runAs(lee) {
            shiftsRead = [SELECT COUNT() FROM PW_Shift__c WHERE PW_Role__c = :southPantry.role.Id WITH USER_MODE];
            assignmentsRead = [
                SELECT COUNT()
                FROM PW_Assignment__c
                WHERE PW_Shift__r.PW_Role__c = :southPantry.role.Id
                WITH USER_MODE
            ];
            programChanged = tryChange(new PW_Program__c(Id = southPantry.program.Id, Name = 'Renamed Program'));
            shiftChanged = tryChange(new PW_Shift__c(Id = southPantry.shifts[0].Id, PW_Capacity__c = 8));
            checkedIn = tryChange(new PW_Assignment__c(Id = southPantry.assignments[0].Id, PW_Status__c = CHECKED_IN));
        }
        Test.stopTest();

        Assert.areEqual(MANY, shiftsRead, 'Lee still reads every South shift through View All');
        Assert.areEqual(MANY, assignmentsRead, 'Lee still reads every South assignment through View All');
        Assert.isFalse(programChanged, 'Lee cannot change a South program');
        Assert.isFalse(shiftChanged, 'Lee cannot change a South shift');
        Assert.isFalse(checkedIn, 'Lee cannot check people in on a South shift');
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Status__c = :CHECKED_IN WITH SYSTEM_MODE],
            'Nobody was checked in'
        );
    }

    @IsTest
    static void chapterCoordinatorSeesAndChangesOnlyTheirOwnChapter() {
        User pat = persona('PW_Chapter_Coordinator');
        User kim = persona('PW_Coordinator');
        User sam = persona('PW_Coordinator');
        PW_Chapter__c north = chapter('North', null);
        PW_Chapter__c south = chapter('South', pat.Id);
        addChapterStaff(north.Id, new List<User>{ kim });
        Id northGroup = chapterGroup(north);
        Id southGroup = chapterGroup(south);
        Id allStaff = allStaffGroup(new List<User>{ kim, sam });
        ProgramTree northPantry = programTree(kim.Id, north.Id, MANY);
        ProgramTree southPantry = programTree(sam.Id, south.Id, MANY);
        ProgramTree unchaptered = programTree(sam.Id, null, 1);
        shareProgram(northPantry.program.Id, northGroup, Schema.PW_Program__Share.RowCause.PW_Chapter_Member__c);
        shareProgram(southPantry.program.Id, southGroup, Schema.PW_Program__Share.RowCause.PW_Chapter_Member__c);
        shareProgram(unchaptered.program.Id, allStaff, Schema.PW_Program__Share.RowCause.PW_All_Staff__c);

        List<PW_Program__c> visible;
        Integer northShifts;
        Integer northAssignments;
        Boolean northChanged;
        Test.startTest();
        System.runAs(pat) {
            visible = [SELECT Id FROM PW_Program__c WITH USER_MODE];
            northShifts = [SELECT COUNT() FROM PW_Shift__c WHERE PW_Role__c = :northPantry.role.Id WITH USER_MODE];
            northAssignments = [
                SELECT COUNT()
                FROM PW_Assignment__c
                WHERE PW_Shift__r.PW_Role__c = :northPantry.role.Id
                WITH USER_MODE
            ];
            northChanged = tryChange(new PW_Program__c(Id = northPantry.program.Id, Name = 'Renamed Program'));
            changeEverything(southPantry);
        }
        Test.stopTest();

        Assert.areEqual(1, visible.size(), 'Pat sees one program');
        Assert.areEqual(southPantry.program.Id, visible[0].Id, 'Pat sees only the South program');
        Assert.areEqual(0, northShifts, 'Pat cannot read North shifts');
        Assert.areEqual(0, northAssignments, 'Pat cannot read North assignments');
        Assert.isFalse(northChanged, 'Pat cannot change a North program');
        assertAllChanged(southPantry);
    }

    @IsTest
    static void withChaptersOffCoordinatorsChangeEveryProgram() {
        User kim = persona('PW_Coordinator');
        User lee = persona('PW_Coordinator');
        User lead = persona('PW_Shift_Lead');
        Id allStaff = allStaffGroup(new List<User>{ kim, lee, lead });
        ProgramTree rescue = programTree(kim.Id, null, MANY);
        shareProgram(rescue.program.Id, allStaff, Schema.PW_Program__Share.RowCause.PW_All_Staff__c);

        Boolean leadRenamed;
        Boolean leadCheckedIn;
        Test.startTest();
        System.runAs(lee) {
            changeEverything(rescue);
        }
        System.runAs(lead) {
            leadRenamed = tryChange(new PW_Program__c(Id = rescue.program.Id, Name = 'Lead Rename'));
            leadCheckedIn = tryChange(new PW_Assignment__c(Id = rescue.assignments[0].Id, PW_Status__c = 'Completed'));
        }
        Test.stopTest();

        assertAllChanged(rescue);
        Assert.isFalse(leadRenamed, 'A shift lead stays read-only on Program');
        Assert.isTrue(leadCheckedIn, 'A shift lead in all staff can change an assignment');
    }

    @IsTest
    static void adminChangesAProgramInAnyChapterOrNone() {
        User admin = persona('PW_Admin');
        User kim = persona('PW_Coordinator');
        PW_Chapter__c north = chapter('North', null);
        ProgramTree northPantry = programTree(kim.Id, north.Id, MANY);
        ProgramTree unchaptered = programTree(kim.Id, null, 1);

        Boolean unchapteredChanged;
        Test.startTest();
        System.runAs(admin) {
            changeEverything(northPantry);
            unchapteredChanged = tryChange(new PW_Program__c(Id = unchaptered.program.Id, Name = 'Admin Rename'));
        }
        Test.stopTest();

        assertAllChanged(northPantry);
        Assert.isTrue(unchapteredChanged, 'An admin changes a program with no chapter and no share');
    }

    @IsTest
    static void coordinatorLinksTwoHundredRequirementsAnAdminMade() {
        User admin = persona('PW_Admin');
        User kim = persona('PW_Coordinator');
        User lee = persona('PW_Coordinator');
        PW_Chapter__c north = chapter('North', null);
        addChapterStaff(north.Id, new List<User>{ lee });
        Id northGroup = chapterGroup(north);
        PW_Program__c pantry = PW_TestDataFactoryPrograms.program()
            .put('OwnerId', kim.Id)
            .put('PW_Chapter__c', north.Id)
            .insertOne();
        shareProgram(pantry.Id, northGroup, Schema.PW_Program__Share.RowCause.PW_Chapter_Member__c);
        List<PW_Role__c> roles = PW_TestDataFactoryPrograms.role().withProgram(pantry.Id).insertMany(MANY);
        PW_Requirement__c waiver = PW_TestDataFactoryCompliance.requirement()
            .put('Name', 'General waiver')
            .put('OwnerId', admin.Id)
            .insertOne();

        Integer statements;
        Test.startTest();
        System.runAs(lee) {
            PW_UnitOfWork unit = new PW_UnitOfWork(new List<Schema.SObjectType>{ PW_Role_Requirement__c.SObjectType });
            for (PW_Role__c role : roles) {
                unit.registerNew(new PW_Role_Requirement__c(PW_Role__c = role.Id, PW_Requirement__c = waiver.Id));
            }
            Integer before = Limits.getDmlStatements();
            unit.commitWork();
            statements = Limits.getDmlStatements() - before;
        }
        Test.stopTest();

        Assert.areEqual(
            MANY,
            [SELECT COUNT() FROM PW_Role_Requirement__c WHERE PW_Requirement__c = :waiver.Id WITH SYSTEM_MODE],
            'Every role needs the waiver'
        );
        Assert.areEqual(2, statements, 'A savepoint and one insert');
    }

    @IsTest
    static void onlyAdminsAndCoordinatorsEditARequirement() {
        User admin = persona('PW_Admin');
        User kim = persona('PW_Coordinator');
        User lead = persona('PW_Shift_Lead');
        User pat = persona('PW_Chapter_Coordinator');
        PW_Requirement__c waiver = PW_TestDataFactoryCompliance.requirement()
            .put('Name', 'General waiver')
            .put('OwnerId', kim.Id)
            .insertOne();

        Map<String, Boolean> changed = new Map<String, Boolean>();
        Test.startTest();
        System.runAs(lead) {
            changed.put('lead', tryChange(new PW_Requirement__c(Id = waiver.Id, Name = 'Lead')));
        }
        System.runAs(pat) {
            changed.put('chapter', tryChange(new PW_Requirement__c(Id = waiver.Id, Name = 'Chapter')));
        }
        System.runAs(kim) {
            changed.put('coordinator', tryChange(new PW_Requirement__c(Id = waiver.Id, Name = 'Coordinator')));
        }
        System.runAs(admin) {
            changed.put('admin', tryChange(new PW_Requirement__c(Id = waiver.Id, Name = 'Admin')));
        }
        Test.stopTest();

        Assert.isFalse(changed.get('lead'), 'A shift lead cannot edit a requirement');
        Assert.isFalse(changed.get('chapter'), 'A Chapter Coordinator cannot edit a requirement they do not own');
        Assert.isTrue(changed.get('coordinator'), 'A coordinator edits their own requirement');
        Assert.isTrue(changed.get('admin'), 'An admin edits any requirement');
    }

    @IsTest
    static void chapterStaffOnlyAdminsAndCoordinatorsAdd() {
        User kim = persona('PW_Coordinator');
        User pat = persona('PW_Chapter_Coordinator');
        PW_Chapter__c north = chapter('North', null);

        Boolean coordinatorAdded;
        Boolean chapterCoordinatorAdded;
        Test.startTest();
        System.runAs(kim) {
            coordinatorAdded = tryAdd(new PW_Chapter_Staff__c(PW_Chapter__c = north.Id, PW_User__c = kim.Id));
        }
        System.runAs(pat) {
            chapterCoordinatorAdded = tryAdd(new PW_Chapter_Staff__c(PW_Chapter__c = north.Id, PW_User__c = pat.Id));
        }
        Test.stopTest();

        Assert.isTrue(coordinatorAdded, 'A coordinator adds staff to a chapter an admin made');
        Assert.isFalse(chapterCoordinatorAdded, 'A Chapter Coordinator only reads Chapter Staff');
    }

    private static Boolean tryAdd(SObject record) {
        PW_UnitOfWork unit = new PW_UnitOfWork(new List<Schema.SObjectType>{ record.getSObjectType() });
        unit.registerNew(record);
        try {
            unit.commitWork();
            return true;
        } catch (Exception refused) {
            return false;
        }
    }
}
