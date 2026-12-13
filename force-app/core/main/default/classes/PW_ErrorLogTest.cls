/**
 * Tests for PW_ErrorLog, the PW_Error_Log_Event__e subscriber trigger, its handler, and
 * PW_ErrorLogSystem.
 */
@IsTest(
    testFor='ApexClass:PW_ErrorLog, ApexClass:PW_ErrorLogSystem, ApexClass:PW_ErrorLogEventTriggerHandler, ApexTrigger:PW_ErrorLogEventTrigger'
)
private class PW_ErrorLogTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static List<PW_Error_Log__c> logs() {
        return [
            SELECT PW_Source__c, PW_Message__c, PW_Stack__c, PW_Context_Id__c, PW_Severity__c, PW_Occurred_At__c
            FROM PW_Error_Log__c
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Id
            LIMIT 1000
        ];
    }

    @IsTest
    static void logsAnExceptionAsARecord() {
        System.runAs(runner()) {
            Test.startTest();
            try {
                throw PW_Exception.notAuthorized('No session');
            } catch (PW_Exception error) {
                PW_ErrorLog.log('PW_ErrorLogTest.logsAnException', error, 'REQ-1');
            }
            Test.stopTest();
            List<PW_Error_Log__c> written = logs();
            Assert.areEqual(1, written.size(), 'One log record is written');
            Assert.areEqual('PW_ErrorLogTest.logsAnException', written[0].PW_Source__c, 'Source is kept');
            Assert.areEqual('No session', written[0].PW_Message__c, 'Message is kept');
            Assert.areEqual('REQ-1', written[0].PW_Context_Id__c, 'Context is kept');
            Assert.areEqual(PW_ErrorLog.SEVERITY_ERROR, written[0].PW_Severity__c, 'Exceptions log as errors');
            Assert.isTrue(written[0].PW_Stack__c.contains('NotAuthorizedException'), 'The stack names the type');
            Assert.isNotNull(written[0].PW_Occurred_At__c, 'The time is set');
        }
    }

    @IsTest
    static void logsTwoHundredEntriesInOnePublish() {
        System.runAs(runner()) {
            List<PW_ErrorLog.Entry> entries = new List<PW_ErrorLog.Entry>();
            for (Integer i = 0; i < 200; i++) {
                entries.add(
                    new PW_ErrorLog.Entry('Bulk', 'Entry ' + i, PW_ErrorLog.SEVERITY_WARNING).withContext('C' + i)
                );
            }
            Test.startTest();
            PW_ErrorLog.log(entries);
            Assert.areEqual(1, Limits.getPublishImmediateDML(), 'Two hundred entries publish with one call');
            Test.stopTest();
            List<PW_Error_Log__c> written = logs();
            Assert.areEqual(200, written.size(), 'Every entry becomes a record');
            Assert.areEqual(PW_ErrorLog.SEVERITY_WARNING, written[0].PW_Severity__c, 'Severity is kept');
        }
    }

    @IsTest
    static void unknownSeverityLogsAsErrorAndNullsAreSafe() {
        System.runAs(runner()) {
            Test.startTest();
            PW_ErrorLog.log('Source', 'Message', 'LOUD');
            PW_ErrorLog.log('Source', (String) null, PW_ErrorLog.SEVERITY_INFO);
            PW_ErrorLog.log('Source', (Exception) null);
            PW_ErrorLog.log((List<PW_ErrorLog.Entry>) null);
            PW_ErrorLog.log(new List<PW_ErrorLog.Entry>());
            Test.stopTest();
            Map<String, Integer> bySeverity = new Map<String, Integer>();
            for (PW_Error_Log__c log : logs()) {
                Integer count = bySeverity.containsKey(log.PW_Severity__c) ? bySeverity.get(log.PW_Severity__c) : 0;
                bySeverity.put(log.PW_Severity__c, count + 1);
            }
            Assert.areEqual(
                2,
                bySeverity.get(PW_ErrorLog.SEVERITY_ERROR),
                'Unknown severity and null exception log as errors'
            );
            Assert.areEqual(1, bySeverity.get(PW_ErrorLog.SEVERITY_INFO), 'Info stays info');
        }
    }

    @IsTest
    static void masksLongRandomValuesAndKeepsNames() {
        System.runAs(runner()) {
            String linkValue = PW_Digest.randomUrlValue();
            String digest = PW_Digest.sha256Hex('x');
            String cleaned = PW_ErrorLog.clean(
                'link ' + linkValue + ' digest ' + digest + ' in PW_ErrorLogEventTriggerHandler',
                255
            );
            Assert.isFalse(cleaned.contains(linkValue), 'A link value is masked');
            Assert.isFalse(cleaned.contains(digest), 'A digest is masked');
            Assert.isTrue(cleaned.contains('PW_ErrorLogEventTriggerHandler'), 'Class names are kept');
            Assert.isTrue(cleaned.contains('[masked]'), 'The mask marks what was removed');
            Assert.areEqual(10, PW_ErrorLog.clean('a'.repeat(50) + ' tail', 10).length(), 'Text is cut to the maximum');
            Assert.isNull(PW_ErrorLog.clean('  ', 10), 'Blank text becomes null');
        }
    }

    @IsTest
    static void bypassedSubscriberWritesNothing() {
        System.runAs(runner()) {
            PW_TestDataFactory.createTriggerSetting(
                new Map<Schema.SObjectField, Object>{ PW_Trigger_Setting__c.PW_Skip_All__c => true }
            );
            Test.startTest();
            PW_ErrorLog.log('Source', 'Message', PW_ErrorLog.SEVERITY_ERROR);
            Test.stopTest();
            Assert.areEqual(0, logs().size(), 'Bypass All stops the subscriber, as for any handler');
        }
    }

    @IsTest
    static void systemWriterHandlesEmptyInput() {
        System.runAs(runner()) {
            Assert.areEqual(0, PW_ErrorLogSystem.write(null), 'Null writes nothing');
            Assert.areEqual(0, PW_ErrorLogSystem.write(new List<PW_Error_Log_Event__e>()), 'Empty writes nothing');
            Integer saved = PW_ErrorLogSystem.write(
                new List<PW_Error_Log_Event__e>{
                    new PW_Error_Log_Event__e(PW_Source__c = 'Direct', PW_Severity__c = 'ERROR')
                }
            );
            Assert.areEqual(1, saved, 'A direct write saves one record');
        }
    }

    @IsTest
    static void eventsThePlatformRefusesAreWrittenDirectly() {
        System.runAs(runner()) {
            List<PW_Error_Log_Event__e> events = new List<PW_Error_Log_Event__e>();
            for (Integer i = 0; i < 200; i++) {
                events.add(
                    new PW_Error_Log_Event__e(
                        PW_Source__c = 'Refused',
                        PW_Message__c = 'Entry ' + i,
                        PW_Severity__c = 'ERROR'
                    )
                );
            }
            events.add(new PW_Error_Log_Event__e(PW_Source__c = 'x'.repeat(300), PW_Severity__c = 'ERROR'));
            Test.startTest();
            Integer lost = PW_ErrorLogSystem.writeRefused(events);
            Test.stopTest();
            Assert.areEqual(200, logs().size(), 'Every event that fits becomes a record without a publish');
            Assert.areEqual(1, lost, 'The one that cannot be saved is counted, not thrown');
            Assert.areEqual(0, PW_ErrorLog.droppedCount(), 'Nothing logged through PW_ErrorLog was lost');
        }
    }

    @IsTest
    static void anErrorLoggedByAUserWithNoPortwoodAccessIsKept() {
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            Test.startTest();
            PW_ErrorLog.log('PW_ErrorLogTest', 'outsider error', PW_ErrorLog.SEVERITY_ERROR);
            Test.stopTest();
        }
        Test.getEventBus().deliver();
        System.runAs(runner()) {
            Assert.areEqual(1, logs().size(), 'Published or written directly, the error is kept once');
            Assert.areEqual(0, PW_ErrorLog.droppedCount(), 'Nothing was dropped');
        }
    }
}
