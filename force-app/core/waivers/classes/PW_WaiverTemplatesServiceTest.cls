/**
 * Tests for PW_WaiverTemplatesService (WVR-001): waiver drafts, publishing, the Waiver Editor's
 * list, and emailing people a link to sign.
 */
@IsTest(
    testFor='ApexClass:PW_WaiverTemplatesService, ApexClass:PW_WaiverTemplatesPublish, ApexClass:PW_WaiverTemplatesSystem'
)
private class PW_WaiverTemplatesServiceTest {
    private static final String TEXT = '<p>Lift with your legs.</p>';

    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static PW_WaiverTemplatesService service() {
        return new PW_WaiverTemplatesService();
    }

    private static PW_Waiver_Template__c version(String series, Integer versionNumber, String status) {
        return PW_TestDataFactoryCompliance.waiverTemplate()
            .put('Name', 'Warehouse Waiver')
            .put('PW_Series__c', series)
            .put('PW_Version__c', versionNumber)
            .put('PW_Status__c', status)
            .put('PW_Body__c', TEXT)
            .put('PW_Validity_Months__c', 12)
            .put('PW_Requires_Guardian__c', false)
            .insertOne();
    }

    private static PW_WaiverDraftDto draft(Id templateId, String name, String body) {
        PW_WaiverDraftDto draft = new PW_WaiverDraftDto();
        draft.templateId = templateId;
        draft.name = name;
        draft.bodyHtml = body;
        draft.validityMonths = 12;
        draft.guardianForMinors = true;
        return draft;
    }

    private static PW_Waiver_Template__c reload(Id templateId) {
        return [
            SELECT
                Name,
                PW_Series__c,
                PW_Version__c,
                PW_Status__c,
                PW_Body__c,
                PW_Body_Digest__c,
                PW_Activated_On__c,
                PW_Validity_Months__c,
                PW_Requires_Guardian__c,
                PW_Scope_Json__c
            FROM PW_Waiver_Template__c
            WHERE Id = :templateId
            WITH SYSTEM_MODE
        ];
    }

    private static Integer templateCount() {
        return [SELECT COUNT() FROM PW_Waiver_Template__c WHERE CreatedDate = TODAY WITH SYSTEM_MODE];
    }

