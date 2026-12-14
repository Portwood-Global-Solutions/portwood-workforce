@IsTest(
    testFor='ApexClass:PW_ProviderSlotsConsentService, ApexClass:PW_ProviderSlotsConsentSystem, ApexClass:PW_ProviderSlotsConsentServiceStub'
)
private class PW_ProviderSlotsConsentServiceTest {
    private static PW_IProviderSlotsConsentService service() {
        return new PW_ProviderSlotsConsentService();
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactoryPeople.contact().put('LastName', lastName).insertOne();
    }

    private static PW_Background_Check__c waiting(Id contactId, String packageName) {
        return PW_TestDataFactoryProviderSlots.backgroundCheck()
            .withContact(contactId)
            .put('PW_Package_Name__c', packageName)
            .insertOne();
    }

    private static Id signedForm(Id contactId) {
        return PW_TestDataFactoryCompliance.waiverAcceptance().withContact(contactId).insertOne().Id;
    }

    // Signed On is left blank unless a test sets it.
    private static PW_CheckConsentDto consent(Id checkId, Id contactId, Id formId) {
        PW_CheckConsentDto consent = new PW_CheckConsentDto();
        consent.checkId = checkId;
        consent.contactId = contactId;
        consent.acceptanceId = formId;
        return consent;
    }

    // Waiver.signWaiver runs as the person signing; the system part needs no access of theirs.
    private static User signer() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static PW_Background_Check__c reread(Id checkId) {
        return [
            SELECT PW_Status__c, PW_Consent_Waiver__c, PW_Consent_Given_On__c, PW_Contact__c
            FROM PW_Background_Check__c
            WHERE Id = :checkId
            WITH SYSTEM_MODE
        ];
    }

    @IsTest
    static void aSignedFormIsRecordedOnItsOwnCheckOnly() {
        Contact cy = person('Lane');
        Contact ben = person('Ortiz');
        PW_Background_Check__c bc5 = waiting(cy.Id, 'Driving Record');
        PW_Background_Check__c bc6 = waiting(cy.Id, 'Basic');
        PW_Background_Check__c bc7 = waiting(ben.Id, 'Basic');
        Id ws1 = signedForm(cy.Id);
        Datetime now = Datetime.now();
        PW_CheckConsentDto bc5Signed = consent(bc5.Id, cy.Id, ws1);
        bc5Signed.signedOn = now;

        User signedBy = signer();
        List<PW_RecordResultDto> results;
        Integer queries;
        Integer saves;
        Test.startTest();
        System.runAs(signedBy) {
            Integer startQueries = Limits.getQueries();
            Integer startSaves = Limits.getDmlStatements();
            results = service()
                .recordCheckConsent(new List<PW_CheckConsentDto>{ bc5Signed, consent(bc7.Id, cy.Id, ws1) });
            queries = Limits.getQueries() - startQueries;
            saves = Limits.getDmlStatements() - startSaves;
        }
        Test.stopTest();

        Assert.isTrue(results[0].success, 'BC-5 is recorded');
        Assert.areEqual(bc5.Id, results[0].recordId, 'Answers in order');
        Assert.areEqual(ws1, reread(bc5.Id).PW_Consent_Waiver__c, 'BC-5 has Authorization Form WS-1');
        Assert.areEqual(now, reread(bc5.Id).PW_Consent_Given_On__c, 'Authorized On is when it was signed');
        Assert.areEqual('Consent Needed', reread(bc5.Id).PW_Status__c, 'Status stays Consent Needed');
        Assert.isFalse(results[1].success, 'BC-7 is not Cy\'s');
        Assert.areEqual('PW_Error_Not_Found', results[1].errorKey, 'Not found, alone');
        Assert.isNull(reread(bc7.Id).PW_Consent_Waiver__c, 'BC-7 is unchanged');
        Assert.isNull(reread(bc6.Id).PW_Consent_Waiver__c, 'BC-6 has no Authorization Form');
        Assert.isTrue(queries <= 1, 'At most 1 query, used ' + queries);
        Assert.isTrue(saves <= 1, 'At most 1 save, used ' + saves);
    }

