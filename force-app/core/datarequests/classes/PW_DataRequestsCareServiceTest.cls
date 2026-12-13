/**
 * Tests for PW_DataRequestsCareService (DRQ-002): the retention purge keeps to the settings, and the
 * merge follow-up re-points records and rebuilds hours, with the 200-record bulk cases.
 */
@IsTest(testFor='ApexClass:PW_DataRequestsCareService, ApexClass:PW_DataRequestsCareSelector')
private class PW_DataRequestsCareServiceTest {
    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_IDataRequestsCareService service() {
        return PW_DataRequestsServices.care();
    }

    private static void useDefaultSettings() {
        PW_DataRequestsCareService.settingsOverride = new PW_Settings__mdt(
            PW_Message_Retention_Days__c = 730,
            PW_Declined_Retention_Days__c = 365,
            PW_Registration_Retention_Days__c = 730,
            PW_Error_Log_Retention_Days__c = 30
        );
    }

    private static List<Map<Schema.SObjectField, Object>> rows(Schema.SObjectField field, Object value, Integer count) {
        List<Map<Schema.SObjectField, Object>> result = new List<Map<Schema.SObjectField, Object>>();
        for (Integer index = 0; index < count; index++) {
            result.add(new Map<Schema.SObjectField, Object>{ field => value });
        }
        return result;
    }

    private static void declinedApplications(Integer daysAgo, Integer count) {
        PW_TestDataFactoryIntake.application()
            .withStatus('Declined')
            .put('PW_Reviewed_On__c', Datetime.now().addDays(-daysAgo))
            .insertMany(count);
    }

    private static void eventWithRegistrations(Integer endedDaysAgo, Integer count) {
        Datetime ended = Datetime.now().addDays(-endedDaysAgo);
        PW_Event__c event = PW_TestDataFactoryEvents.event()
            .put('PW_Start__c', ended.addHours(-2))
            .put('PW_End__c', ended)
            .insertOne();
        PW_TestDataFactoryEvents.registration().withEvent(event.Id).insertMany(count);
    }

    @IsTest
    static void thePurgeRemovesOnlyWhatTheSettingsSay() {
        System.runAs(admin()) {
            useDefaultSettings();
            declinedApplications(400, 3);
            declinedApplications(100, 2);
            PW_TestDataFactoryIntake.application().put('PW_Reviewed_On__c', Datetime.now().addDays(-5000)).insertOne();
            PW_TestDataFactoryEngagement.message().put('PW_Sent_At__c', Datetime.now().addDays(-800)).insertMany(4);
            PW_TestDataFactoryEngagement.message().put('PW_Sent_At__c', Datetime.now().addDays(-30)).insertMany(5);
            eventWithRegistrations(4 * 365, 2);
            eventWithRegistrations(30, 3);
            PW_TestDataFactoryPlatform.errorLog().put('PW_Occurred_At__c', Datetime.now().addDays(-45)).insertMany(6);
            PW_TestDataFactoryPlatform.errorLog().put('PW_Occurred_At__c', Datetime.now().addDays(-1)).insertMany(2);

            Test.startTest();
            PW_RetentionRunResultDto result = service().runRetentionPurge(Date.today());
            Test.stopTest();

            Assert.areEqual(3, result.applicationsPurged, 'Three old declined applications');
            Assert.areEqual(4, result.messagesPurged, 'Four old messages');
            Assert.areEqual(2, result.registrationsPurged, 'Two old registrations');
            Assert.areEqual(6, result.errorLogsPurged, 'Six old error logs');
            Assert.areEqual(3, [SELECT COUNT() FROM PW_Application__c WITH SYSTEM_MODE], 'Recent and undeclined stay');
            Assert.areEqual(5, [SELECT COUNT() FROM PW_Message__c WITH SYSTEM_MODE], 'Recent messages stay');
            Assert.areEqual(3, [SELECT COUNT() FROM PW_Registration__c WITH SYSTEM_MODE], 'Recent registrations stay');
            Assert.areEqual(2, [SELECT COUNT() FROM PW_Error_Log__c WITH SYSTEM_MODE], 'Recent error logs stay');
        }
    }

