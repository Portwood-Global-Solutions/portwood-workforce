/**
 * Tests for PW_RecordSignatureAction and Waiver.recordExternalAcceptances (WVR-002): Flow records
 * signatures made outside the portal, and a bad row fails alone.
 */
@IsTest(testFor='ApexClass:PW_RecordSignatureAction, ApexClass:PW_WaiverSigningSystem')
private class PW_RecordSignatureActionTest {
    private static final String TEXT = '<p>Wear closed shoes.</p>';

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_Waiver_Template__c template(String status) {
        return PW_TestDataFactoryCompliance.waiverTemplate()
            .put('PW_Status__c', status)
            .put('PW_Series__c', 'warehouse-' + status)
            .put('PW_Body__c', TEXT)
            .put('PW_Validity_Months__c', 12)
            .insertOne();
    }

    private static PW_RecordSignatureAction.Request paper(Id contactId, Id templateId) {
        PW_RecordSignatureAction.Request row = new PW_RecordSignatureAction.Request();
        row.contactId = contactId;
        row.templateId = templateId;
        row.signedOn = Datetime.now().addHours(-2);
        row.channel = 'Paper';
        return row;
    }

    private static PW_ExternalAcceptanceDto asDto(PW_RecordSignatureAction.Request row) {
        PW_ExternalAcceptanceDto dto = new PW_ExternalAcceptanceDto();
        dto.contactId = row.contactId;
        dto.templateId = row.templateId;
        dto.signedOn = row.signedOn;
        dto.signedPdfId = row.signedPdfId;
        dto.channel = row.channel;
        dto.provider = row.provider ?? 'Native';
        dto.providerReference = row.providerReference;
        return dto;
    }