    private static String refusalOfDraft(PW_WaiverDraftDto draft) {
        try {
            service().saveTemplateDraft(draft);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static String refusalOfActivate(Id templateId) {
        try {
            service().activateTemplate(templateId);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static String refusalOfSend(List<Id> contactIds, Id templateId) {
        try {
            service().sendWaiverRequests(contactIds, templateId);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static Integer requestsQueued() {
        return [SELECT COUNT() FROM PW_Message__c WHERE PW_Template_Name__c = 'PW_Waiver_Request' WITH SYSTEM_MODE];
    }

    // saveTemplateDraft -----------------------------------------------------------------------

    @IsTest
    static void aDraftOfALiveWaiverStartsTheNextVersion() {
        PW_Waiver_Template__c live = version('warehouse', 1, 'Active');
        System.runAs(admin()) {
            Test.startTest();
            PW_WaiverTemplateViewDto view = service()
                .saveTemplateDraft(draft(live.Id, 'Warehouse Waiver', '<p>New text for 2027.</p>'));
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            PW_Waiver_Template__c next = reload(view.templateId);
            Assert.areNotEqual(live.Id, next.Id, 'A new version');
            Assert.areEqual(2, next.PW_Version__c, 'Version 2');
            Assert.areEqual('Draft', next.PW_Status__c, 'A draft');
            Assert.areEqual('warehouse', next.PW_Series__c, 'Same series');
            Assert.areEqual(12, next.PW_Validity_Months__c, '12 months');
            Assert.isTrue(next.PW_Requires_Guardian__c, 'Guardians sign for minors');
            PW_Waiver_Template__c first = reload(live.Id);
            Assert.areEqual('Active', first.PW_Status__c, 'Version 1 is still live');
            Assert.areEqual(TEXT, first.PW_Body__c, 'With its old text');
            Assert.areEqual('Draft', view.status, 'The answer is the draft');
            Assert.areEqual(0, view.acceptedCount, 'Nobody signed it');
            Assert.isTrue(queries <= 2, 'Within 2 SOQL: ' + queries);
            Assert.isTrue(dml <= 1, 'Within 1 DML: ' + dml);
        }
    }

    @IsTest
    static void savingAgainUpdatesTheOpenDraft() {
        PW_Waiver_Template__c live = version('warehouse', 1, 'Active');
        PW_Waiver_Template__c open = version('warehouse', 2, 'Draft');
        System.runAs(admin()) {
            PW_WaiverDraftDto fromLive = draft(live.Id, 'Warehouse Waiver', '<p>Changed.</p>');
            fromLive.roleIds = new List<Id>();
            PW_WaiverTemplateViewDto view = service().saveTemplateDraft(fromLive);
            Assert.areEqual(open.Id, view.templateId, 'The open draft, not a third version');
            PW_WaiverTemplateViewDto again = service().saveTemplateDraft(draft(open.Id, 'Warehouse', '<p>Again.</p>'));
            Assert.areEqual(open.Id, again.templateId, 'Still the same draft');
            Assert.areEqual('<p>Again.</p>', reload(open.Id).PW_Body__c, 'With the new text');
            Assert.areEqual(2, templateCount(), 'No new version');
        }
    }

    @IsTest
    static void aNewWaiverStartsAtVersionOneWithItsOwnSeries() {
        version('kitchen-waiver-00000000', 1, 'Active');
        System.runAs(admin()) {
            PW_WaiverDraftDto kitchen = draft(null, 'Kitchen Waiver', '<p>Wear closed shoes.</p>');
            kitchen.programIds = new List<Id>{ PW_TestDataFactoryPrograms.program().insertOne().Id };
            PW_WaiverTemplateViewDto view = service().saveTemplateDraft(kitchen);

            PW_Waiver_Template__c saved = reload(view.templateId);
            Assert.areEqual(1, saved.PW_Version__c, 'Version 1');
            Assert.areEqual('Draft', saved.PW_Status__c, 'A draft');
            Assert.isTrue(saved.PW_Series__c.startsWith('kitchen-waiver-'), 'Named after the waiver');
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Waiver_Template__c WHERE PW_Series__c = :saved.PW_Series__c WITH SYSTEM_MODE],
                'No other version shares its series'
            );
            Map<String, Object> scope = (Map<String, Object>) JSON.deserializeUntyped(saved.PW_Scope_Json__c);
            Assert.areEqual(1, ((List<Object>) scope.get('programIds')).size(), 'The picked program is saved');
            Assert.areEqual(0, ((List<Object>) scope.get('roleIds')).size(), 'No roles picked');
        }
    }

    @IsTest
    static void aDraftNeedsANameAndText() {
        System.runAs(admin()) {
            PW_WaiverDraftDto noText = draft(null, 'Kitchen Waiver', '');
            noText.guardianForMinors = false;
            PW_WaiverDraftDto tooLong = draft(null, 'Kitchen Waiver', TEXT);
            tooLong.validityMonths = 0;
            Assert.areEqual('PW_Error_Wvr_Empty_Body', refusalOfDraft(noText), 'Add the text first');
            Assert.areEqual('PW_Error_Wvr_Empty_Body', refusalOfDraft(draft(null, 'X', '<p> </p>')), 'Tags only');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOfDraft(draft(null, ' ', TEXT)), 'No name');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOfDraft(tooLong), 'Zero months');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOfDraft(null), 'No draft');
            Assert.areEqual(0, templateCount(), 'Nothing saved');
        }
    }

    @IsTest
    static void aDraftOfAMissingWaiverIsRefused() {
        PW_Waiver_Template__c gone = version('gone', 1, 'Draft');
        delete gone;
        System.runAs(admin()) {
            Assert.areEqual('PW_Error_Not_Found', refusalOfDraft(draft(gone.Id, 'Gone', TEXT)), 'No such waiver');
        }
    }

    @IsTest
    static void aUserWithoutPortwoodAccessSavesNothing() {
        System.runAs(PW_TestDataFactory.user().insertOne()) {
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                refusalOfDraft(draft(null, 'Kitchen Waiver', '<p>Wear closed shoes.</p>')),
                'Refused'
            );
            Assert.areEqual(0, service().listTemplates().size(), 'And sees no waivers');
        }
        Assert.areEqual(0, templateCount(), 'Nothing saved');
    }

    // activateTemplate ------------------------------------------------------------------------

