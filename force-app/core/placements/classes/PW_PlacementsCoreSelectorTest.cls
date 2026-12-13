/**
 * Tests for the reads of the Core part of the Placements service: PLC-001 in score/tasks/plc.yaml.
 */
@IsTest(testFor='ApexClass:PW_PlacementsCoreSelector')
private class PW_PlacementsCoreSelectorTest {
    private static PW_Placement__c placement(Id roleId, String status, Date endDate) {
        return PW_TestDataFactoryScheduling.placement()
            .withRole(roleId)
            .put('PW_Status__c', status)
            .put('PW_End_Date__c', endDate)
            .insertOne();
    }

    private static User caller(String groupName) {
        return PW_TestDataFactory.user().withPermissionSetGroup(groupName).insertOne();
    }

    @IsTest
    static void readsPlacementsAndTheirHours() {
        PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
        PW_Placement__c soon = placement(role.Id, 'Active', Date.today().addDays(10));
        PW_Placement__c open = placement(role.Id, 'Active', null);
        PW_Placement__c ended = placement(role.Id, 'Ended', Date.today().addDays(5));
        PW_TestDataFactoryScheduling.timeEntry()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Time_Entry__c.PW_Contact__c => soon.PW_Contact__c,
                        PW_Time_Entry__c.PW_Placement__c => soon.Id,
                        PW_Time_Entry__c.PW_Hours__c => 2.5,
                        PW_Time_Entry__c.PW_Status__c => 'Approved'
                    }
                }
            );
        System.runAs(caller('PW_Coordinator')) {
            PW_PlacementsCoreSelector selector = new PW_PlacementsCoreSelector(AccessLevel.USER_MODE);

            Assert.areEqual(soon.Id, selector.byId(soon.Id).Id, 'Reads one placement');
            Assert.isNull(selector.byId(role.Id), 'An Id that is not a placement finds none');
            Assert.areEqual(3, selector.filtered(new Set<String>(), new Set<Id>(), null).size(), 'No filter shows all');
            Assert.areEqual(
                2,
                selector.filtered(new Set<String>{ 'Active' }, new Set<Id>{ role.Id }, null).size(),
                'Filters by status and role'
            );
            Assert.areEqual(1, selector.ofContact(soon.PW_Contact__c).size(), 'A person\'s own');

            List<PW_Placement__c> ending = selector.endingBetween(Date.today(), Date.today().addDays(30));
            Assert.areEqual(1, ending.size(), 'Only the active one ending soon');
            Assert.isNotNull(selector.endingLocator(Date.today(), Date.today().addDays(30)), 'A locator for the job');

            Map<Id, Decimal> hours = selector.hoursByPlacement(new Set<Id>{ soon.Id, open.Id, ended.Id });
            Assert.areEqual(2.5, hours.get(soon.Id), 'Hours add up');
            Assert.isFalse(hours.containsKey(open.Id), 'No hours, no entry');
            Assert.isTrue(selector.hoursByPlacement(new Set<Id>()).isEmpty(), 'Nothing asked, no query');

            List<PW_PlacementViewDto> views = PW_PlacementsCoreSelector.views(
                new List<PW_Placement__c>{ selector.byId(open.Id) },
                hours
            );
            Assert.areEqual(0, views[0].hoursThisTerm, 'A placement with no hours shows 0');
            Assert.areEqual('Active', views[0].status, 'The view has the status');
        }
    }

    @IsTest
    static void findsOverlapsWithinTheTerm() {
        // Placements are private: the coordinator who checks for overlaps owns this one.
        User coordinator = caller('PW_Coordinator');
        PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
        PW_Placement__c open = placement(role.Id, 'Active', null);
        update new PW_Placement__c(Id = open.Id, OwnerId = coordinator.Id);
        System.runAs(coordinator) {
            PW_PlacementsCoreSelector selector = new PW_PlacementsCoreSelector(AccessLevel.USER_MODE);
            PW_PlacementDraftDto draft = new PW_PlacementDraftDto();
            draft.contactId = open.PW_Contact__c;
            draft.roleId = role.Id;
            draft.startDate = Date.today().addYears(2);

            Assert.isTrue(selector.overlaps(draft), 'An open-ended placement overlaps any later term');
            draft.placementId = open.Id;
            Assert.isFalse(selector.overlaps(draft), 'A placement never overlaps itself');
            draft.placementId = null;
            draft.startDate = Date.today().addYears(-2);
            draft.endDate = Date.today().addYears(-1);
            Assert.isFalse(selector.overlaps(draft), 'A term that ends before it starts does not overlap');
        }
    }
}