    private static String refusalOf(List<PW_ExternalAcceptanceDto> rows) {
        try {
            new PW_WaiverSigningService().recordExternalAcceptances(rows);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_Waiver_Acceptance__c savedFor(Id contactId) {
        return [
            SELECT PW_Provider__c, PW_Provider_Ref__c, PW_Channel__c, PW_Status__c, PW_Expires_On__c, PW_Pdf_File_Id__c
            FROM PW_Waiver_Acceptance__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
        ];
    }

    @IsTest
    static void eachInterviewGetsItsOwnResult() {
        System.runAs(admin()) {
            PW_Waiver_Template__c active = template('Active');
            Contact ana = PW_TestDataFactory.contact().insertOne();
            PW_RecordSignatureAction.Request bad = paper(ana.Id, active.Id);
            bad.channel = 'Carrier pigeon';
            bad.provider = 'DocGen';

            List<PW_RecordSignatureAction.Result> results = PW_RecordSignatureAction.record(
                new List<PW_RecordSignatureAction.Request>{ paper(ana.Id, active.Id), bad }
            );

            Assert.areEqual(2, results.size(), 'One result per interview');
            Assert.isTrue(results[0].success, 'The paper signature saved');
            Assert.isNotNull(results[0].signatureId, 'With its Id');
            Assert.isFalse(results[1].success, 'An unknown channel fails');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, results[1].errorKey, 'As a bad value');
            Assert.areEqual('Native', savedFor(ana.Id).PW_Provider__c, 'Native when the Flow leaves it blank');
        }
    }

    @IsTest
    static void outsideSignaturesKeepTheirChannelProviderAndPdf() {
        System.runAs(admin()) {
            PW_Waiver_Template__c active = template('Active');
            Contact ana = PW_TestDataFactory.contact().insertOne();
            Contact ben = PW_TestDataFactory.contact().insertOne();
            Contact signer = PW_TestDataFactory.contact().insertOne();
            PW_SignWaiverRequestDto signing = new PW_SignWaiverRequestDto();
            signing.templateId = active.Id;
            signing.typedName = 'Sam Shah';
            signing.consentGiven = true;
            signing.scrolledToEnd = true;
            signing.textDigestShown = PW_Digest.sha256Hex(TEXT);
            Id pdfId = new PW_WaiverSigningService()
                .signWaiver(new PW_Identity(signer.Id, PW_Identity.MODE_MAGIC_LINK, null), signing)
                .signedPdf.contentVersionId;
            PW_RecordSignatureAction.Request docgen = paper(ana.Id, active.Id);
            docgen.channel = 'Portal';
            docgen.provider = 'DocGen';
            docgen.providerReference = 'DOCGEN-123';
            docgen.signedPdfId = pdfId;
            PW_RecordSignatureAction.Request onPaper = paper(ben.Id, active.Id);
            onPaper.signedOn = Datetime.now().addDays(-3);
            PW_WaiverSigningSystem.published.clear();

            List<PW_RecordResultDto> results = new PW_WaiverSigningService()
                .recordExternalAcceptances(new List<PW_ExternalAcceptanceDto>{ asDto(docgen), asDto(onPaper) });

            Assert.isTrue(results[0].success && results[1].success, 'Both saved');
            PW_Waiver_Acceptance__c anas = savedFor(ana.Id);
            Assert.areEqual('DocGen', anas.PW_Provider__c, 'DocGen ran it');
            Assert.areEqual('DOCGEN-123', anas.PW_Provider_Ref__c, 'Its reference');
            Assert.isNotNull(anas.PW_Pdf_File_Id__c, 'Its PDF');
            Assert.areEqual(docgen.signedOn.date().addMonths(12), anas.PW_Expires_On__c, '12 months on');
            PW_Waiver_Acceptance__c bens = savedFor(ben.Id);
            Assert.areEqual('Paper', bens.PW_Channel__c, 'On paper');
            Assert.areEqual('Valid', bens.PW_Status__c, 'It counts');
            Assert.areEqual(onPaper.signedOn.date().addMonths(12), bens.PW_Expires_On__c, '12 months on');
            Assert.areEqual(2, PW_WaiverSigningSystem.published.size(), 'An event for each');
        }
    }

    @IsTest
    static void aBadOutsideRowFailsAlone() {
        System.runAs(admin()) {
            PW_Waiver_Template__c active = template('Active');
            PW_Waiver_Template__c draft = template('Draft');
            Contact ana = PW_TestDataFactory.contact().insertOne();
            Contact gone = PW_TestDataFactory.contact().insertOne();
            Id goneId = gone.Id;
            delete gone;
            PW_RecordSignatureAction.Request future = paper(ana.Id, active.Id);
            future.signedOn = Datetime.now().addDays(2);
            PW_RecordSignatureAction.Request badPdf = paper(ana.Id, active.Id);
            badPdf.signedPdfId = ana.Id;
            PW_RecordSignatureAction.Request fax = paper(ana.Id, active.Id);
            fax.channel = 'Fax';
            List<PW_ExternalAcceptanceDto> rows = new List<PW_ExternalAcceptanceDto>{
                asDto(paper(ana.Id, active.Id)),
                asDto(paper(goneId, active.Id)),
                asDto(paper(ana.Id, draft.Id)),
                asDto(fax),
                asDto(future),
                asDto(badPdf),
                null
            };

            List<PW_RecordResultDto> results = new PW_WaiverSigningService().recordExternalAcceptances(rows);

            Assert.isTrue(results[0].success, 'Ana\'s row saved');
            for (Integer index = 1; index < results.size(); index++) {
                Assert.isFalse(results[index].success, 'Row ' + index + ' fails');
                Assert.areEqual(PW_Exception.LABEL_VALIDATION, results[index].errorKey, 'As a bad value');
            }
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Waiver_Acceptance__c WHERE PW_Contact__c = :ana.Id WITH SYSTEM_MODE],
                'Only one saved'
            );
        }
    }

    @IsTest
    static void moreThan200RowsAreRefused() {
        System.runAs(admin()) {
            Id activeId = template('Active').Id;
            List<PW_ExternalAcceptanceDto> rows = new List<PW_ExternalAcceptanceDto>();
            for (Contact each : PW_TestDataFactory.createContacts(201)) {
                rows.add(asDto(paper(each.Id, activeId)));
            }
            Assert.areEqual('PW_Error_Too_Many', refusalOf(rows), '201 is too many');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOf(null), 'No list');
            Assert.areEqual(
                0,
                new PW_WaiverSigningService().recordExternalAcceptances(new List<PW_ExternalAcceptanceDto>()).size(),
                'Empty in, empty out'
            );
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Waiver_Acceptance__c WITH SYSTEM_MODE], 'Nothing saved');
        }
    }

    @IsTest
    static void twoHundredRowsStayWithinBudget() {
        System.runAs(admin()) {
            Id activeId = template('Active').Id;
            List<PW_ExternalAcceptanceDto> rows = new List<PW_ExternalAcceptanceDto>();
            for (Contact each : PW_TestDataFactory.createContacts(200)) {
                rows.add(asDto(paper(each.Id, activeId)));
            }

            Test.startTest();
            List<PW_RecordResultDto> results = new PW_WaiverSigningService().recordExternalAcceptances(rows);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'One result per row');
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Waiver_Acceptance__c WHERE PW_Status__c = 'Valid' WITH SYSTEM_MODE],
                'All saved'
            );
            Assert.areEqual(200, PW_WaiverSigningSystem.published.size(), 'An event each');
            Assert.isTrue(queries <= 3, 'Within 3 SOQL: ' + queries);
            // One insert plus the Waiver Signed publish, which Apex counts as a DML statement.
            Assert.isTrue(dml <= 2, 'Within 2 DML: ' + dml);
            Assert.isTrue(cpu <= 1500, 'Within 1500 ms CPU: ' + cpu);
        }
    }
}