    @IsTest
    static void blankSettingsFallBackToTheDefaults() {
        System.runAs(admin()) {
            PW_DataRequestsCareService.settingsOverride = new PW_Settings__mdt();
            PW_TestDataFactoryPlatform.errorLog().put('PW_Occurred_At__c', Datetime.now().addDays(-31)).insertMany(2);
            PW_TestDataFactoryEngagement.message().put('PW_Sent_At__c', Datetime.now().addDays(-700)).insertOne();
            PW_RetentionRunResultDto result = service().runRetentionPurge(null);
            Assert.areEqual(2, result.errorLogsPurged, 'Error logs are kept 30 days');
            Assert.areEqual(0, result.messagesPurged, 'Messages are kept 730 days');
        }
    }

    @IsTest
    static void thePurgeHandles200MessagesInsideItsBudget() {
        System.runAs(admin()) {
            useDefaultSettings();
            PW_TestDataFactoryEngagement.message().put('PW_Sent_At__c', Datetime.now().addDays(-800)).insertMany(200);
            Test.startTest();
            PW_RetentionRunResultDto result = service().runRetentionPurge(Date.today());
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(200, result.messagesPurged, 'All 200 are purged');
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Message__c WITH SYSTEM_MODE], 'None left');
            Assert.isTrue(queries <= 5, 'At most 5 queries, used ' + queries);
            Assert.isTrue(statements <= 4, 'At most 4 DML statements, used ' + statements);
        }
    }

    @IsTest
    static void aMergeFollowUpRepointsRecordsAndRebuildsHours() {
        System.runAs(admin()) {
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            Contact ana = people[0];
            Contact duplicate = people[1];
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().insertOne();
            PW_TestDataFactoryScheduling.timeEntry()
                .withContact(ana.Id)
                .withStatus('Approved')
                .withHours(5)
                .insertMany(2);
            PW_TestDataFactoryScheduling.timeEntry()
                .withContact(duplicate.Id)
                .withStatus('Approved')
                .withHours(5)
                .insertOne();
            PW_TestDataFactoryScheduling.timeEntry().withContact(duplicate.Id).withHours(9).insertOne();
            PW_TestDataFactoryScheduling.assignment()
                .withShift(shift.Id)
                .withContact(ana.Id)
                .withStatus('Completed')
                .insertMany(2);
            PW_TestDataFactoryScheduling.assignment()
                .withShift(shift.Id)
                .withContact(duplicate.Id)
                .withStatus('Completed')
                .insertOne();
            PW_TestDataFactoryEvents.registration().withRegistrant(duplicate.Id).insertOne();
            PW_TestDataFactoryIntake.application().withContact(duplicate.Id).insertOne();
            PW_MergeFollowUpDto followUp = new PW_MergeFollowUpDto();
            followUp.survivorId = ana.Id;
            followUp.mergedIds = new List<Id>{ duplicate.Id };

            Test.startTest();
            Integer followed = service().followUpMerges(new List<PW_MergeFollowUpDto>{ followUp });
            Test.stopTest();

            Assert.areEqual(1, followed, 'One merge');
            Set<Id> duplicateOnly = new Set<Id>{ duplicate.Id };
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Time_Entry__c WHERE PW_Contact__c IN :duplicateOnly WITH SYSTEM_MODE],
                'Time entries moved'
            );
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Assignment__c WHERE PW_Contact__c IN :duplicateOnly WITH SYSTEM_MODE],
                'Assignments moved'
            );
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Registration__c WHERE PW_Registrant__c IN :duplicateOnly WITH SYSTEM_MODE],
                'Registrations moved'
            );
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM PW_Application__c WHERE PW_Contact__c IN :duplicateOnly WITH SYSTEM_MODE],
                'Applications moved'
            );
            Contact survivor = [
                SELECT PW_Lifetime_Hours__c, PW_Shifts_Completed__c
                FROM Contact
                WHERE Id = :ana.Id
                WITH SYSTEM_MODE
            ];
            Assert.areEqual(15, survivor.PW_Lifetime_Hours__c, 'Approved hours only');
            Assert.areEqual(3, survivor.PW_Shifts_Completed__c, 'All three completed shifts');
        }
    }

    @IsTest
    static void twoHundredMergesStayInsideTheBudget() {
        System.runAs(admin()) {
            List<Contact> people = PW_TestDataFactory.createContacts(400);
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().insertOne();
            List<PW_MergeFollowUpDto> merges = new List<PW_MergeFollowUpDto>();
            List<Map<Schema.SObjectField, Object>> entries = new List<Map<Schema.SObjectField, Object>>();
            List<Map<Schema.SObjectField, Object>> bookings = new List<Map<Schema.SObjectField, Object>>();
            for (Integer index = 0; index < 200; index++) {
                Id loser = people[200 + index].Id;
                PW_MergeFollowUpDto followUp = new PW_MergeFollowUpDto();
                followUp.survivorId = people[index].Id;
                followUp.mergedIds = new List<Id>{ loser };
                merges.add(followUp);
                entries.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Time_Entry__c.PW_Contact__c => loser,
                        PW_Time_Entry__c.PW_Hours__c => 2,
                        PW_Time_Entry__c.PW_Status__c => 'Approved'
                    }
                );
                bookings.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Assignment__c.PW_Contact__c => loser,
                        PW_Assignment__c.PW_Shift__c => shift.Id
                    }
                );
            }
            PW_TestDataFactoryScheduling.timeEntry().insertRows(entries);
            PW_TestDataFactoryScheduling.assignment().insertRows(bookings);

            Test.startTest();
            Integer followed = service().followUpMerges(merges);
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(200, followed, 'All 200');
            Assert.isTrue(queries <= 6, 'At most 6 queries, used ' + queries);
            Assert.isTrue(statements <= 5, 'At most 5 DML statements, used ' + statements);
            Assert.areEqual(
                200,
                [SELECT COUNT() FROM Contact WHERE PW_Lifetime_Hours__c = 2 WITH SYSTEM_MODE],
                'Each survivor gained 2 hours'
            );
            Assert.areEqual(
                200,
                [
                    SELECT COUNT()
                    FROM PW_Assignment__c
                    WHERE
                        PW_Contact__c IN :new Map<Id, Contact>(people).keySet()
                        AND PW_Contact__r.PW_Lifetime_Hours__c = 2
                    WITH SYSTEM_MODE
                ],
                'Each assignment moved to its survivor'
            );
        }
    }

    @IsTest
    static void moreThan200MergesOrABadSurvivorAreRefused() {
        System.runAs(admin()) {
            Contact loser = PW_TestDataFactory.contact().insertOne();
            PW_TestDataFactoryScheduling.timeEntry().withContact(loser.Id).insertOne();
            List<PW_MergeFollowUpDto> tooMany = new List<PW_MergeFollowUpDto>();
            for (Integer index = 0; index < 201; index++) {
                tooMany.add(new PW_MergeFollowUpDto());
            }
            PW_MergeFollowUpDto noSurvivor = new PW_MergeFollowUpDto();
            noSurvivor.mergedIds = new List<Id>{ loser.Id };
            Map<String, List<PW_MergeFollowUpDto>> refusals = new Map<String, List<PW_MergeFollowUpDto>>{
                'PW_Error_Too_Many' => tooMany,
                'PW_Error_Validation' => new List<PW_MergeFollowUpDto>{ noSurvivor }
            };
            for (String labelKey : refusals.keySet()) {
                try {
                    service().followUpMerges(refusals.get(labelKey));
                    Assert.fail('Refused with ' + labelKey);
                } catch (PW_Exception error) {
                    Assert.areEqual(labelKey, error.getLabelKey(), 'Refused with the right message');
                }
            }
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Time_Entry__c WHERE PW_Contact__c = :loser.Id WITH SYSTEM_MODE],
                'Nothing is moved'
            );
        }
    }

    @IsTest
    static void aFailedSaveUndoesTheWholeFollowUp() {
        System.runAs(admin()) {
            Contact loser = PW_TestDataFactory.contact().insertOne();
            PW_TestDataFactoryScheduling.timeEntry().withContact(loser.Id).insertOne();
            PW_MergeFollowUpDto followUp = new PW_MergeFollowUpDto();
            followUp.survivorId = PW_RestTestSupport.ids(1)[0];
            followUp.mergedIds = new List<Id>{ loser.Id };
            try {
                service().followUpMerges(new List<PW_MergeFollowUpDto>{ followUp });
                Assert.fail('A survivor that does not exist is refused');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'Refused as a validation error');
            }
            Assert.areEqual(
                1,
                [SELECT COUNT() FROM PW_Time_Entry__c WHERE PW_Contact__c = :loser.Id WITH SYSTEM_MODE],
                'Nothing is moved'
            );
        }
    }
}
