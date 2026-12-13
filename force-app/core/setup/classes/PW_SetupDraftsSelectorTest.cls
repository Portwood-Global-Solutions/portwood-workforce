/**
 * Tests for PW_SetupDraftsSelector (SET-003): the Wizard Draft queries, in user mode.
 */
@IsTest(testFor='ApexClass:PW_SetupDraftsSelector')
private class PW_SetupDraftsSelectorTest {
    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    @IsTest
    static void selectByIdsReadsTheDraftAndItsOwner() {
        System.runAs(admin()) {
            PW_Wizard_Draft__c saved = PW_TestDataFactoryPlatform.wizardDraft()
                .put('PW_State_Json__c', '{"a":1}')
                .insertOne();
            Test.startTest();
            List<PW_Wizard_Draft__c> found = new PW_SetupDraftsSelector().selectByIds(new Set<Id>{ saved.Id });
            Test.stopTest();
            Assert.areEqual(1, found.size(), 'The draft should be found');
            Assert.areEqual('{"a":1}', found[0].PW_State_Json__c, 'The answers should be read');
            Assert.areEqual(UserInfo.getName(), found[0].Owner.Name, 'The owner name should be read');
        }
    }

    @IsTest
    static void selectOpenStaffDraftsLeavesOutPortalAndExpiredDrafts() {
        System.runAs(admin()) {
            Contact person = PW_TestDataFactory.contact().insertOne();
            PW_TestDataFactoryPlatform.wizardDraft().put('PW_Title__c', 'Open').insertOne();
            PW_TestDataFactoryPlatform.wizardDraft()
                .put('PW_Title__c', 'Keep')
                .put('PW_Expires_On__c', Date.today())
                .insertOne();
            PW_TestDataFactoryPlatform.wizardDraft()
                .put('PW_Title__c', 'Expired')
                .put('PW_Expires_On__c', Date.today().addDays(-1))
                .insertOne();
            PW_TestDataFactoryPlatform.wizardDraft()
                .put('PW_Title__c', 'Portal')
                .put('PW_Contact__c', person.Id)
                .insertOne();
            Test.startTest();
            List<PW_Wizard_Draft__c> found = new PW_SetupDraftsSelector().selectOpenStaffDrafts(Date.today());
            Test.stopTest();
            Set<String> titles = new Set<String>();
            for (PW_Wizard_Draft__c draft : found) {
                titles.add(draft.PW_Title__c);
            }
            Assert.areEqual(new Set<String>{ 'Open', 'Keep' }, titles, 'Only open staff drafts should be listed');
        }
    }

    @IsTest
    static void selectOpenStaffDraftsListsAtMostFifty() {
        System.runAs(admin()) {
            PW_TestDataFactoryPlatform.wizardDraft().insertMany(PW_SetupDraftsSelector.MAX_DRAFTS + 5);
            Test.startTest();
            List<PW_Wizard_Draft__c> found = new PW_SetupDraftsSelector().selectOpenStaffDrafts(Date.today());
            Test.stopTest();
            Assert.areEqual(PW_SetupDraftsSelector.MAX_DRAFTS, found.size(), 'Home should list at most 50 drafts');
        }
    }
}
