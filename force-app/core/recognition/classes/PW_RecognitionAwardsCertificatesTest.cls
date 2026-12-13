/**
 * Tests for Recognition.issueCertificates (REC-001): PW_RecognitionAwardsService and
 * PW_RecognitionAwardsCertificates. Sends and the document provider are test doubles.
 */
@IsTest(testFor='ApexClass:PW_RecognitionAwardsService, ApexClass:PW_RecognitionAwardsCertificates')
private class PW_RecognitionAwardsCertificatesTest {
    private static PW_IRecognitionAwardsService service() {
        return PW_RecognitionServices.awards();
    }

    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    private static void useProvider(String className) {
        PW_RecognitionAwardsService.settingsOverride = new PW_Settings__mdt(PW_Document_Provider__c = className);
    }

    private static List<Id> idsOf(List<SObject> records) {
        return new List<Id>(new Map<Id, SObject>(records).keySet());
    }

    private static void assertRefused(String labelKey, PW_Exception error) {
        Assert.isNotNull(error, 'The call is refused');
        Assert.areEqual(labelKey, error.getLabelKey(), 'Refused with ' + labelKey);
    }

    private static List<PW_Volunteer_Milestone__c> reachedThisWeek(Integer count) {
        PW_Milestone__c hundred = PW_TestDataFactoryRecognition.milestone()
            .put('Name', '100 Hours')
            .put('PW_Email_Award__c', true)
            .insertOne();
        List<Contact> people = PW_TestDataFactory.contact().insertMany(count);
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Volunteer_Milestone__c.PW_Contact__c => person.Id,
                    PW_Volunteer_Milestone__c.PW_Milestone__c => hundred.Id,
                    PW_Volunteer_Milestone__c.PW_Reached_On__c => Date.today().addDays(-2)
                }
            );
        }
        return PW_TestDataFactoryRecognition.volunteerMilestone().insertRows(rows);
    }

    @IsTest
    static void issueCertificatesMakesAFileForEachAndEmailsIt() {
        System.runAs(coordinator()) {
            List<PW_Volunteer_Milestone__c> reached = reachedThisWeek(2);
            useProvider('PW_RecognitionAwardsDoubles.PdfProvider');
            PW_RecognitionAwardsDoubles.Sender sender = PW_RecognitionAwardsDoubles.installSender();

            Test.startTest();
            List<PW_FileLinkDto> links = service().issueCertificates(idsOf(reached));
            Test.stopTest();

            Assert.areEqual(2, links.size(), 'Two certificates');
            Assert.isTrue(links[0].fileName.endsWith('.pdf'), 'A PDF file name');
            Assert.isTrue(links[0].downloadUrl.endsWith(links[0].contentVersionId), 'A download URL');
            Map<Id, PW_Volunteer_Milestone__c> rows = new Map<Id, PW_Volunteer_Milestone__c>(
                [SELECT Id, PW_Award_File_Id__c FROM PW_Volunteer_Milestone__c]
            );
            Assert.areEqual(
                links[0].contentVersionId,
                rows.get(reached[0].Id).PW_Award_File_Id__c,
                'Points to its PDF'
            );
            Assert.areEqual(2, sender.sent.size(), 'An email each');
            Assert.areEqual('PW_Milestone_Award_Pdf', sender.sent[0].templateKey, 'The certificate email');
            Assert.areEqual(reached[0].Id, sender.sent[0].relatedRecordId, 'Related to the Volunteer Milestone');
        }
    }

    @IsTest
    static void issueCertificatesNeedsAUsableDocumentProvider() {
        System.runAs(coordinator()) {
            List<Id> reached = idsOf(reachedThisWeek(1));
            PW_RecognitionAwardsDoubles.Sender sender = PW_RecognitionAwardsDoubles.installSender();
            List<String> providers = new List<String>{ '', 'PW_No_Such_Provider', 'PW_RecognitionAwardsSelector' };
            Test.startTest();
            for (String className : providers) {
                useProvider(className);
                PW_Exception refused;
                try {
                    service().issueCertificates(reached);
                } catch (PW_Exception error) {
                    refused = error;
                }
                assertRefused('PW_Error_Rec_No_Document_Provider', refused);
            }
            useProvider('PW_RecognitionAwardsDoubles.EmptyProvider');
            Assert.isTrue(
                service().issueCertificates(reached).isEmpty(),
                'A provider that makes nothing gives no links'
            );
            Assert.isTrue(service().issueCertificates(null).isEmpty(), 'Nothing asked, nothing made');
            Test.stopTest();
            Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion], 'No file is saved');
            Assert.isTrue(sender.sent.isEmpty(), 'No email');
        }
    }

    @IsTest
    static void issueCertificatesRefusesMoreThan200() {
        System.runAs(coordinator()) {
            List<Id> reached = idsOf(PW_TestDataFactory.contact().insertMany(201));
            useProvider('PW_RecognitionAwardsDoubles.PdfProvider');
            PW_Exception refused;
            Test.startTest();
            try {
                service().issueCertificates(reached);
            } catch (PW_Exception error) {
                refused = error;
            }
            Test.stopTest();
            assertRefused('PW_Error_Too_Many', refused);
            Assert.areEqual(0, [SELECT COUNT() FROM ContentVersion], 'No file is saved');
        }
    }

    @IsTest
    static void issueCertificatesFor200StaysWithinBudget() {
        System.runAs(coordinator()) {
            List<PW_Volunteer_Milestone__c> reached = reachedThisWeek(200);
            useProvider('PW_RecognitionAwardsDoubles.PdfProvider');
            PW_RecognitionAwardsDoubles.Sender sender = PW_RecognitionAwardsDoubles.installSender();

            Test.startTest();
            List<PW_FileLinkDto> links = service().issueCertificates(idsOf(reached));
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            Test.stopTest();

            Assert.areEqual(200, links.size(), 'A certificate each');
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM PW_Volunteer_Milestone__c WHERE PW_Award_File_Id__c != NULL],
                'Each points to its file'
            );
            Assert.areEqual(200, sender.sent.size(), 'An email each');
            Assert.isTrue(queries <= 3, 'At most 3 queries, was ' + queries);
            Assert.isTrue(statements <= 3, 'At most 3 DML statements, was ' + statements);
            Assert.isTrue(cpu <= 8000, 'At most 8000 ms CPU, was ' + cpu);
        }
    }
}
