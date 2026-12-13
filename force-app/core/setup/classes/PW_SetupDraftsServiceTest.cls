/**
 * Tests for the Drafts part of the Setup service (SET-003): saving a wizard's place, listing the
 * unfinished wizards for Home, and throwing one away, in user mode.
 */
@IsTest(testFor='ApexClass:PW_SetupDraftsService')
private class PW_SetupDraftsServiceTest {
    private static final String SETUP_WIZARD = 'setup-wizard';
    private static final String ANSWERS = '{"organizationName":"Riverside Food Bank","identityMode":"Small"}';

    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static PW_WizardDraftInputDto input(Id draftId, String stepKey) {
        PW_WizardDraftInputDto input = new PW_WizardDraftInputDto();
        input.draftId = draftId;
        input.wizardKey = SETUP_WIZARD;
        input.title = 'Finish setting up Portwood';
        input.stepKey = stepKey;
        input.payloadJson = ANSWERS;
        return input;
    }

    private static PW_Wizard_Draft__c draft(String wizardKey, String title) {
        return PW_TestDataFactoryPlatform.wizardDraft()
            .put('PW_Wizard_Name__c', wizardKey)
            .put('PW_Title__c', title)
            .put('PW_Step__c', 'Sender')
            .put('PW_State_Json__c', '{}')
            .insertOne();
    }

    private static Integer draftCount() {
        return [SELECT COUNT() FROM PW_Wizard_Draft__c WITH SYSTEM_MODE LIMIT 1000];
    }

    private static void assertRefused(String labelKey, PW_Exception error) {
        Assert.areEqual(labelKey, error.getLabelKey(), 'The refusal should carry ' + labelKey);
    }

