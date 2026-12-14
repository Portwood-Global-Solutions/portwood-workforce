/**
 * Tests for anonymizing people through the Requests part of the DataRequests service (DRQ-001,
 * score/acceptance/drq.feature): placeholders on the Contact, answers and messages cleared,
 * sessions revoked, hours kept, and signed waivers kept while they are on hold. Staff run as an
 * admin made by the factory.
 */
@IsTest(testFor='ApexClass:PW_DataRequestsAnonymizeSystem, ApexClass:PW_DataRequestsRequestsService')
private class PW_DataRequestsAnonymizeSystemTest {
    private static User admin() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    // A person with an email address and a phone, and Lifetime Hours when given.
    private static Contact person(String first, String last, Decimal hours) {
        Map<SObjectField, Object> values = new Map<SObjectField, Object>{
            Contact.FirstName => first,
            Contact.LastName => last,
            Contact.Email => first.toLowerCase() +
            '.' +
            last.toLowerCase() +
            '@example.org',
            Contact.Phone => '555-0100',
            Contact.PW_Lifetime_Hours__c => hours
        };
        return PW_TestDataFactory.createContacts(new List<Map<SObjectField, Object>>{ values })[0];
    }

    private static Contact reload(Id personId) {
        return [
            SELECT
                PW_Anonymized_On__c,
                PW_Lifetime_Hours__c,
                PW_Emergency_Contact_Phone__c,
                PW_Emergency_Contact_Name__c,
                MailingCity,
                Birthdate,
                Phone,
                Email,
                LastName,
                FirstName
            FROM Contact
            WHERE Id = :personId
            WITH SYSTEM_MODE
        ];
    }

    private static void assertAnonymized(Contact anonymized) {
        Assert.areEqual('Anonymized Person', anonymized.FirstName + ' ' + anonymized.LastName, 'Placeholder names');
        Assert.isNull(anonymized.Email, 'No email address');
        Assert.isNull(anonymized.Phone, 'No phone number');
        Assert.isNotNull(anonymized.PW_Anonymized_On__c, 'Anonymized On is set');
        Assert.areEqual(Date.today(), anonymized.PW_Anonymized_On__c.date(), 'To today');
    }

    // Ana: email, phone, birthdate, city, emergency contact, an Application with 5 answers, 3
    // Messages, 2 live Portal Sessions, and 40 approved hours.
    private static Contact anaWithEverything() {
        Contact ana = person('Ana', 'Ruiz', 40);
        Database.update(
            new Contact(
                Id = ana.Id,
                Birthdate = Date.newInstance(1990, 4, 2),
                MailingCity = 'Springfield',
                PW_Emergency_Contact_Name__c = 'Rosa Ruiz',
                PW_Emergency_Contact_Phone__c = '555-0199'
            ),
            AccessLevel.SYSTEM_MODE
        );
        PW_Application__c application = PW_TestDataFactoryIntake.application().withContact(ana.Id).insertOne();
        PW_TestDataFactoryIntake.applicationAnswer()
            .withApplication(application.Id)
            .put('PW_Answer_Text__c', 'I like working with kids')
            .insertMany(5);
        PW_TestDataFactoryEngagement.message()
            .withContact(ana.Id)
            .put('PW_Subject__c', 'See you Saturday')
            .put('PW_Body__c', 'Hi Ana')
            .put('PW_Email_Address__c', 'ana.ruiz@example.org')
            .insertMany(3);
        PW_TestDataFactoryPlatform.portalSession().withContact(ana.Id).insertMany(2);
        PW_TestDataFactoryScheduling.timeEntry().withContact(ana.Id).withStatus('Approved').withHours(20).insertMany(2);
        return ana;
    }

