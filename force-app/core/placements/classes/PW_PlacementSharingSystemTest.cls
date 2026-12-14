/**
 * Tests the Placement supervisor share (PLC-006): PW_PlacementSharingSystem through PW_PlacementTrigger,
 * and the restriction rule PW_Placement_Supervised_Only that keeps shift leads to the Placements they
 * supervise.
 */
@IsTest(
    testFor='ApexClass:PW_PlacementSharingSystem, ApexClass:PW_PlacementTriggerHandler, ApexTrigger:PW_PlacementTrigger'
)
private class PW_PlacementSharingSystemTest {
    private static final String PROFILE = 'Minimum Access - Salesforce';
    private static final String SUPERVISOR = Schema.PW_Placement__Share.RowCause.PW_Supervisor__c;

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User lead() {
        return PW_TestDataFactory.createUser(PROFILE, new List<String>{ 'PW_Shift_Lead' });
    }

    private static List<PW_Placement__c> placements(Integer count, Id supervisor) {
        return PW_TestDataFactoryScheduling.placement().put('PW_Supervisor_User__c', supervisor).insertMany(count);
    }

    private static List<PW_Placement__Share> supervisorShares(Set<Id> placementIds) {
        return [
            SELECT ParentId, UserOrGroupId, AccessLevel
            FROM PW_Placement__Share
            WHERE ParentId IN :placementIds AND RowCause = :SUPERVISOR
            WITH SYSTEM_MODE
        ];
    }

    private static Set<Id> ids(List<SObject> records) {
        return new Map<Id, SObject>(records).keySet();
    }

    // Shares the Placements Edit with PW_All_Staff and with a chapter group that both leads are in, the
    // way PLT-002 and CHP-005 share them, so only the restriction rule keeps them out.
    private static void shareWithStaffGroups(List<PW_Placement__c> records, List<User> leads) {
        Id allStaff = [SELECT Id FROM Group WHERE DeveloperName = 'PW_All_Staff' WITH SYSTEM_MODE LIMIT 1].Id;
        Id chapter;
        System.runAs(admin()) {
            chapter = new PW_TestDataFactoryEngine(Group.SObjectType)
                    .saveRows(
                        new List<Map<SObjectField, Object>>{
                            new Map<SObjectField, Object>{
                                Group.Name => 'North staff',
                                Group.DeveloperName => 'PW_Test_North_Staff',
                                Group.Type => 'Regular'
                            }
                        }
                    )[0]
                .Id;
            List<Map<SObjectField, Object>> members = new List<Map<SObjectField, Object>>();
            for (User person : leads) {
                members.add(
                    new Map<SObjectField, Object>{
                        GroupMember.GroupId => allStaff,
                        GroupMember.UserOrGroupId => person.Id
                    }
                );
                members.add(
                    new Map<SObjectField, Object>{
                        GroupMember.GroupId => chapter,
                        GroupMember.UserOrGroupId => person.Id
                    }
                );
            }
            new PW_TestDataFactoryEngine(GroupMember.SObjectType).saveRows(members);
        }
        List<Map<SObjectField, Object>> shares = new List<Map<SObjectField, Object>>();
        for (PW_Placement__c placement : records) {
            shares.add(share(placement.Id, allStaff, Schema.PW_Placement__Share.RowCause.PW_All_Staff__c));
            shares.add(share(placement.Id, chapter, Schema.PW_Placement__Share.RowCause.PW_Chapter_Member__c));
        }
        new PW_TestDataFactoryEngine(PW_Placement__Share.SObjectType).saveRows(shares);
    }

    private static Map<SObjectField, Object> share(Id placementId, Id groupId, String reason) {
        return new Map<SObjectField, Object>{
            PW_Placement__Share.ParentId => placementId,
            PW_Placement__Share.UserOrGroupId => groupId,
            PW_Placement__Share.AccessLevel => 'Edit',
            PW_Placement__Share.RowCause => reason
        };
    }

    @IsTest
    static void eachSupervisedPlacementGetsOneReadShareAndNoOtherDoes() {
        User leo = lead();
        List<PW_Placement__c> records = new List<PW_Placement__c>();
        System.runAs(admin()) {
            records.addAll(placements(2, leo.Id));
            records.addAll(placements(1, null));
            records.addAll(placements(1, UserInfo.getUserId()));
        }
        List<PW_Placement__Share> shares = supervisorShares(ids(records));
        Assert.areEqual(2, shares.size(), 'Only the two Placements Leo supervises get a Supervisor share');
        for (PW_Placement__Share row : shares) {
            Assert.areEqual(leo.Id, row.UserOrGroupId, 'The share goes to the supervisor');
            Assert.areEqual('Read', row.AccessLevel, 'The share is Read');
        }
    }

    @IsTest
    static void aNewStaffSupervisorTakesThePlacementOver() {
        User leo = lead();
        User lee = lead();
        PW_Placement__c placement;
        System.runAs(admin()) {
            placement = placements(1, leo.Id)[0];
            placement.PW_Supervisor_User__c = lee.Id;
            update placement;
        }
        List<PW_Placement__Share> shares = supervisorShares(new Set<Id>{ placement.Id });
        Assert.areEqual(1, shares.size(), 'The Placement has one Supervisor share');
        Assert.areEqual(lee.Id, shares[0].UserOrGroupId, 'The share moved to the new supervisor');
        System.runAs(admin()) {
            placement.PW_Supervisor_User__c = null;
            update placement;
        }
        Assert.isTrue(
            supervisorShares(new Set<Id>{ placement.Id }).isEmpty(),
            'Clearing the supervisor takes the share back'
        );
    }