    @IsTest
    static void saveWizardDraftSavesTheWizardsPlace() {
        User adminUser = admin();
        System.runAs(adminUser) {
            Test.startTest();
            PW_WizardDraftViewDto view = new PW_SetupDraftsService().saveWizardDraft(input(null, 'Sender'));
            Test.stopTest();

            Assert.isNotNull(view.draftId, 'The answer should carry the new draft Id');
            Assert.areEqual('Sender', view.stepKey, 'The answer should carry the step');
            Assert.areEqual(ANSWERS, view.payloadJson, 'The answer should carry the same answers');
            Assert.areEqual(SETUP_WIZARD, view.wizardKey, 'The answer should carry the wizard');
            Assert.areEqual(UserInfo.getName(), view.ownerName, 'The admin should own the draft');
            Assert.isTrue(
                Math.abs(view.updatedAt.getTime() - Datetime.now().getTime()) < 60000,
                'updatedAt should be now'
            );
        }
        PW_Wizard_Draft__c saved = [
            SELECT PW_Wizard_Name__c, PW_Title__c, PW_Step__c, PW_State_Json__c, PW_Expires_On__c, OwnerId
            FROM PW_Wizard_Draft__c
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Finish setting up Portwood', saved.PW_Title__c, 'The title should be saved');
        Assert.areEqual(ANSWERS, saved.PW_State_Json__c, 'The answers should be saved');
        Assert.areEqual(adminUser.Id, saved.OwnerId, 'The admin should own the draft');
        Assert.areEqual(
            Date.today().addDays(PW_SetupDraftsService.KEEP_DAYS),
            saved.PW_Expires_On__c,
            'The draft should be kept 30 days'
        );
    }

    @IsTest
    static void pressingStopAgainUpdatesTheSameDraft() {
        System.runAs(admin()) {
            PW_SetupDraftsService service = new PW_SetupDraftsService();
            PW_WizardDraftViewDto first = service.saveWizardDraft(input(null, 'Sender'));
            PW_WizardDraftInputDto again = input(first.draftId, 'Portal');
            again.payloadJson = '{"step":"Portal"}';

            Test.startTest();
            PW_WizardDraftViewDto second = service.saveWizardDraft(again);
            Test.stopTest();

            Assert.areEqual(first.draftId, second.draftId, 'Stop should update the same draft');
            Assert.areEqual(UserInfo.getName(), second.ownerName, 'The owner should not change');
        }
        Assert.areEqual(1, draftCount(), 'There should still be exactly one draft');
        PW_Wizard_Draft__c saved = [SELECT PW_Step__c, PW_State_Json__c FROM PW_Wizard_Draft__c WITH SYSTEM_MODE];
        Assert.areEqual('Portal', saved.PW_Step__c, 'The draft should be on the new step');
        Assert.areEqual('{"step":"Portal"}', saved.PW_State_Json__c, 'The draft should hold the new answers');
    }

    @IsTest
    static void saveWizardDraftRefusesABlankWizardName() {
        System.runAs(admin()) {
            PW_WizardDraftInputDto blank = input(null, 'Sender');
            blank.wizardKey = '  ';
            try {
                new PW_SetupDraftsService().saveWizardDraft(blank);
                Assert.fail('A blank wizard name should be refused');
            } catch (PW_Exception error) {
                assertRefused(PW_Exception.LABEL_VALIDATION, error);
            }
        }
        Assert.areEqual(0, draftCount(), 'No draft should be saved');
    }

    @IsTest
    static void saveWizardDraftRefusesBadInput() {
        System.runAs(admin()) {
            PW_SetupDraftsService service = new PW_SetupDraftsService();
            PW_WizardDraftInputDto notJson = input(null, 'Sender');
            notJson.payloadJson = 'not json';
            PW_WizardDraftInputDto longStep = input(null, 'x'.repeat(61));
            for (PW_WizardDraftInputDto bad : new List<PW_WizardDraftInputDto>{ null, notJson, longStep }) {
                try {
                    service.saveWizardDraft(bad);
                    Assert.fail('Bad input should be refused');
                } catch (PW_Exception error) {
                    assertRefused(PW_Exception.LABEL_VALIDATION, error);
                }
            }
        }
        Assert.areEqual(0, draftCount(), 'No draft should be saved');
    }

    @IsTest
    static void saveWizardDraftRefusesADraftSomeoneThrewAway() {
        User firstAdmin = admin();
        User secondAdmin = admin();
        Id draftId;
        System.runAs(firstAdmin) {
            draftId = new PW_SetupDraftsService().saveWizardDraft(input(null, 'Sender')).draftId;
        }
        System.runAs(secondAdmin) {
            new PW_SetupDraftsService().discardWizardDraft(draftId);
        }
        System.runAs(firstAdmin) {
            try {
                new PW_SetupDraftsService().saveWizardDraft(input(draftId, 'Portal'));
                Assert.fail('Saving a thrown-away draft should be refused');
            } catch (PW_Exception error) {
                assertRefused(PW_SetupDraftsService.LABEL_DRAFT_GONE, error);
            }
        }
        Assert.areEqual(0, draftCount(), 'No new draft should be made in its place');
    }

    @IsTest
    static void saveWizardDraftRefusesAnIdThatIsNotADraft() {
        System.runAs(admin()) {
            try {
                new PW_SetupDraftsService().saveWizardDraft(input(UserInfo.getUserId(), 'Sender'));
                Assert.fail('An Id that is not a draft should be refused');
            } catch (PW_Exception error) {
                assertRefused(PW_SetupDraftsService.LABEL_DRAFT_GONE, error);
            }
        }
    }

    @IsTest
    static void saveWizardDraftChangesNothingWithoutAPortwoodPermissionSet() {
        User nobody = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(nobody) {
            try {
                new PW_SetupDraftsService().saveWizardDraft(input(null, 'Sender'));
                Assert.fail('A user with no Portwood access should be refused');
            } catch (PW_Exception error) {
                assertRefused(PW_Exception.LABEL_NOT_AUTHORIZED, error);
            }
            Assert.areEqual(0, new PW_SetupDraftsService().listWizardDrafts().size(), 'The user should see no drafts');
        }
        Assert.areEqual(0, draftCount(), 'No draft should be saved');
    }

    @IsTest
    static void oneCoordinatorCannotSeeAnothersDraft() {
        User first = coordinator();
        User second = coordinator();
        Id draftId;
        System.runAs(first) {
            draftId = new PW_SetupDraftsService().saveWizardDraft(input(null, 'Sender')).draftId;
            Assert.areEqual(1, new PW_SetupDraftsService().listWizardDrafts().size(), 'The owner should see the draft');
        }
        System.runAs(second) {
            PW_SetupDraftsService service = new PW_SetupDraftsService();
            Assert.areEqual(0, service.listWizardDrafts().size(), 'Another coordinator should not see the draft');
            try {
                service.saveWizardDraft(input(draftId, 'Portal'));
                Assert.fail('Another coordinator should not save over the draft');
            } catch (PW_Exception error) {
                assertRefused(PW_SetupDraftsService.LABEL_DRAFT_GONE, error);
            }
            try {
                service.discardWizardDraft(draftId);
                Assert.fail('Another coordinator should not throw the draft away');
            } catch (PW_Exception error) {
                assertRefused(PW_SetupDraftsService.LABEL_DRAFT_GONE, error);
            }
        }
        Assert.areEqual(
            'Sender',
            [SELECT PW_Step__c FROM PW_Wizard_Draft__c WITH SYSTEM_MODE].PW_Step__c,
            'The draft should be unchanged'
        );
    }

    @IsTest
    static void saveWizardDraftStaysInBudgetWith200Drafts() {
        System.runAs(admin()) {
            PW_TestDataFactoryPlatform.wizardDraft().insertMany(200);
            Test.startTest();
            Integer cpuBefore = Limits.getCpuTime();
            new PW_SetupDraftsService().saveWizardDraft(input(null, 'Sender'));
            Integer cpuUsed = Limits.getCpuTime() - cpuBefore;
            Assert.isTrue(
                Limits.getQueries() <= 1,
                'Saving should use at most 1 SOQL query, used ' + Limits.getQueries()
            );
            Assert.isTrue(
                Limits.getDmlStatements() <= 1,
                'Saving should use at most 1 DML statement, used ' + Limits.getDmlStatements()
            );
            Assert.isTrue(cpuUsed <= 300, 'Saving should use at most 300 ms of CPU, used ' + cpuUsed);
            Test.stopTest();
        }
        Assert.areEqual(201, draftCount(), 'One more draft should be saved');
    }

    @IsTest
    static void listWizardDraftsShowsUnfinishedWizardsNewestFirst() {
        System.runAs(admin()) {
            PW_Wizard_Draft__c older = draft(SETUP_WIZARD, 'Finish setting up Portwood');
            Test.setCreatedDate(older.Id, Datetime.now().addDays(-2));
            draft('program-wizard', 'Finish setting up Spring Food Drive');

            Test.startTest();
            List<PW_WizardDraftViewDto> views = new PW_SetupDraftsService().listWizardDrafts();
            Test.stopTest();

            Assert.areEqual(2, views.size(), 'Home should list both drafts');
            Assert.areEqual('Finish setting up Spring Food Drive', views[0].title, 'The newest draft should be first');
            Assert.areEqual('Finish setting up Portwood', views[1].title, 'The older draft should be second');
            Assert.areEqual(SETUP_WIZARD, views[1].wizardKey, 'Each draft should carry its wizard');
            Assert.areEqual('Sender', views[1].stepKey, 'Each draft should carry its step');
            Assert.areEqual('{}', views[1].payloadJson, 'Each draft should carry its answers');
            Assert.isNotNull(views[1].updatedAt, 'Each draft should carry when it was saved');
            Assert.areEqual(UserInfo.getName(), views[1].ownerName, 'Each draft should carry its owner');
        }
    }

    @IsTest
    static void discardWizardDraftThrowsAwayOneDraft() {
        System.runAs(admin()) {
            PW_Wizard_Draft__c portwood = draft(SETUP_WIZARD, 'Finish setting up Portwood');
            draft('program-wizard', 'Finish setting up Spring Food Drive');

            Test.startTest();
            List<PW_WizardDraftViewDto> left = new PW_SetupDraftsService().discardWizardDraft(portwood.Id);
            Test.stopTest();

            Assert.areEqual(1, left.size(), 'Only one draft should be left');
            Assert.areEqual('Finish setting up Spring Food Drive', left[0].title, 'The other draft should be left');
        }
        Assert.areEqual(1, draftCount(), 'The thrown-away draft should be deleted');
    }

    @IsTest
    static void discardWizardDraftRefusesADraftAlreadyThrownAway() {
        System.runAs(admin()) {
            PW_SetupDraftsService service = new PW_SetupDraftsService();
            Id draftId = draft(SETUP_WIZARD, 'Finish setting up Portwood').Id;
            service.discardWizardDraft(draftId);
            for (Id gone : new List<Id>{ draftId, null }) {
                try {
                    service.discardWizardDraft(gone);
                    Assert.fail('Throwing away a draft that is gone should be refused');
                } catch (PW_Exception error) {
                    assertRefused(PW_SetupDraftsService.LABEL_DRAFT_GONE, error);
                }
            }
        }
    }

    @IsTest
    static void translateTurnsDeleteRacesIntoPlainErrors() {
        System.runAs(admin()) {
            PW_Wizard_Draft__c gone = draft(SETUP_WIZARD, 'Finish setting up Portwood');
            Database.delete(gone, AccessLevel.USER_MODE);
            try {
                Database.delete(gone, AccessLevel.USER_MODE);
                Assert.fail('Deleting a deleted draft should fail');
            } catch (DmlException error) {
                Exception translated = PW_SetupDraftsService.translate(error);
                Assert.isInstanceOfType(translated, PW_Exception.class, 'A delete race should become a Portwood error');
                assertRefused(PW_SetupDraftsService.LABEL_DRAFT_GONE, (PW_Exception) translated);
            }
        }
    }
}