    @IsTest
    static void aCheckPastConsentNeededOrNamedTwiceFailsAlone() {
        Contact cy = person('Lane');
        Id form = signedForm(cy.Id);
        PW_Background_Check__c requested = waiting(cy.Id, 'Basic');
        PW_ProviderSlotsGuard.turnOn();
        try {
            Database.update(
                new PW_Background_Check__c(Id = requested.Id, PW_Status__c = 'Requested'),
                AccessLevel.SYSTEM_MODE
            );
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
        PW_Background_Check__c open = waiting(cy.Id, 'Driving Record');

        List<PW_RecordResultDto> results;
        System.runAs(signer()) {
            results = service()
                .recordCheckConsent(
                    new List<PW_CheckConsentDto>{
                        consent(requested.Id, cy.Id, form),
                        consent(open.Id, cy.Id, form),
                        consent(open.Id, cy.Id, form),
                        consent(open.Id, cy.Id, null),
                        null
                    }
                );
        }

        Assert.areEqual('PW_Error_Not_Found', results[0].errorKey, 'Past Consent Needed');
        Assert.isNull(reread(requested.Id).PW_Consent_Waiver__c, 'The requested check is unchanged');
        Assert.isTrue(results[1].success, 'The open check is recorded once');
        Assert.isNotNull(reread(open.Id).PW_Consent_Given_On__c, 'Blank Signed On means now');
        Assert.areEqual('PW_Error_Not_Found', results[2].errorKey, 'Named twice');
        Assert.areEqual('PW_Error_Not_Found', results[3].errorKey, 'No form');
        Assert.areEqual('PW_Error_Not_Found', results[4].errorKey, 'A blank row');
        Assert.isTrue(service().recordCheckConsent(null).isEmpty(), 'Nothing given, nothing done');
    }

    @IsTest
    static void twoHundredConsentsStayWithinBudgetAndMoreAreRefused() {
        List<Contact> people = PW_TestDataFactoryPeople.contact().insertMany(200);
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact checked : people) {
            rows.add(new Map<SObjectField, Object>{ PW_Background_Check__c.PW_Contact__c => checked.Id });
        }
        List<PW_Background_Check__c> checks = PW_TestDataFactoryProviderSlots.backgroundCheck().insertRows(rows);
        Id form = signedForm(people[0].Id);
        List<PW_CheckConsentDto> consents = new List<PW_CheckConsentDto>();
        for (PW_Background_Check__c check : checks) {
            consents.add(consent(check.Id, check.PW_Contact__c, form));
        }

        List<PW_RecordResultDto> results;
        Integer queries;
        Integer saves;
        Integer cpu;
        Test.startTest();
        System.runAs(signer()) {
            Integer startQueries = Limits.getQueries();
            Integer startSaves = Limits.getDmlStatements();
            Integer startCpu = Limits.getCpuTime();
            results = service().recordCheckConsent(consents);
            queries = Limits.getQueries() - startQueries;
            saves = Limits.getDmlStatements() - startSaves;
            cpu = Limits.getCpuTime() - startCpu;
            consents.add(consent(checks[0].Id, people[0].Id, form));
            try {
                service().recordCheckConsent(consents);
                Assert.fail('201 rows are refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'Too many');
            }
        }
        Test.stopTest();

        for (PW_RecordResultDto result : results) {
            Assert.isTrue(result.success, 'Every check is recorded');
        }
        Assert.isTrue(queries <= 1, 'At most 1 query, used ' + queries);
        Assert.isTrue(saves <= 1, 'At most 1 save, used ' + saves);
        Assert.isTrue(cpu <= 1000, 'At most 1000 ms of CPU, used ' + cpu);
    }

    @IsTest
    static void aSafetyOfficerStillCannotSetTheFormOnTheRecord() {
        User officer = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Safety_Officer' }
        );
        System.runAs(officer) {
            Contact cy = person('Lane');
            PW_Background_Check__c check = waiting(cy.Id, 'Basic');
            Id form = signedForm(cy.Id);
            Database.SaveResult saved = Database.update(
                new PW_Background_Check__c(
                    Id = check.Id,
                    PW_Consent_Waiver__c = form,
                    PW_Consent_Given_On__c = Datetime.now()
                ),
                false,
                AccessLevel.USER_MODE
            );
            Assert.isFalse(saved.isSuccess(), 'Authorization Form and Authorized On are not editable');
            Assert.isNull(reread(check.Id).PW_Consent_Waiver__c, 'Nothing changed');
        }
    }

    @IsTest
    static void theGeneratedStubSaysItIsNotBuilt() {
        System.runAs(signer()) {
            try {
                new PW_ProviderSlotsConsentServiceStub().recordCheckConsent(new List<PW_CheckConsentDto>());
                Assert.fail('The stub answers nothing');
            } catch (Exception error) {
                Assert.isTrue(error.getMessage().contains('recordCheckConsent'), 'Names the operation');
            }
        }
    }
}
