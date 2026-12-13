/**
 * Tests for PW_WaiverSigningService (WVR-002): signed waivers for staff, who still must sign, portal
 * and kiosk signing, outside signatures from Flow, and the nightly expiry.
 */
@IsTest(
    testFor='ApexClass:PW_WaiverSigningService, ApexClass:PW_WaiverSigningSystem, ApexClass:PW_WaiverSigningPortal, ApexClass:PW_WaiverSigningEvidence, ApexClass:PW_WaiverSigningNeeds, ApexClass:PW_WaiverSigningViews'
)
private class PW_WaiverSigningServiceTest {
    // A 1x1 PNG, as the signing pad sends it.
    private static final String PNG = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
    private static final String BODY = '<p>Wear closed shoes. Lift with your legs.</p>';

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_WaiverSigningService service() {
        return new PW_WaiverSigningService();
    }

    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static PW_Waiver_Template__c waiver(String status, Integer version, Boolean guardian) {
        return PW_TestDataFactoryCompliance.waiverTemplate()
            .put('Name', 'Warehouse Waiver')
            .put('PW_Series__c', 'warehouse')
            .put('PW_Status__c', status)
            .put('PW_Version__c', version)
            .put('PW_Body__c', BODY)
            .put('PW_Validity_Months__c', 12)
            .put('PW_Requires_Guardian__c', guardian)
            .insertOne();
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactory.contact().put('FirstName', 'Test').put('LastName', lastName).insertOne();
    }

    private static Contact minorOf(Id guardianId) {
        return PW_TestDataFactory.contact()
            .withAge(15)
            .put('FirstName', 'Mia')
            .put('LastName', 'Cole')
            .put('PW_Guardian__c', guardianId)
            .insertOne();
    }

    // A role that needs the waiver, and a shift of it at a place, starting at a time.
    private static PW_Shift__c shiftNeeding(PW_Waiver_Template__c template, Id locationId, Datetime start) {
        PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
        PW_Requirement__c requirement = PW_TestDataFactoryCompliance.requirement()
            .put('PW_Requirement_Type__c', 'Waiver')
            .put('PW_Waiver_Template__c', template.Id)
            .insertOne();
        PW_TestDataFactoryCompliance.roleRequirement().withRole(role.Id).withRequirement(requirement.Id).insertOne();
        return PW_TestDataFactoryScheduling.shift()
            .withRole(role.Id)
            .withStart(start)
            .withEnd(start.addHours(3))
            .put('PW_Location__c', locationId)
            .insertOne();
    }

    private static void book(Id shiftId, Id contactId) {
        PW_TestDataFactoryScheduling.assignment()
            .withShift(shiftId)
            .withContact(contactId)
            .withStatus('Confirmed')
            .insertOne();
    }

    private static PW_Waiver_Acceptance__c signature(Id contactId, Id templateId, Date expiresOn) {
        return signed(contactId, templateId).withExpiresOn(expiresOn).insertOne();
    }

    private static PW_TestDataFactoryCompliance.WaiverAcceptanceBuilder signed(Id contactId, Id templateId) {
        return PW_TestDataFactoryCompliance.waiverAcceptance()
            .withContact(contactId)
            .withWaiverTemplate(templateId)
            .withStatus('Valid')
            .put('PW_Accepted_On__c', Datetime.now().addDays(-30));
    }

    private static PW_SignWaiverRequestDto request(PW_Waiver_Template__c template, Id forContactId) {
        PW_SignWaiverRequestDto request = new PW_SignWaiverRequestDto();
        request.templateId = template.Id;
        request.forContactId = forContactId;
        request.typedName = 'Ana Ruiz';
        request.inkImage = PNG;
        request.consentGiven = true;
        request.scrolledToEnd = true;
        request.textDigestShown = PW_Digest.sha256Hex(BODY);
        return request;
    }

    private static PW_Identity kioskAt(Id locationId) {
        PW_Kiosk_Device__c device = PW_TestDataFactoryOperations.kioskDevice()
            .put('PW_Location__c', locationId)
            .put('PW_Active__c', true)
            .insertOne();
        return PW_Identity.forKiosk(device.Id, null);
    }