    @IsTest
    static void publishingRetiresTheOldVersionAndMovesTheRequirement() {
        PW_Waiver_Template__c old = version('warehouse', 1, 'Active');
        PW_Waiver_Template__c next = version('warehouse', 2, 'Draft');
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        for (Contact each : people) {
            PW_TestDataFactoryCompliance.waiverAcceptance()
                .withContact(each.Id)
                .withWaiverTemplate(old.Id)
                .withStatus('Valid')
                .put('PW_Template_Version__c', 1)
                .insertOne();
        }
        PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
        Id requirementId = PW_TestDataFactoryCompliance.requirement()
            .put('PW_Requirement_Type__c', 'Waiver')
            .put('PW_Waiver_Template__c', old.Id)
            .insertOne()
            .Id;
        PW_TestDataFactoryCompliance.roleRequirement().withRole(role.Id).withRequirement(requirementId).insertOne();

        System.runAs(admin()) {
            Test.startTest();
            PW_WaiverTemplateViewDto view = service().activateTemplate(next.Id);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            PW_Waiver_Template__c live = reload(next.Id);
            Assert.areEqual('Active', live.PW_Status__c, 'Version 2 is live');
            Assert.isNotNull(live.PW_Activated_On__c, 'Since now');
            Assert.areEqual(PW_Digest.sha256Hex(TEXT), live.PW_Body_Digest__c, 'With the hash of its text');
            Assert.areEqual('Retired', reload(old.Id).PW_Status__c, 'Version 1 retired');
            for (PW_Waiver_Acceptance__c signature : [
                SELECT PW_Waiver_Template__c, PW_Template_Version__c, PW_Status__c
                FROM PW_Waiver_Acceptance__c
                WITH SYSTEM_MODE
            ]) {
                Assert.areEqual(old.Id, signature.PW_Waiver_Template__c, 'Still on version 1');
                Assert.areEqual(1, signature.PW_Template_Version__c, 'Version 1');
                Assert.areEqual('Valid', signature.PW_Status__c, 'Still counts');
            }
            Assert.areEqual(
                next.Id,
                [SELECT PW_Waiver_Template__c FROM PW_Requirement__c WHERE Id = :requirementId WITH SYSTEM_MODE]
                .PW_Waiver_Template__c,
                'The requirement moved'
            );
            Assert.areEqual('Active', view.status, 'The answer is version 2');
            Assert.areEqual(new List<Id>{ role.Id }, view.roleIds, 'Required for the same role');
            Assert.isTrue(queries <= 5, 'Within 5 SOQL: ' + queries);
            Assert.isTrue(dml <= 4, 'Within 4 DML: ' + dml);
        }
    }

    @IsTest
    static void publishingWritesTheRolesOfThePicks() {
        PW_Program__c kitchen = PW_TestDataFactoryPrograms.program().insertOne();
        PW_Role__c cook = PW_TestDataFactoryPrograms.role().withProgram(kitchen.Id).insertOne();
        PW_TestDataFactoryPrograms.role().withProgram(kitchen.Id).put('PW_Status__c', 'Closed').insertOne();
        PW_Role__c driver = PW_TestDataFactoryPrograms.role().insertOne();
        PW_Role__c dropped = PW_TestDataFactoryPrograms.role().insertOne();
        PW_Waiver_Template__c old = version('kitchen', 1, 'Active');
        Id requirementId = PW_TestDataFactoryCompliance.requirement()
            .put('PW_Requirement_Type__c', 'Waiver')
            .put('PW_Waiver_Template__c', old.Id)
            .insertOne()
            .Id;
        PW_TestDataFactoryCompliance.roleRequirement().withRole(dropped.Id).withRequirement(requirementId).insertOne();
        PW_Waiver_Template__c next = PW_TestDataFactoryCompliance.waiverTemplate()
            .put('PW_Series__c', 'kitchen')
            .put('PW_Version__c', 2)
            .put('PW_Status__c', 'Draft')
            .put('PW_Body__c', TEXT)
            .put(
                'PW_Scope_Json__c',
                JSON.serialize(
                    new Map<String, Object>{
                        'programIds' => new List<Id>{ kitchen.Id },
                        'roleIds' => new List<Id>{ driver.Id }
                    }
                )
            )
            .insertOne();

        System.runAs(admin()) {
            PW_WaiverTemplateViewDto view = service().activateTemplate(next.Id);
            Set<Id> required = new Set<Id>();
            for (PW_Role_Requirement__c link : [
                SELECT PW_Role__c
                FROM PW_Role_Requirement__c
                WHERE PW_Requirement__r.PW_Waiver_Template__c = :next.Id
                WITH SYSTEM_MODE
            ]) {
                required.add(link.PW_Role__c);
            }
            Assert.areEqual(
                new Set<Id>{ cook.Id, driver.Id },
                required,
                'The program\'s open role and the picked role'
            );
            Assert.areEqual(2, view.roleIds.size(), 'Both in the answer');
        }
    }

