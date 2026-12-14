/**
 * Tests for the Background Check Form in the Signing part (WVR-010, A38): listWaiversToSign lists one
 * form per check waiting for it, for the volunteer and their minors, never at a kiosk; signWaiver with
 * backgroundCheckId saves the signature and records it on that check through recordCheckConsent.
 */
@IsTest(
    testFor='ApexClass:PW_WaiverSigningService, ApexClass:PW_WaiverSigningSystem, ApexClass:PW_WaiverSigningPortal, ApexClass:PW_WaiverSigningNeeds'
)
private class PW_WaiverCheckFormTest {
    private static final String BODY = '<p>I allow Portwood to request a background check about me.</p>';
    private static final String NOT_FOUND = 'PW_Error_Not_Found';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_WaiverSigningService service() {
        return new PW_WaiverSigningService();
    }

    private static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    // The setting as an admin leaves it: blank, so the default series applies.
    private static void defaultSetting() {
        PW_WaiverSigningNeeds.settingsInUse = new PW_Settings__mdt();
    }

    private static PW_Waiver_Template__c form(String series, String status) {
        return PW_TestDataFactoryCompliance.waiverTemplate()
            .put('Name', 'Background Check Authorization')
            .put('PW_Series__c', series)
            .put('PW_Status__c', status)
            .put('PW_Version__c', 1)
            .put('PW_Body__c', BODY)
            .put('PW_Validity_Months__c', 12)
            .put('PW_Requires_Guardian__c', true)
            .insertOne();
    }

    private static PW_Waiver_Template__c activeForm() {
        return form(PW_WaiverSigningNeeds.DEFAULT_CHECK_FORM, 'Active');
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactory.contact().put('FirstName', 'Test').put('LastName', lastName).insertOne();
    }

    private static PW_Background_Check__c check(Id contactId, String status, String packageName) {
        return PW_TestDataFactoryProviderSlots.backgroundCheck()
            .withContact(contactId)
            .withStatus(status)
            .put('PW_Package_Name__c', packageName)
            .insertOne();
    }

    private static PW_SignWaiverRequestDto request(PW_Waiver_Template__c template, Id checkId) {
        PW_SignWaiverRequestDto request = new PW_SignWaiverRequestDto();
        request.templateId = template.Id;
        request.backgroundCheckId = checkId;
        request.typedName = 'Cy Lane';
        request.consentGiven = true;
        request.scrolledToEnd = true;
        request.textDigestShown = PW_Digest.sha256Hex(BODY);
        return request;
    }

    private static PW_Background_Check__c reread(Id checkId) {
        return [
            SELECT PW_Status__c, PW_Consent_Waiver__c, PW_Consent_Given_On__c
            FROM PW_Background_Check__c
            WHERE Id = :checkId
        ];
    }

    private static Integer signaturesOf(Id contactId) {
        return [SELECT COUNT() FROM PW_Waiver_Acceptance__c WHERE PW_Contact__c = :contactId];
    }

