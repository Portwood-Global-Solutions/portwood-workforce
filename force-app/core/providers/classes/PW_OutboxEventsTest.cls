/**
 * Tests for PW_OutboxEvents: an event row is saved with its Kind, Record ID, and details, and
 * nothing a provider could use, by a person with no object access; 200 rows take one DML
 * statement; a row with another Kind or no record is refused; and no Portwood permission set, and
 * not the site guest, has Create on PW_Application_Submitted__e.
 *
 * Change Data Capture is not enabled in these tests, so the outbox's change-event trigger does not
 * publish the rows saved here.
 */
@IsTest(testFor='ApexClass:PW_OutboxEvents')
private class PW_OutboxEventsTest {
    private static User nobody() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static Map<String, Object> details(Id personId, Id formId) {
        return new Map<String, Object>{ PW_OutboxEvents.PERSON_ID => personId, PW_OutboxEvents.FORM_ID => formId };
    }

    @IsTest
    static void queueSavesTheKindTheRecordAndTheDetailsOnly() {
        List<Contact> people = PW_TestDataFactory.createContacts(2);
        Id rowId;
        System.runAs(nobody()) {
            rowId = PW_OutboxEvents.queue(
                PW_OutboxEvents.APPLICATION_SUBMITTED,
                people[0].Id,
                details(people[1].Id, people[0].Id)
            );
        }
        PW_Provider_Outbox__c row = [
            SELECT
                PW_Kind__c,
                PW_Record_Id__c,
                PW_Payload_Json__c,
                PW_Slot__c,
                PW_Adapter_Name__c,
                PW_Correlation_Id__c,
                PW_Sent_On__c
            FROM PW_Provider_Outbox__c
            WHERE Id = :rowId
            WITH SYSTEM_MODE
        ];
        Assert.areEqual('Application Submitted', row.PW_Kind__c, 'Kind');
        Assert.areEqual(String.valueOf(people[0].Id), row.PW_Record_Id__c, 'Record ID');
        Map<String, Object> saved = (Map<String, Object>) JSON.deserializeUntyped(row.PW_Payload_Json__c);
        Assert.areEqual(String.valueOf(people[1].Id), saved.get('personId'), 'Person ID in the details');
        Assert.areEqual(String.valueOf(people[0].Id), saved.get('formId'), 'Form ID in the details');
        Assert.isNull(row.PW_Slot__c, 'No slot');
        Assert.isNull(row.PW_Adapter_Name__c, 'No adapter');
        Assert.isNull(row.PW_Correlation_Id__c, 'No Correlation ID, so no signature');
        Assert.isNull(row.PW_Sent_On__c, 'Not sent yet');
    }

    @IsTest
    static void twoHundredRowsTakeOneStatement() {
        Map<Id, Map<String, Object>> byRecord = new Map<Id, Map<String, Object>>();
        for (Contact person : PW_TestDataFactory.createContacts(200)) {
            byRecord.put(person.Id, details(person.Id, null));
        }
        Integer statements;
        System.runAs(nobody()) {
            Test.startTest();
            PW_OutboxEvents.queueAll(PW_OutboxEvents.APPLICATION_SUBMITTED, byRecord);
            statements = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(1, statements, 'One DML statement');
        Assert.areEqual(
            200,
            [SELECT COUNT() FROM PW_Provider_Outbox__c WHERE PW_Kind__c = 'Application Submitted' WITH SYSTEM_MODE],
            'All saved'
        );
        Assert.areEqual(0, PW_OutboxEvents.queueAll(PW_OutboxEvents.APPLICATION_SUBMITTED, null).size(), 'None given');
    }

    @IsTest
    static void anotherKindOrNoRecordIsRefused() {
        Id personId = PW_TestDataFactory.createContacts(1)[0].Id;
        List<String> refusals = new List<String>();
        System.runAs(nobody()) {
            for (
                List<Object> call : new List<List<Object>>{
                    new List<Object>{ 'Provider Request', personId },
                    new List<Object>{ null, personId },
                    new List<Object>{ PW_OutboxEvents.APPLICATION_SUBMITTED, null }
                }
            ) {
                try {
                    PW_OutboxEvents.queue((String) call[0], (Id) call[1], null);
                } catch (PW_Exception error) {
                    refusals.add(error.getLabelKey());
                }
            }
        }
        Assert.areEqual(
            new List<String>{ 'PW_Error_Validation', 'PW_Error_Validation', 'PW_Error_Validation' },
            refusals,
            'Each refused'
        );
        Assert.areEqual(0, [SELECT COUNT() FROM PW_Provider_Outbox__c WITH SYSTEM_MODE], 'Nothing saved');
    }

    @IsTest
    static void noPortwoodPermissionSetAndNotTheGuestHasCreateOnTheEvent() {
        Integer creators;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            creators = [
                SELECT COUNT()
                FROM ObjectPermissions
                WHERE
                    SobjectType = 'PW_Application_Submitted__e'
                    AND PermissionsCreate = TRUE
                    AND (Parent.Name LIKE 'PW%'
                    OR Parent.Profile.UserType = 'Guest')
                WITH SYSTEM_MODE
            ];
        }
        Assert.areEqual(0, creators, 'Only the Automated Process user publishes it');
    }
}