    @IsTest
    static void anonymizingReplacesDetailsRevokesSessionsAndKeepsHours() {
        System.runAs(admin()) {
            Contact ana = anaWithEverything();
            Test.startTest();
            List<PW_AnonymizeResultDto> results = PW_DataRequestsServices.requests()
                .anonymizeContacts(new List<Id>{ ana.Id });
            Test.stopTest();
            Contact now = reload(ana.Id);
            assertAnonymized(now);
            Assert.isNull(now.Birthdate, 'No birthdate');
            Assert.isNull(now.MailingCity, 'No city');
            Assert.isNull(now.PW_Emergency_Contact_Name__c, 'No emergency contact');
            Assert.isNull(now.PW_Emergency_Contact_Phone__c, 'No emergency phone');
            Assert.isTrue(now.PW_Lifetime_Hours__c == 40, 'Her Lifetime Hours stay');
            // Long text cannot be filtered in a query, so each record is checked here.
            List<PW_Application_Answer__c> answers = [
                SELECT PW_Answer_Text__c
                FROM PW_Application_Answer__c
                WHERE PW_Application__r.PW_Contact__c = :ana.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(5, answers.size(), 'Her 5 answers are still there');
            for (PW_Application_Answer__c answer : answers) {
                Assert.isNull(answer.PW_Answer_Text__c, 'With no answer text');
            }
            List<PW_Message__c> messages = [
                SELECT PW_Subject__c, PW_Body__c, PW_Email_Address__c
                FROM PW_Message__c
                WHERE PW_Contact__c = :ana.Id
                WITH SYSTEM_MODE
            ];
            Assert.isTrue(messages.size() >= 3, 'Her 3 messages are still there');
            for (PW_Message__c message : messages) {
                Assert.isNull(message.PW_Subject__c, 'With no subject');
                Assert.isNull(message.PW_Body__c, 'No body');
                Assert.isNull(message.PW_Email_Address__c, 'And no address');
            }
            Assert.areEqual(
                2,
                [SELECT COUNT() FROM PW_Portal_Session__c WHERE PW_Revoked__c = TRUE WITH SYSTEM_MODE],
                'Both sessions are revoked'
            );
            AggregateResult hours = [SELECT SUM(PW_Hours__c) total FROM PW_Time_Entry__c WITH SYSTEM_MODE];
            Assert.isTrue((Decimal) hours.get('total') == 40, 'Her time entries still add up to 40 hours');
            Assert.areEqual(ana.Id, results[0].contactId, 'Her row');
            Assert.isTrue(results[0].anonymized, 'Anonymized');
            Assert.isTrue(results[0].hoursKept == 40, 'Hours kept');
            Assert.areEqual(2, results[0].sessionsRevoked, 'Sessions revoked');
            Assert.areEqual(0, results[0].waiversKept, 'No waivers kept');
            Assert.isNull(results[0].errorKey, 'No error');
        }
    }

    @IsTest
    static void anonymizingKeepsSignedWaiversThatAreStillOnHold() {
        System.runAs(admin()) {
            List<Contact> pair = new List<Contact>{ person('Ana', 'Ruiz', null), person('Ben', 'Cole', null) };
            PW_Waiver_Acceptance__c anaWaiver = PW_TestDataFactoryCompliance.waiverAcceptance()
                .withContact(pair[0].Id)
                .withStatus('Valid')
                .put('PW_Typed_Name__c', 'Ana Ruiz')
                .put('PW_Accepted_On__c', Datetime.now().addDays(-30))
                .insertOne();
            PW_Waiver_Acceptance__c benWaiver = PW_TestDataFactoryCompliance.waiverAcceptance()
                .withContact(pair[1].Id)
                .withStatus('Expired')
                .withExpiresOn(Date.today().addYears(-8))
                .put('PW_Typed_Name__c', 'Ben Cole')
                .put('PW_IP_Address__c', '203.0.113.9')
                .insertOne();
            Test.startTest();
            List<PW_AnonymizeResultDto> results = PW_DataRequestsServices.requests()
                .anonymizeContacts(new List<Id>{ pair[0].Id, pair[1].Id });
            Test.stopTest();
            Assert.isTrue(results[0].anonymized, 'Ana is anonymized');
            Assert.areEqual(1, results[0].waiversKept, 'Her waiver is kept');
            Assert.areEqual('PW_Error_Drq_Waiver_Hold', results[0].errorKey, 'And her row says so');
            Assert.areEqual(0, results[1].waiversKept, 'Ben\'s ended 8 years ago, so it is not kept');
            Assert.isNull(results[1].errorKey, 'No hold for Ben');
            Map<Id, PW_Waiver_Acceptance__c> waivers = new Map<Id, PW_Waiver_Acceptance__c>(
                [SELECT PW_Typed_Name__c, PW_IP_Address__c FROM PW_Waiver_Acceptance__c WITH SYSTEM_MODE]
            );
            Assert.areEqual('Ana Ruiz', waivers.get(anaWaiver.Id).PW_Typed_Name__c, 'Ana\'s waiver is unchanged');
            Assert.areEqual(
                'Person',
                waivers.get(benWaiver.Id).PW_Typed_Name__c,
                'Ben\'s signed name is a placeholder'
            );
            Assert.isNull(waivers.get(benWaiver.Id).PW_IP_Address__c, 'And his address is gone');
            assertAnonymized(reload(pair[0].Id));
        }
    }

    @IsTest
    static void twoHundredPeopleAreAnonymizedInOneCallWithinBudget() {
        System.runAs(admin()) {
            List<Contact> crowd = PW_TestDataFactory.createContacts(200);
            List<Map<SObjectField, Object>> applications = new List<Map<SObjectField, Object>>();
            List<Map<SObjectField, Object>> messages = new List<Map<SObjectField, Object>>();
            List<Map<SObjectField, Object>> sessions = new List<Map<SObjectField, Object>>();
            List<Id> ids = new List<Id>();
            for (Contact person : crowd) {
                ids.add(person.Id);
                applications.add(new Map<SObjectField, Object>{ PW_Application__c.PW_Contact__c => person.Id });
                messages.add(new Map<SObjectField, Object>{ PW_Message__c.PW_Contact__c => person.Id });
                sessions.add(new Map<SObjectField, Object>{ PW_Portal_Session__c.PW_Contact__c => person.Id });
                person.PW_Lifetime_Hours__c = 2;
            }
            Database.update(crowd, AccessLevel.SYSTEM_MODE);
            PW_TestDataFactoryIntake.application().insertRows(applications);
            PW_TestDataFactoryEngagement.message().insertRows(messages);
            PW_TestDataFactoryPlatform.portalSession().insertRows(sessions);
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            List<PW_AnonymizeResultDto> results = PW_DataRequestsServices.requests().anonymizeContacts(ids);
            Integer usedQueries = Limits.getQueries() - queries;
            Integer usedStatements = Limits.getDmlStatements() - statements;
            Integer usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
            Assert.areEqual(200, results.size(), 'A row per person');
            for (PW_AnonymizeResultDto result : results) {
                Assert.isTrue(result.anonymized, 'Anonymized');
                Assert.isTrue(result.hoursKept == 2, 'With 2 hours kept');
            }
            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM Contact
                    WHERE FirstName = 'Anonymized' AND PW_Anonymized_On__c = TODAY
                    WITH SYSTEM_MODE
                ],
                'Every Contact has placeholders'
            );
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Portal_Session__c WHERE PW_Revoked__c = TRUE WITH SYSTEM_MODE],
                'Every session is revoked'
            );
            Assert.isTrue(usedQueries <= 6, 'Budget is 6 SOQL; used ' + usedQueries);
            Assert.isTrue(usedStatements <= 5, 'Budget is 5 DML; used ' + usedStatements);
            Assert.isTrue(usedCpu <= 6000, 'Budget is 6000 ms CPU; used ' + usedCpu);
        }
    }

    @IsTest
    static void anonymizingIsRefusedForTooManyOrWithoutAccessAndSkipsWhoIsNotFound() {
        Contact ben = person('Ben', 'Cole', null);
        List<Id> many = new List<Id>();
        while (many.size() <= 200) {
            many.add(ben.Id);
        }
        System.runAs(admin()) {
            Test.startTest();
            try {
                PW_DataRequestsServices.requests().anonymizeContacts(many);
                Assert.fail('At most 200');
            } catch (PW_Exception refusal) {
                Assert.areEqual('PW_Error_Too_Many', refusal.getLabelKey(), 'Too many');
            }
            Id notAPerson = UserInfo.getUserId();
            List<PW_AnonymizeResultDto> results = PW_DataRequestsServices.requests()
                .anonymizeContacts(new List<Id>{ notAPerson });
            Assert.areEqual('PW_Error_Not_Found', results[0].errorKey, 'An Id that is not a person is not found');
            Assert.isFalse(results[0].anonymized, 'And nothing is anonymized');
            Assert.isTrue(PW_DataRequestsServices.requests().anonymizeContacts(null).isEmpty(), 'Nobody, nothing');
            Test.stopTest();
        }
        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            try {
                PW_DataRequestsServices.requests().anonymizeContacts(new List<Id>{ ben.Id });
                Assert.fail('Only staff who may edit data requests anonymize');
            } catch (PW_Exception refusal) {
                Assert.areEqual('PW_Error_Not_Authorized', refusal.getLabelKey(), 'Not authorized');
            }
        }
        Assert.areEqual('Ben', reload(ben.Id).FirstName, 'Ben is unchanged');
    }
}
