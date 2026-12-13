/**
 * A23 option A for the Placements service: a coordinator changes Placements, Time Entries, and
 * people that someone else owns once they are shared with them (Placement and Time Entry through the
 * PW_Chapter_Member__c reason, a person through a Manual AccountShare on their household, since
 * Contact sharing is Controlled by Parent). Every record here belongs to the test runner.
 *
 * TODO(CHP-011): share these through shareChapterRecords and the household AccountShare once
 * CHP-011 is built, instead of writing the share rows in the tests.
 */
@IsTest(testFor='ApexClass:PW_PlacementsCoreService')
private class PW_PlacementsCoreSharingTest {
    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static Id mentorRole() {
        PW_Program__c program = PW_TestDataFactoryPrograms.program().put('PW_Status__c', 'Active').insertOne();
        return PW_TestDataFactoryPrograms.role().withProgram(program.Id).insertOne().Id;
    }

    private static PW_Placement__c activePlacement() {
        return PW_TestDataFactoryScheduling.placement()
            .withRole(mentorRole())
            .put('PW_Status__c', 'Active')
            .put('PW_Schedule__c', 'Tuesdays')
            .insertOne();
    }

    private static void share(SObjectType shareType, Map<SObjectField, Object> row) {
        new PW_TestDataFactoryEngine(shareType).saveRows(new List<Map<SObjectField, Object>>{ row });
    }

    private class QuietSends implements PW_IMessagingSendsService {
        /**
         * Answers every send with success and sends nothing.
         * @param sends the sends
         * @return one success per send
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                PW_RecordResultDto result = new PW_RecordResultDto();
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
    static void aCoordinatorEndsAPlacementSharedWithThem() {
        User casey = coordinator();
        PW_Placement__c theirs = activePlacement();
        share(
            PW_Placement__Share.SObjectType,
            new Map<SObjectField, Object>{
                PW_Placement__Share.ParentId => theirs.Id,
                PW_Placement__Share.UserOrGroupId => casey.Id,
                PW_Placement__Share.AccessLevel => 'Edit',
                PW_Placement__Share.RowCause => Schema.PW_Placement__Share.RowCause.PW_Chapter_Member__c
            }
        );
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', new QuietSends());
        System.runAs(casey) {
            PW_PlacementsServices.core().endPlacement(theirs.Id, Date.today(), 'Moved Away');
        }
        Assert.areEqual(
            'Ended',
            [SELECT PW_Status__c FROM PW_Placement__c WHERE Id = :theirs.Id WITH SYSTEM_MODE].PW_Status__c,
            'A shared placement can be ended by its coordinator'
        );
    }

    @IsTest
    static void aCoordinatorChangesHoursSharedWithThem() {
        User casey = coordinator();
        PW_Placement__c theirs = activePlacement();
        PW_Time_Entry__c entry = PW_TestDataFactoryScheduling.timeEntry()
            .withContact(theirs.PW_Contact__c)
            .withHours(3)
            .withStatus('Pending')
            .put('PW_Placement__c', theirs.Id)
            .insertOne();
        share(
            PW_Time_Entry__Share.SObjectType,
            new Map<SObjectField, Object>{
                PW_Time_Entry__Share.ParentId => entry.Id,
                PW_Time_Entry__Share.UserOrGroupId => casey.Id,
                PW_Time_Entry__Share.AccessLevel => 'Edit',
                PW_Time_Entry__Share.RowCause => Schema.PW_Time_Entry__Share.RowCause.PW_Chapter_Member__c
            }
        );
        System.runAs(casey) {
            Database.update(new PW_Time_Entry__c(Id = entry.Id, PW_Hours__c = 4), AccessLevel.USER_MODE);
        }
        Assert.areEqual(
            4,
            [SELECT PW_Hours__c FROM PW_Time_Entry__c WHERE Id = :entry.Id WITH SYSTEM_MODE].PW_Hours__c,
            'Shared hours can be changed by the coordinator'
        );
    }

    @IsTest
    static void aCoordinatorPlacesAPersonSharedThroughTheirHousehold() {
        User casey = coordinator();
        Id roleId = mentorRole();
        Account household = (Account) new PW_TestDataFactoryEngine(Account.SObjectType)
            .saveRows(
                new List<Map<SObjectField, Object>>{ new Map<SObjectField, Object>{ Account.Name => 'Reed Household' } }
            )[0];
        Contact ava = PW_TestDataFactoryPeople.contact()
            .put('LastName', 'Reed')
            .put('AccountId', household.Id)
            .insertOne();
        share(
            AccountShare.SObjectType,
            new Map<SObjectField, Object>{
                AccountShare.AccountId => household.Id,
                AccountShare.UserOrGroupId => casey.Id,
                AccountShare.AccountAccessLevel => 'Edit',
                AccountShare.OpportunityAccessLevel => 'None',
                AccountShare.CaseAccessLevel => 'None'
            }
        );
        PW_PlacementDraftDto draft = new PW_PlacementDraftDto();
        draft.contactId = ava.Id;
        draft.roleId = roleId;
        draft.scheduleText = 'Tuesdays';
        draft.startDate = Date.today();
        PW_PlacementViewDto view;
        System.runAs(casey) {
            view = PW_PlacementsServices.core().savePlacement(draft);
            Database.update(new Contact(Id = ava.Id, LastName = 'Reed-Lane'), AccessLevel.USER_MODE);
        }
        Assert.areEqual('Proposed', view.status, 'A shared person can be placed by the coordinator');
        Assert.areEqual(
            'Reed-Lane',
            [SELECT LastName FROM Contact WHERE Id = :ava.Id WITH SYSTEM_MODE].LastName,
            'A shared person can be changed by the coordinator'
        );
    }
}