    @IsTest
    static void aRestoredPlacementIsSharedAgain() {
        User leo = lead();
        PW_Placement__c placement;
        System.runAs(admin()) {
            placement = placements(1, leo.Id)[0];
            delete placement;
            undelete placement;
        }
        Assert.areEqual(1, supervisorShares(new Set<Id>{ placement.Id }).size(), 'Undelete shares the Placement again');
    }

    @IsTest
    static void twoHundredPlacementsChangeSupervisorWithOneQueryAndTwoStatements() {
        User leo = lead();
        User lee = lead();
        List<PW_Placement__c> records;
        System.runAs(admin()) {
            records = placements(200, leo.Id);
        }
        Map<Id, PW_Placement__c> before = new Map<Id, PW_Placement__c>(records.deepClone(true, true, true));
        for (PW_Placement__c placement : records) {
            placement.PW_Supervisor_User__c = lee.Id;
        }
        Test.startTest();
        System.runAs(admin()) {
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            PW_PlacementSharingSystem.shareWithSupervisors(records, before);
            Assert.areEqual(1, Limits.getQueries() - queries, 'One query for 200 Placements');
            Assert.areEqual(2, Limits.getDmlStatements() - statements, 'One delete and one insert for 200 Placements');
        }
        Test.stopTest();
        List<PW_Placement__Share> shares = supervisorShares(ids(records));
        Assert.areEqual(200, shares.size(), 'Each Placement has one Supervisor share');
        for (PW_Placement__Share row : shares) {
            Assert.areEqual(lee.Id, row.UserOrGroupId, 'Every share moved to Lee');
        }
    }

    @IsTest
    static void aShareTheSystemRefusesIsLoggedOnceAndTheSaveGoesOn() {
        User gone = lead();
        System.runAs(admin()) {
            update new User(Id = gone.Id, IsActive = false);
        }
        PW_Placement__c placement;
        Test.startTest();
        System.runAs(admin()) {
            placement = placements(1, gone.Id)[0];
        }
        Test.stopTest();
        Assert.isNotNull(placement.Id, 'The Placement saves');
        Assert.isTrue(supervisorShares(new Set<Id>{ placement.Id }).isEmpty(), 'An inactive supervisor gets no share');
        List<PW_Error_Log__c> logs = [
            SELECT PW_Source__c, PW_Context_Id__c
            FROM PW_Error_Log__c
            WITH SYSTEM_MODE
            LIMIT 10
        ];
        Assert.areEqual(1, logs.size(), 'The refused share is logged once');
        Assert.areEqual('PW_PlacementSharingSystem', logs[0].PW_Source__c, 'The log names the class');
        Assert.areEqual(placement.Id, logs[0].PW_Context_Id__c, 'The log names the Placement');
    }

    @IsTest
    static void aShiftLeadFindsOnlyThePlacementsTheySuperviseAndCannotChangeThem() {
        User leo = lead();
        User lee = lead();
        List<PW_Placement__c> leos;
        List<PW_Placement__c> others = new List<PW_Placement__c>();
        System.runAs(admin()) {
            leos = placements(2, leo.Id);
            others.addAll(placements(2, lee.Id));
            others.addAll(placements(1, null));
        }
        List<PW_Placement__c> all = new List<PW_Placement__c>(leos);
        all.addAll(others);
        shareWithStaffGroups(all, new List<User>{ leo, lee });
        System.runAs(leo) {
            Assert.isTrue(
                FeatureManagement.checkPermission('PW_Supervised_Placements_Only'),
                'Shift leads hold the permission'
            );
            List<PW_Placement__c> found = [SELECT Id FROM PW_Placement__c WITH USER_MODE];
            Assert.areEqual(ids(leos), ids(found), 'Leo finds only the Placements he supervises');
            Assert.isTrue(
                [SELECT Id FROM PW_Placement__c WHERE Id = :others[0].Id WITH USER_MODE].isEmpty(),
                'A Placement Lee supervises does not open for Leo'
            );
            try {
                Database.update(
                    new PW_Placement__c(Id = leos[0].Id, PW_Schedule__c = 'Mondays'),
                    AccessLevel.USER_MODE
                );
                Assert.fail('A supervising shift lead cannot change the Placement');
            } catch (Exception refused) {
                Assert.isNotNull(refused.getMessage(), 'The save is refused for lack of access');
            }
        }
    }

    @IsTest
    static void aShiftLeadWhoSupervisesNoOneFindsNoPlacement() {
        User leo = lead();
        User lee = lead();
        List<PW_Placement__c> records;
        System.runAs(admin()) {
            records = placements(3, lee.Id);
        }
        shareWithStaffGroups(records, new List<User>{ leo, lee });
        System.runAs(leo) {
            Assert.isTrue([SELECT Id FROM PW_Placement__c WITH USER_MODE].isEmpty(), 'Leo finds no Placement');
        }
    }

    @IsTest
    static void aCoordinatorStillFindsEveryPlacement() {
        User casey = PW_TestDataFactory.createUser(PROFILE, new List<String>{ 'PW_Coordinator' });
        User leo = lead();
        System.runAs(admin()) {
            placements(2, leo.Id);
            placements(1, null);
        }
        System.runAs(casey) {
            Assert.isFalse(
                FeatureManagement.checkPermission('PW_Supervised_Placements_Only'),
                'Coordinators do not hold the permission'
            );
            Assert.areEqual(
                3,
                [SELECT COUNT() FROM PW_Placement__c WITH USER_MODE],
                'A coordinator finds every Placement'
            );
        }
    }
}