    private static String errorOf(PW_Identity identity, PW_SignWaiverRequestDto request) {
        try {
            service().signWaiver(identity, request);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    @IsTest
    static void aVolunteerSeesOneFormPerWaitingCheckForThemAndTheirMinors() {
        System.runAs(runner()) {
            defaultSetting();
            PW_Waiver_Template__c template = activeForm();
            Contact cy = person('Lane');
            Contact minor = PW_TestDataFactory.contact()
                .withAge(15)
                .put('LastName', 'Lane Jr')
                .put('PW_Guardian__c', cy.Id)
                .insertOne();
            PW_Background_Check__c bc5 = check(cy.Id, 'Consent Needed', 'Driving Record');
            PW_Background_Check__c minors = check(minor.Id, 'Consent Needed', 'Basic');
            check(cy.Id, 'Clear', 'Criminal');
            check(person('Ortiz').Id, 'Consent Needed', 'Basic');

            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            List<PW_WaiverToSignDto> toSign = service().listWaiversToSign(signedIn(cy.Id), null);
            queries = Limits.getQueries() - queries;
            dml = Limits.getDmlStatements() - dml;
            Test.stopTest();

            Assert.areEqual(2, toSign.size(), 'One form per waiting check of Cy and her minor: ' + toSign);
            Assert.areEqual(bc5.Id, toSign[0].backgroundCheckId, 'Cy\'s own check first');
            Assert.areEqual('Driving Record', toSign[0].checkPackage, 'With its package');
            Assert.areEqual(template.Id, toSign[0].templateId, 'For the Active form');
            Assert.areEqual(cy.Id, toSign[0].forContactId, 'For Cy');
            Assert.areEqual(minors.Id, toSign[1].backgroundCheckId, 'Then her minor\'s check');
            Assert.isTrue(toSign[1].guardianSigning, 'Which Cy signs as Guardian');
            Assert.isTrue(queries <= 7, 'Within 7 SOQL: ' + queries);
            Assert.areEqual(0, dml, 'No DML');
        }
    }

    @IsTest
    static void aGuardianOfTwentyMinorsWithWaitingChecksStaysWithinBudget() {
        System.runAs(runner()) {
            defaultSetting();
            activeForm();
            Contact guardian = person('Guardian');
            List<Contact> minors = PW_TestDataFactory.contact()
                .withAge(14)
                .put('LastName', 'Minor')
                .put('PW_Guardian__c', guardian.Id)
                .insertMany(20);
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Contact minor : minors) {
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Background_Check__c.PW_Contact__c => minor.Id,
                        PW_Background_Check__c.PW_Status__c => 'Consent Needed'
                    }
                );
            }
            PW_TestDataFactoryProviderSlots.backgroundCheck().insertRows(rows);

            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer cpu = Limits.getCpuTime();
            List<PW_WaiverToSignDto> toSign = service().listWaiversToSign(signedIn(guardian.Id), null);
            queries = Limits.getQueries() - queries;
            cpu = Limits.getCpuTime() - cpu;
            Test.stopTest();

            Assert.areEqual(20, toSign.size(), 'One form per minor\'s check');
            Assert.isTrue(queries <= 7, 'Within 7 SOQL: ' + queries);
            Assert.isTrue(cpu <= 800, 'Within 800 ms CPU: ' + cpu);
        }
    }

    @IsTest
    static void withNoActiveFormOrWithAnotherSeriesSetNoCheckIsListed() {
        System.runAs(runner()) {
            defaultSetting();
            form(PW_WaiverSigningNeeds.DEFAULT_CHECK_FORM, 'Draft');
            Contact cy = person('Lane');
            check(cy.Id, 'Consent Needed', 'Driving Record');

            Assert.isTrue(
                service().listWaiversToSign(signedIn(cy.Id), null).isEmpty(),
                'No Active form: nothing listed'
            );

            activeForm();
            PW_WaiverSigningNeeds.settingsInUse = new PW_Settings__mdt(PW_Check_Form_Series__c = ' other-form ');
            Assert.areEqual('other-form', PW_WaiverSigningNeeds.checkFormSeries(), 'The setting wins, trimmed');
            Assert.isTrue(
                service().listWaiversToSign(signedIn(cy.Id), null).isEmpty(),
                'The setting names a series with no Active version: nothing listed'
            );
        }
    }

    @IsTest
    static void aVolunteerSignsTheFormAndItIsRecordedOnThatCheckOnly() {
        System.runAs(runner()) {
            defaultSetting();
            PW_Waiver_Template__c template = activeForm();
            Contact cy = person('Lane');
            PW_Background_Check__c bc5 = check(cy.Id, 'Consent Needed', 'Driving Record');
            PW_Background_Check__c other = check(cy.Id, 'Consent Needed', 'Criminal');

            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            PW_SignWaiverResultDto signed = service().signWaiver(signedIn(cy.Id), request(template, bc5.Id));
            queries = Limits.getQueries() - queries;
            dml = Limits.getDmlStatements() - dml;
            Test.stopTest();

            PW_Background_Check__c after = reread(bc5.Id);
            Assert.areEqual(signed.acceptanceId, after.PW_Consent_Waiver__c, 'BC-5 has the signature as its form');
            Assert.isNotNull(after.PW_Consent_Given_On__c, 'Authorized On is set');
            Assert.areEqual('Consent Needed', after.PW_Status__c, 'The check stays at Consent Needed');
            Assert.isNull(reread(other.Id).PW_Consent_Waiver__c, 'Cy\'s other check still waits for its own form');
            Assert.isTrue(queries <= 8, 'Within 8 SOQL: ' + queries);
            Assert.isTrue(dml <= 5, 'Within 5 DML: ' + dml);

            List<PW_WaiverToSignDto> left = service().listWaiversToSign(signedIn(cy.Id), null);
            Assert.areEqual(1, left.size(), 'Only the other check is left: ' + left);
            Assert.areEqual(other.Id, left[0].backgroundCheckId, 'BC-5 is no longer listed');
        }
    }

    @IsTest
    static void anotherPersonsCheckALateCheckOrAnotherWaiverIsNotFoundAndSavesNothing() {
        System.runAs(runner()) {
            defaultSetting();
            PW_Waiver_Template__c template = activeForm();
            PW_Waiver_Template__c warehouse = form('warehouse', 'Active');
            Contact cy = person('Lane');
            PW_Background_Check__c bc7 = check(person('Ortiz').Id, 'Consent Needed', 'Basic');
            PW_Background_Check__c late = check(cy.Id, 'In Progress', 'Basic');
            PW_Background_Check__c mine = check(cy.Id, 'Consent Needed', 'Basic');

            Test.startTest();
            String othersCheck = errorOf(signedIn(cy.Id), request(template, bc7.Id));
            String lateCheck = errorOf(signedIn(cy.Id), request(template, late.Id));
            String notTheForm = errorOf(signedIn(cy.Id), request(warehouse, mine.Id));
            Test.stopTest();

            Assert.areEqual(NOT_FOUND, othersCheck, 'Ben\'s BC-7 is not Cy\'s');
            Assert.areEqual(NOT_FOUND, lateCheck, 'A check past Consent Needed');
            Assert.areEqual(NOT_FOUND, notTheForm, 'A waiver that is not the Background Check Form');
            Assert.areEqual(0, signaturesOf(cy.Id), 'No Waiver Signature is saved');
            Assert.isNull(reread(bc7.Id).PW_Consent_Waiver__c, 'BC-7 has no Authorization Form');
            Assert.isNull(reread(mine.Id).PW_Consent_Waiver__c, 'Cy\'s check is untouched');
        }
    }

    @IsTest
    static void aKioskNeverListsOrSignsTheForm() {
        System.runAs(runner()) {
            defaultSetting();
            PW_Waiver_Template__c template = activeForm();
            PW_Location__c warehouse = PW_TestDataFactoryPrograms.location().insertOne();
            Contact cy = person('Lane');
            PW_Background_Check__c bc5 = check(cy.Id, 'Consent Needed', 'Driving Record');
            PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .withRole(role.Id)
                .withStart(Datetime.now().addMinutes(30))
                .withEnd(Datetime.now().addHours(3))
                .put('PW_Location__c', warehouse.Id)
                .insertOne();
            PW_TestDataFactoryScheduling.assignment()
                .withShift(shift.Id)
                .withContact(cy.Id)
                .withStatus('Confirmed')
                .insertOne();
            PW_Kiosk_Device__c device = PW_TestDataFactoryOperations.kioskDevice()
                .put('PW_Location__c', warehouse.Id)
                .put('PW_Active__c', true)
                .insertOne();
            PW_Identity kiosk = PW_Identity.forKiosk(device.Id, null);
            PW_SignWaiverRequestDto withCheck = request(template, bc5.Id);
            withCheck.forContactId = cy.Id;
            PW_SignWaiverRequestDto withoutCheck = request(template, null);
            withoutCheck.forContactId = cy.Id;

            Test.startTest();
            List<PW_WaiverToSignDto> listed = service().listWaiversToSign(kiosk, cy.Id);
            String signedWithCheck = errorOf(kiosk, withCheck);
            String signedWithoutCheck = errorOf(kiosk, withoutCheck);
            Test.stopTest();

            Assert.isTrue(listed.isEmpty(), 'A kiosk lists no Background Check Form: ' + listed);
            Assert.areEqual(NOT_FOUND, signedWithCheck, 'A kiosk may not sign the form for a check');
            Assert.areEqual(NOT_FOUND, signedWithoutCheck, 'Nor sign the form at all');
            Assert.areEqual(0, signaturesOf(cy.Id), 'Nothing is saved');
            Assert.isNull(reread(bc5.Id).PW_Consent_Waiver__c, 'The check is untouched');
        }
    }
}