    private static List<PW_Waiver_Acceptance__c> signaturesOf(Id contactId) {
        return [
            SELECT
                PW_Contact__c,
                PW_Template_Version__c,
                PW_Status__c,
                PW_Accepted_By__c,
                PW_Guardian__c,
                PW_Accepted_On__c,
                PW_Expires_On__c,
                PW_Electronic_Consent__c,
                PW_Typed_Name__c,
                PW_Text_Digest__c,
                PW_Channel__c,
                PW_Provider__c,
                PW_Provider_Ref__c,
                PW_Ink_Image_File_Id__c,
                PW_Pdf_File_Id__c
            FROM PW_Waiver_Acceptance__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
        ];
    }

    /** Calls an operation and answers the label key it was refused with, or null. */
    private class Refusal {
        String ofSign(PW_Identity identity, PW_SignWaiverRequestDto request) {
            try {
                service().signWaiver(identity, request);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }

        String ofToSign(PW_Identity identity, Id forContactId) {
            try {
                service().listWaiversToSign(identity, forContactId);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }

        String ofMine(PW_Identity identity) {
            try {
                service().listMySignedWaivers(identity);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }

        String ofSigned(List<Id> contactIds) {
            try {
                service().listSignedWaivers(contactIds);
            } catch (PW_Exception error) {
                return error.getLabelKey();
            }
            return null;
        }
    }

    // listSignedWaivers -----------------------------------------------------------------------

    @IsTest
    static void listSignedWaiversShowsOnlyThePeopleAskedFor() {
        PW_Waiver_Template__c current = waiver('Active', 2, false);
        PW_Waiver_Template__c old = waiver('Retired', 1, false);
        Contact ana = person('Ruiz');
        Contact ben = person('Cole');
        service().signWaiver(signedIn(ana.Id), request(current, null));
        signed(ana.Id, old.Id).withStatus('Expired').withExpiresOn(Date.today().addYears(-1)).insertOne();
        signature(ben.Id, current.Id, Date.today().addMonths(11));

        System.runAs(coordinator()) {
            Test.startTest();
            List<PW_SignedWaiverViewDto> views = service().listSignedWaivers(new List<Id>{ ana.Id });
            Test.stopTest();

            Assert.areEqual(2, views.size(), 'Both of Ana\'s signatures, and nothing of Ben\'s');
            PW_SignedWaiverViewDto latest = views[0];
            Assert.areEqual(2, latest.version, 'Newest first: version 2');
            Assert.areEqual('Valid', latest.status, 'Version 2 counts');
            Assert.areEqual('Test Ruiz', latest.signedByName, 'Ana signed for herself');
            Assert.areEqual('Test Ruiz', latest.forContactName, 'It covers Ana');
            Assert.areEqual(Date.today().addMonths(12), latest.expiresOn, 'It lasts 12 months');
            Assert.isFalse(latest.expiresSoon, 'A year away is not soon');
            Assert.isNotNull(latest.signedPdf, 'The signed PDF is linked');
            Assert.areEqual('Expired', views[1].status, 'Version 1 is expired');
        }
    }

    @IsTest
    static void aSignatureEndingWithinThirtyDaysShowsAsExpiring() {
        PW_Waiver_Template__c current = waiver('Active', 1, false);
        Contact ana = person('Ruiz');
        signature(ana.Id, current.Id, Date.today().addDays(20));

        System.runAs(coordinator()) {
            PW_SignedWaiverViewDto view = service().listSignedWaivers(new List<Id>{ ana.Id })[0];

            Assert.areEqual('Valid', view.status, 'Still valid');
            Assert.isTrue(view.expiresSoon, 'Ends within 30 days');
            Assert.areEqual(Date.today().addDays(20), view.expiresOn, 'Its last day');
        }
    }

    @IsTest
    static void listSignedWaiversRefusesMoreThan200People() {
        System.runAs(admin()) {
            List<Id> ids = new List<Id>();
            for (Contact each : PW_TestDataFactory.createContacts(201)) {
                ids.add(each.Id);
            }
            Assert.areEqual('PW_Error_Too_Many', new Refusal().ofSigned(ids), '201 is too many');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, new Refusal().ofSigned(null), 'No list is a bad input');
        }
    }

    @IsTest
    static void aUserWithoutPortwoodAccessSeesNoSignatures() {
        PW_Waiver_Template__c current = waiver('Active', 1, false);
        Contact ana = person('Ruiz');
        signature(ana.Id, current.Id, Date.today().addMonths(6));
        User outsider = PW_TestDataFactory.user().insertOne();

        System.runAs(outsider) {
            Assert.areEqual(0, service().listSignedWaivers(new List<Id>{ ana.Id }).size(), 'Nothing without access');
        }
        Assert.areEqual(1, signaturesOf(ana.Id).size(), 'Nothing changed');
    }

    @IsTest
    static void listSignedWaiversFor200PeopleStaysWithinBudget() {
        PW_Waiver_Template__c current = waiver('Active', 1, false);
        Contact first = person('Ruiz');
        PW_SignWaiverResultDto signed = service().signWaiver(signedIn(first.Id), request(current, null));
        List<Contact> people = PW_TestDataFactory.createContacts(199);
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        List<Id> ids = new List<Id>{ first.Id };
        for (Contact each : people) {
            ids.add(each.Id);
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Waiver_Acceptance__c.PW_Contact__c => each.Id,
                    PW_Waiver_Acceptance__c.PW_Waiver_Template__c => current.Id,
                    PW_Waiver_Acceptance__c.PW_Status__c => 'Valid',
                    PW_Waiver_Acceptance__c.PW_Pdf_File_Id__c => signed.signedPdf.contentVersionId
                }
            );
        }
        PW_TestDataFactoryCompliance.waiverAcceptance().insertRows(rows);