    @IsTest
    static void aFirstPublishCreatesTheRequirement() {
        PW_Waiver_Template__c first = version('new-one', 1, 'Draft');
        System.runAs(admin()) {
            PW_WaiverTemplateViewDto view = service().activateTemplate(first.Id);
            Assert.areEqual('Active', view.status, 'Live');
            Assert.areEqual(0, view.roleIds.size(), 'No roles picked');
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Requirement__c WHERE PW_Waiver_Template__c = :first.Id WITH SYSTEM_MODE],
                'One Waiver requirement'
            );
        }
    }

    @IsTest
    static void publishingIsRefusedForAMissingOrEmptyWaiver() {
        PW_Waiver_Template__c gone = version('gone', 1, 'Draft');
        delete gone;
        PW_Waiver_Template__c blank = PW_TestDataFactoryCompliance.waiverTemplate()
            .put('PW_Status__c', 'Draft')
            .put('PW_Body__c', '')
            .insertOne();
        System.runAs(admin()) {
            Assert.areEqual('PW_Error_Not_Found', refusalOfActivate(gone.Id), 'Deleted');
            Assert.areEqual('PW_Error_Not_Found', refusalOfActivate(null), 'No Id');
            Assert.areEqual('PW_Error_Wvr_Empty_Body', refusalOfActivate(blank.Id), 'No text');
        }
        Assert.areEqual('Draft', reload(blank.Id).PW_Status__c, 'Still a draft');
    }

    // listTemplates ---------------------------------------------------------------------------

    @IsTest
    static void theEditorListsEveryVersionWithItsSignatures() {
        PW_Waiver_Template__c first = version('warehouse', 1, 'Retired');
        PW_Waiver_Template__c second = version('warehouse', 2, 'Active');
        version('warehouse', 3, 'Draft');
        PW_TestDataFactoryCompliance.waiverTemplate()
            .put('Name', 'Kitchen Waiver')
            .put('PW_Status__c', 'Active')
            .put('PW_Body__c', TEXT)
            .insertOne();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        List<Contact> people = PW_TestDataFactory.createContacts(6);
        for (Integer index = 0; index < 6; index++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Waiver_Acceptance__c.PW_Contact__c => people[index].Id,
                    PW_Waiver_Acceptance__c.PW_Waiver_Template__c => index < 4 ? first.Id : second.Id
                }
            );
        }
        PW_TestDataFactoryCompliance.waiverAcceptance().insertRows(rows);

        System.runAs(coordinator()) {
            Test.startTest();
            List<PW_WaiverTemplateViewDto> views = service().listTemplates();
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(4, views.size(), 'Every version');
            Map<Integer, PW_WaiverTemplateViewDto> warehouse = new Map<Integer, PW_WaiverTemplateViewDto>();
            for (PW_WaiverTemplateViewDto view : views) {
                if (view.name == 'Warehouse Waiver') {
                    warehouse.put(view.version, view);
                }
            }
            Assert.areEqual(4, warehouse.get(1).acceptedCount, 'Four on version 1');
            Assert.areEqual(2, warehouse.get(2).acceptedCount, 'Two on version 2');
            Assert.areEqual(0, warehouse.get(3).acceptedCount, 'None on the draft');
            Assert.areEqual('Retired', warehouse.get(1).status, 'With its status');
            Assert.areEqual(TEXT, warehouse.get(2).bodyHtml, 'Its text');
            Assert.areEqual(12, warehouse.get(2).validityMonths, 'Valid for 12 months');
            Assert.isFalse(warehouse.get(2).guardianForMinors, 'Guardian flag');
            Assert.isTrue(queries <= 3, 'Within 3 SOQL: ' + queries);
        }
    }

    // sendWaiverRequests ----------------------------------------------------------------------

    @IsTest
    static void requestsAreQueuedForEachPerson() {
        PW_Waiver_Template__c live = version('warehouse', 1, 'Active');
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        System.runAs(coordinator()) {
            List<PW_RecordResultDto> results = service()
                .sendWaiverRequests(new List<Id>{ people[0].Id, people[1].Id }, live.Id);
            Assert.areEqual(2, results.size(), 'One result each');
            Assert.isTrue(results[0].success && results[1].success, 'Both queued');
        }
        Assert.areEqual(2, requestsQueued(), 'Two requests');
        Assert.areEqual(
            2,
            [SELECT COUNT() FROM PW_Message__c WHERE PW_Related_Record_Id__c = :live.Id WITH SYSTEM_MODE],
            'Each related to the waiver'
        );
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Waiver_Acceptance__c WITH SYSTEM_MODE], 'Nobody signed');
    }

    @IsTest
    static void aPersonWithNoEmailFailsAlone() {
        PW_Waiver_Template__c live = version('warehouse', 1, 'Active');
        Contact ana = PW_TestDataFactory.contact().insertOne();
        Contact dev = PW_TestDataFactory.contact().withEmail(null).insertOne();
        System.runAs(coordinator()) {
            List<PW_RecordResultDto> results = service().sendWaiverRequests(new List<Id>{ ana.Id, dev.Id }, live.Id);
            Assert.isTrue(results[0].success, 'Ana\'s queued');
            Assert.isFalse(results[1].success, 'Dev has no address');
            Assert.isNotNull(results[1].errorKey, 'With a reason');
        }
    }

    @IsTest
    static void requestsAreRefusedForADraftOrTooManyPeople() {
        PW_Waiver_Template__c draft = version('kitchen', 1, 'Draft');
        PW_Waiver_Template__c live = version('warehouse', 1, 'Active');
        List<Id> many = new List<Id>(new Map<Id, Contact>(PW_TestDataFactory.createContacts(201)).keySet());
        System.runAs(coordinator()) {
            Assert.areEqual('PW_Error_Wvr_Not_Active', refusalOfSend(new List<Id>{ many[0] }, draft.Id), 'Not live');
            Assert.areEqual('PW_Error_Too_Many', refusalOfSend(many, live.Id), '201 is too many');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOfSend(null, live.Id), 'No list');
            Assert.areEqual(0, service().sendWaiverRequests(new List<Id>(), live.Id).size(), 'Empty in, empty out');
        }
        Assert.areEqual(0, requestsQueued(), 'Nothing queued');
    }

    @IsTest
    static void twoHundredRequestsStayWithinBudget() {
        PW_Waiver_Template__c live = version('warehouse', 1, 'Active');
        List<Id> people = new List<Id>(new Map<Id, Contact>(PW_TestDataFactory.createContacts(200)).keySet());
        // A scratch org sends 15 emails a day, so Messaging is replaced by an outbox that accepts all.
        Outbox outbox = new Outbox();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', outbox);
        System.runAs(coordinator()) {
            Test.startTest();
            List<PW_RecordResultDto> results = service().sendWaiverRequests(people, live.Id);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'One result each');
            Assert.areEqual(200, outbox.handed.size(), 'All 200 handed to Messaging');
            PW_TemplatedSendDto first = outbox.handed[0];
            Assert.areEqual('PW_Waiver_Request', first.templateKey, 'The request email');
            Assert.areEqual(live.Id, first.relatedRecordId, 'Related to the waiver');
            Assert.areEqual('Warehouse Waiver', first.mergeValues.get('waiverName'), 'Naming it');
            Assert.isTrue(first.mergeValues.containsKey('signLink'), 'With the sign link');
            Assert.isTrue(queries <= 4, 'Within 4 SOQL: ' + queries);
            Assert.isTrue(dml <= 1, 'Within 1 DML: ' + dml);
            Assert.isTrue(cpu <= 1500, 'Within 1500 ms CPU: ' + cpu);
        }
    }

    /** Takes every send and reports each as queued. */
    private class Outbox implements PW_IMessagingSendsService {
        public final List<PW_TemplatedSendDto> handed = new List<PW_TemplatedSendDto>();

        /**
         * Keeps the sends and answers success for each.
         * @param sends the emails
         * @return one success per send
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            handed.addAll(sends);
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.recordId = send.contactId;
                result.success = true;
                results.add(result);
            }
            return results;
        }

        /**
         * Holds nothing.
         * @param asOf ignored
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }
}