        System.runAs(coordinator()) {
            Test.startTest();
            List<PW_SignedWaiverViewDto> views = service().listSignedWaivers(ids);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, views.size(), 'One view per person');
            for (PW_SignedWaiverViewDto view : views) {
                Assert.isNotNull(view.signedPdf, 'Each has its PDF link');
            }
            Assert.isTrue(queries <= 3, 'Within 3 SOQL: ' + queries);
            Assert.areEqual(0, dml, 'No DML');
            Assert.isTrue(cpu <= 800, 'Within 800 ms CPU: ' + cpu);
        }
    }

    // listWaiversToSign -----------------------------------------------------------------------

    @IsTest
    static void aGuardianSeesTheirOwnWaiverAndTheirMinors() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 2, true);
            PW_Shift__c shift = shiftNeeding(current, null, Datetime.now().addDays(3));
            Contact ben = person('Cole');
            Contact mia = minorOf(ben.Id);
            book(shift.Id, ben.Id);
            book(shift.Id, mia.Id);

            Test.startTest();
            List<PW_WaiverToSignDto> toSign = service().listWaiversToSign(signedIn(ben.Id), null);
            Integer queries = Limits.getQueries();
            Test.stopTest();

            Assert.areEqual(2, toSign.size(), 'One for Ben, one for Mia');
            Assert.areEqual(ben.Id, toSign[0].forContactId, 'Ben comes first');
            Assert.isFalse(toSign[0].guardianSigning, 'Ben signs for himself');
            Assert.areEqual(mia.Id, toSign[1].forContactId, 'Then Mia');
            Assert.areEqual('Mia Cole', toSign[1].forContactName, 'With her name');
            Assert.isTrue(toSign[1].guardianSigning, 'Ben signs as her guardian');
            Assert.areEqual(2, toSign[0].version, 'The Active version');
            Assert.areEqual(BODY, toSign[0].bodyHtml, 'The full text');
            Assert.areEqual(PW_Digest.sha256Hex(BODY), toSign[0].textDigest, 'Its hash');
            Assert.isTrue(queries <= 5, 'Within 5 SOQL: ' + queries);
        }
    }

    @IsTest
    static void aWaiverAlreadySignedIsNotListedAgain() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 1, false);
            PW_Shift__c shift = shiftNeeding(current, null, Datetime.now().addDays(3));
            Contact ana = person('Ruiz');
            book(shift.Id, ana.Id);
            signature(ana.Id, current.Id, Date.today().addMonths(6));

            Assert.areEqual(0, service().listWaiversToSign(signedIn(ana.Id), null).size(), 'Nothing to sign');
            Assert.areEqual(
                0,
                service().listWaiversToSign(signedIn(person('Shah').Id), null).size(),
                'No shifts, nothing to sign'
            );
        }
    }

    @IsTest
    static void aVolunteerCannotListAMinorWhoIsNotTheirs() {
        System.runAs(admin()) {
            Contact ben = person('Cole');
            Contact mia = minorOf(ben.Id);
            Contact ana = person('Ruiz');

            Assert.areEqual(
                'PW_Error_Not_Found',
                new Refusal().ofToSign(signedIn(ana.Id), mia.Id),
                'Mia is not Ana\'s'
            );
            Assert.isNull(new Refusal().ofToSign(signedIn(ben.Id), mia.Id), 'Mia is Ben\'s');
        }
    }

    @IsTest
    static void aKioskListsWaiversOnlyForSomeoneBookedThereToday() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 1, false);
            PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().insertOne();
            PW_Shift__c shift = shiftNeeding(current, warehouse.Id, Datetime.now());
            Contact ana = person('Ruiz');
            Contact dev = person('Shah');
            book(shift.Id, ana.Id);
            PW_Identity kiosk = kioskAt(warehouse.Id);

            Assert.areEqual(1, service().listWaiversToSign(kiosk, ana.Id).size(), 'Ana is booked here today');
            Assert.areEqual('PW_Error_Ksk_Not_Here', new Refusal().ofToSign(kiosk, dev.Id), 'Dev is not');
            Assert.areEqual('PW_Error_Ksk_Not_Here', new Refusal().ofToSign(kiosk, null), 'A kiosk names a person');
        }
    }

    // signWaiver ------------------------------------------------------------------------------

    @IsTest
    static void signingStoresTheEvidenceTheFilesAndAnEvent() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 2, false);
            Contact ana = person('Ruiz');

            Test.startTest();
            PW_SignWaiverResultDto result = service().signWaiver(signedIn(ana.Id), request(current, null));
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            List<PW_Waiver_Acceptance__c> saved = signaturesOf(ana.Id);
            Assert.areEqual(1, saved.size(), 'One signature');
            PW_Waiver_Acceptance__c signature = saved[0];
            Assert.areEqual(2, signature.PW_Template_Version__c, 'Version 2');
            Assert.areEqual('Valid', signature.PW_Status__c, 'It counts');
            Assert.areEqual('Self', signature.PW_Accepted_By__c, 'Ana signed for herself');
            Assert.isNotNull(signature.PW_Accepted_On__c, 'Signed now');
            Assert.areEqual(Date.today().addMonths(12), signature.PW_Expires_On__c, '12 months');
            Assert.isTrue(signature.PW_Electronic_Consent__c, 'She agreed to sign online');
            Assert.areEqual('Ana Ruiz', signature.PW_Typed_Name__c, 'Her typed name');
            Assert.areEqual(PW_Digest.sha256Hex(BODY), signature.PW_Text_Digest__c, 'The hash of the text');
            Assert.areEqual('Portal', signature.PW_Channel__c, 'From the portal');
            Assert.areEqual('Native', signature.PW_Provider__c, 'Native signing');
            Set<Id> linked = new Set<Id>();
            for (ContentDocumentLink link : [
                SELECT ContentDocument.LatestPublishedVersionId
                FROM ContentDocumentLink
                WHERE LinkedEntityId = :ana.Id
                WITH SYSTEM_MODE
            ]) {
                linked.add(link.ContentDocument.LatestPublishedVersionId);
            }
            Assert.isTrue(linked.contains(signature.PW_Ink_Image_File_Id__c), 'The mark is on Ana\'s Contact');
            Assert.isTrue(linked.contains(signature.PW_Pdf_File_Id__c), 'The PDF is on Ana\'s Contact');
            Assert.areEqual(signature.PW_Pdf_File_Id__c, result.signedPdf.contentVersionId, 'The answer links the PDF');
            Assert.isNotNull(result.acceptanceId, 'The answer names the signature');
            Assert.areEqual(Date.today().addMonths(12), result.expiresOn, 'And when it ends');
            Assert.areEqual(1, PW_WaiverSigningSystem.published.size(), 'One Waiver Signed event');
            Assert.areEqual(ana.Id, PW_WaiverSigningSystem.published[0].PW_Contact_Id__c, 'For Ana');
            Assert.areEqual(current.Id, PW_WaiverSigningSystem.published[0].PW_Waiver_Template_Id__c, 'For the waiver');
            Assert.isTrue(queries <= 6, 'Within 6 SOQL: ' + queries);
            Assert.isTrue(dml <= 4, 'Within 4 DML: ' + dml);
        }
    }

    @IsTest
    static void aKioskSignsForSomeoneBookedThereToday() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 1, false);
            PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().insertOne();
            PW_Shift__c shift = shiftNeeding(current, warehouse.Id, Datetime.now());
            Contact ana = person('Ruiz');
            Contact dev = person('Shah');
            book(shift.Id, ana.Id);
            PW_Identity kiosk = kioskAt(warehouse.Id);

            service().signWaiver(kiosk, request(current, ana.Id));

            PW_Waiver_Acceptance__c signature = signaturesOf(ana.Id)[0];
            Assert.areEqual('Kiosk', signature.PW_Channel__c, 'Signed at the kiosk');
            Assert.areEqual('Self', signature.PW_Accepted_By__c, 'By Ana');
            Assert.areEqual(1, PW_WaiverSigningSystem.published.size(), 'One event');
            Assert.areEqual(
                'PW_Error_Ksk_Not_Here',
                new Refusal().ofSign(kiosk, request(current, dev.Id)),
                'Dev is not here'
            );
            Assert.areEqual(0, signaturesOf(dev.Id).size(), 'Dev has no signature');
        }
    }

    @IsTest
    static void aGuardianSignsForTheirMinor() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 1, true);
            Contact ben = person('Cole');
            Contact mia = minorOf(ben.Id);
            PW_SignWaiverRequestDto request = request(current, mia.Id);
            request.typedName = 'Ben Cole';

            service().signWaiver(signedIn(ben.Id), request);

            PW_Waiver_Acceptance__c signature = signaturesOf(mia.Id)[0];
            Assert.areEqual('Guardian', signature.PW_Accepted_By__c, 'Signed as guardian');
            Assert.areEqual(ben.Id, signature.PW_Guardian__c, 'By Ben');
            Assert.areEqual('Ben Cole', signature.PW_Typed_Name__c, 'With Ben\'s name');
            Assert.areEqual(0, signaturesOf(ben.Id).size(), 'Ben has none of his own');
            Assert.areEqual(mia.Id, PW_WaiverSigningSystem.published[0].PW_Contact_Id__c, 'The event names Mia');
        }
    }

    @IsTest
    static void nobodySignsForSomeoneWhoIsNotTheirs() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 1, true);
            Contact ben = person('Cole');
            Contact mia = minorOf(ben.Id);
            Contact ana = person('Ruiz');
            Contact dev = person('Shah');

            Assert.areEqual(
                'PW_Error_Not_Found',
                new Refusal().ofSign(signedIn(ana.Id), request(current, mia.Id)),
                'Mia is not Ana\'s'
            );
            Assert.areEqual(
                'PW_Error_Not_Found',
                new Refusal().ofSign(signedIn(ana.Id), request(current, dev.Id)),
                'Dev is an adult'
            );
            Assert.areEqual(0, signaturesOf(mia.Id).size() + signaturesOf(dev.Id).size(), 'Nothing saved');
        }
    }

    @IsTest
    static void aMinorCannotSignAGuardianWaiverForThemselves() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 1, true);
            Contact mia = minorOf(person('Cole').Id);

            Assert.areEqual(
                'PW_Error_Wvr_Guardian_Required',
                new Refusal().ofSign(signedIn(mia.Id), request(current, null)),
                'A guardian must sign'
            );
            Assert.areEqual(0, signaturesOf(mia.Id).size(), 'Nothing saved');
        }
    }

    @IsTest
    static void changedTextIsRefused() {
        System.runAs(admin()) {
            PW_Waiver_Template__c retired = waiver('Retired', 2, false);
            PW_Waiver_Template__c current = waiver('Active', 3, false);
            Contact ana = person('Ruiz');
            PW_SignWaiverRequestDto wrongHash = request(current, null);
            wrongHash.textDigestShown = PW_Digest.sha256Hex('something else');

            Assert.areEqual(
                'PW_Error_Wvr_Text_Changed',
                new Refusal().ofSign(signedIn(ana.Id), request(retired, null)),
                'Version 2 retired'
            );
            Assert.areEqual(
                'PW_Error_Wvr_Text_Changed',
                new Refusal().ofSign(signedIn(ana.Id), wrongHash),
                'The hash does not match'
            );
            Assert.areEqual(0, signaturesOf(ana.Id).size(), 'Nothing saved');
        }
    }

    @IsTest
    static void unreadOrUnagreedOrBadInputIsRefused() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 1, false);
            PW_Waiver_Template__c draft = waiver('Draft', 2, false);
            Contact ana = person('Ruiz');
            PW_Identity identity = signedIn(ana.Id);
            PW_SignWaiverRequestDto noConsent = request(current, null);
            noConsent.consentGiven = false;
            PW_SignWaiverRequestDto notRead = request(current, null);
            notRead.scrolledToEnd = false;
            PW_SignWaiverRequestDto longName = request(current, null);
            longName.typedName = 'a'.repeat(121);
            PW_SignWaiverRequestDto notPng = request(current, null);
            notPng.inkImage = 'bm90IGEgcG5n';
            PW_SignWaiverRequestDto badBase64 = request(current, null);
            badBase64.inkImage = 'iVBORw0KGgo%%%';

            Refusal refusal = new Refusal();
            Assert.areEqual('PW_Error_Wvr_Consent_Missing', refusal.ofSign(identity, noConsent), 'Consent');
            Assert.areEqual('PW_Error_Wvr_Not_Scrolled', refusal.ofSign(identity, notRead), 'Read to the end');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal.ofSign(identity, longName), 'Name too long');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal.ofSign(identity, notPng), 'Not a PNG');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal.ofSign(identity, badBase64), 'Not base64');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal.ofSign(identity, null), 'No request');
            Assert.areEqual(
                'PW_Error_Not_Found',
                refusal.ofSign(identity, request(draft, null)),
                'Drafts are not signed'
            );
            Assert.areEqual(0, signaturesOf(ana.Id).size(), 'Nothing saved');
        }
    }

    @IsTest
    static void aTypedNameAloneSigns() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 1, false);
            Contact ana = person('Ruiz');
            PW_SignWaiverRequestDto typedOnly = request(current, null);
            typedOnly.inkImage = 'data:image/png;base64,' + PNG;
            service().signWaiver(signedIn(ana.Id), typedOnly);
            PW_SignWaiverRequestDto noMark = request(current, null);
            noMark.inkImage = '';
            service().signWaiver(signedIn(person('Shah').Id), noMark);

            Assert.isNotNull(signaturesOf(ana.Id)[0].PW_Ink_Image_File_Id__c, 'A data URL mark is kept');
        }
    }

    @IsTest
    static void noIdentityOrTheWrongScopeIsNotAuthorized() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 1, false);
            Contact ana = person('Ruiz');
            PW_Identity kiosk = kioskAt(PW_TestDataFactoryPrograms.location().insertOne().Id);
            Refusal refusal = new Refusal();

            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                refusal.ofSign(null, request(current, ana.Id)),
                'No identity'
            );
            Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, refusal.ofToSign(null, null), 'No identity');
            Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, refusal.ofMine(null), 'No identity');
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                refusal.ofMine(kiosk),
                'A kiosk reads no one\'s signatures'
            );
            PW_Identity retired = PW_Identity.forKiosk(ana.Id, null);
            Assert.areEqual(
                PW_Exception.LABEL_NOT_AUTHORIZED,
                refusal.ofSign(retired, request(current, ana.Id)),
                'No such kiosk'
            );
            Assert.areEqual(0, signaturesOf(ana.Id).size(), 'Nothing saved');
        }
    }

    // listMySignedWaivers ---------------------------------------------------------------------

    @IsTest
    static void myWaiversShowMineAndThoseISignedAsGuardian() {
        System.runAs(admin()) {
            PW_Waiver_Template__c current = waiver('Active', 2, true);
            Contact ana = person('Ruiz');
            Contact ben = person('Cole');
            Contact mia = minorOf(ben.Id);
            service().signWaiver(signedIn(ana.Id), request(current, null));
            service().signWaiver(signedIn(ben.Id), request(current, null));
            service().signWaiver(signedIn(ben.Id), request(current, mia.Id));

            Test.startTest();
            List<PW_SignedWaiverViewDto> anas = service().listMySignedWaivers(signedIn(ana.Id));
            Integer queries = Limits.getQueries();
            List<PW_SignedWaiverViewDto> bens = service().listMySignedWaivers(signedIn(ben.Id));
            Test.stopTest();

            Assert.areEqual(1, anas.size(), 'Only Ana\'s');
            Assert.areEqual('Valid', anas[0].status, 'It counts');
            Assert.isNotNull(anas[0].signedPdf.downloadUrl, 'With a PDF link');
            Assert.isTrue(queries <= 3, 'Within 3 SOQL: ' + queries);
            Assert.areEqual(2, bens.size(), 'Ben\'s own and Mia\'s');
            Boolean sawMia = false;
            for (PW_SignedWaiverViewDto view : bens) {
                sawMia = sawMia || (view.forContactName == 'Mia Cole' && view.signedByName == 'Test Cole');
            }
            Assert.isTrue(sawMia, 'Ben signed for Mia');
        }
    }
}
