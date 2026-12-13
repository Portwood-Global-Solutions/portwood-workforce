/**
 * Tests for PW_TriggerHandler: dispatch, the base no-op behavior, and every bypass path.
 */
@IsTest(testFor='ApexClass:PW_TriggerHandler')
private class PW_TriggerHandlerTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static List<Account> unsavedAccounts(Integer count) {
        List<Account> records = new List<Account>();
        for (Integer i = 0; i < count; i++) {
            records.add(new Account(Name = 'Unsaved ' + i));
        }
        return records;
    }

    @IsTest
    static void dispatchesEveryEventToItsMethod() {
        System.runAs(runner()) {
            List<Account> saved = PW_TestDataFactory.createAccounts(200);
            Map<System.TriggerOperation, Integer> expectedSizes = new Map<System.TriggerOperation, Integer>{
                System.TriggerOperation.BEFORE_INSERT => 200,
                System.TriggerOperation.BEFORE_UPDATE => 200,
                System.TriggerOperation.BEFORE_DELETE => 200,
                System.TriggerOperation.AFTER_INSERT => 200,
                System.TriggerOperation.AFTER_UPDATE => 200,
                System.TriggerOperation.AFTER_DELETE => 200,
                System.TriggerOperation.AFTER_UNDELETE => 200
            };
            for (System.TriggerOperation op : expectedSizes.keySet()) {
                RecordingHandler handler = new RecordingHandler();
                PW_TriggerHandler base = handler;
                base.withContext(op, saved, saved).run();
                Assert.areEqual(op, handler.calledWith, 'The handler method for ' + op + ' ran');
                Assert.areEqual(
                    expectedSizes.get(op),
                    handler.recordCount,
                    'The handler saw all 200 records for ' + op
                );
                Assert.isTrue(base.unhandled.isEmpty(), 'An overridden method never reaches the base');
            }
        }
    }

    @IsTest
    static void baseMethodsRecordUnhandledEvents() {
        System.runAs(runner()) {
            List<Account> saved = PW_TestDataFactory.createAccounts(2);
            for (System.TriggerOperation op : System.TriggerOperation.values()) {
                PW_TriggerHandler handler = new PW_TriggerHandler();
                handler.withContext(op, saved, saved).run();
                Assert.areEqual(new List<System.TriggerOperation>{ op }, handler.unhandled, 'The base records ' + op);
            }
        }
    }

    @IsTest
    static void transactionBypassSkipsAndClears() {
        System.runAs(runner()) {
            PW_TriggerHandler.bypass(' Account ');
            RecordingHandler skipped = new RecordingHandler();
            ((PW_TriggerHandler) skipped)
                .withContext(System.TriggerOperation.BEFORE_INSERT, unsavedAccounts(3), null)
                .run();
            Assert.isNull(skipped.calledWith, 'A bypassed object runs no handler');
            Assert.isTrue(PW_TriggerHandler.isBypassed(Account.SObjectType), 'Account reads as bypassed');

            PW_TriggerHandler.clearBypass('ACCOUNT');
            RecordingHandler ran = new RecordingHandler();
            ((PW_TriggerHandler) ran)
                .withContext(System.TriggerOperation.BEFORE_INSERT, unsavedAccounts(3), null)
                .run();
            Assert.areEqual(
                System.TriggerOperation.BEFORE_INSERT,
                ran.calledWith,
                'Clearing the bypass runs the handler again'
            );
            PW_TriggerHandler.bypass(null);
            PW_TriggerHandler.clearBypass('');
            Assert.isFalse(PW_TriggerHandler.isBypassed(null), 'A null type is never bypassed');
        }
    }

    @IsTest
    static void settingBypassAllSkipsEveryObject() {
        System.runAs(runner()) {
            PW_TestDataFactory.createTriggerSetting(
                new Map<Schema.SObjectField, Object>{ PW_Trigger_Setting__c.PW_Skip_All__c => true }
            );
            RecordingHandler handler = new RecordingHandler();
            ((PW_TriggerHandler) handler)
                .withContext(System.TriggerOperation.BEFORE_INSERT, unsavedAccounts(200), null)
                .run();
            Assert.isNull(handler.calledWith, 'Bypass All skips the handler');
            Assert.isTrue(PW_TriggerHandler.isBypassed(Contact.SObjectType), 'Bypass All covers every object');
        }
    }

    @IsTest
    static void settingBypassedObjectsSkipsOnlyListedObjects() {
        System.runAs(runner()) {
            PW_TestDataFactory.createTriggerSetting(
                new Map<Schema.SObjectField, Object>{
                    PW_Trigger_Setting__c.PW_Skipped_Objects__c => 'Contact, account ,,PW_Shift__c'
                }
            );
            Assert.isTrue(
                PW_TriggerHandler.isBypassed(Account.SObjectType),
                'A listed object is bypassed whatever its case'
            );
            Assert.isTrue(PW_TriggerHandler.isBypassed(Contact.SObjectType), 'Contact is listed');
            Assert.isFalse(PW_TriggerHandler.isBypassed(Opportunity.SObjectType), 'An unlisted object runs');
        }
    }

    @IsTest
    static void noSettingMeansNoBypass() {
        System.runAs(runner()) {
            Assert.isFalse(PW_TriggerHandler.isBypassed(Account.SObjectType), 'With no setting nothing is bypassed');
        }
    }

    @IsTest
    static void runOutsideATriggerFails() {
        System.runAs(runner()) {
            try {
                new PW_TriggerHandler().run();
                Assert.fail('run() outside a trigger must throw');
            } catch (PW_Exception error) {
                Assert.isTrue(error.getMessage().contains('outside a trigger'), 'The message says why');
            }
        }
    }

    @IsTest
    static void emptyContextDoesNothing() {
        System.runAs(runner()) {
            RecordingHandler handler = new RecordingHandler();
            ((PW_TriggerHandler) handler).withContext(System.TriggerOperation.AFTER_INSERT, null, null).run();
            Assert.areEqual(0, handler.recordCount, 'No records reach the handler');
        }
    }

    /**
     * A handler that records which method ran and how many records it saw.
     */
    private class RecordingHandler extends PW_TriggerHandler {
        private System.TriggerOperation calledWith;
        private Integer recordCount = 0;

        private void record(System.TriggerOperation op, Integer count) {
            calledWith = op;
            recordCount = count;
        }

        protected override void beforeInsert(List<SObject> records) {
            record(System.TriggerOperation.BEFORE_INSERT, records.size());
        }

        protected override void beforeUpdate(List<SObject> records, Map<Id, SObject> oldMap) {
            record(System.TriggerOperation.BEFORE_UPDATE, oldMap.size());
        }

        protected override void beforeDelete(Map<Id, SObject> oldMap) {
            record(System.TriggerOperation.BEFORE_DELETE, oldMap.size());
        }

        protected override void afterInsert(List<SObject> records) {
            record(System.TriggerOperation.AFTER_INSERT, records.size());
        }

        protected override void afterUpdate(List<SObject> records, Map<Id, SObject> oldMap) {
            record(System.TriggerOperation.AFTER_UPDATE, records.size());
        }

        protected override void afterDelete(Map<Id, SObject> oldMap) {
            record(System.TriggerOperation.AFTER_DELETE, oldMap.size());
        }

        protected override void afterUndelete(List<SObject> records) {
            record(System.TriggerOperation.AFTER_UNDELETE, records.size());
        }
    }
}
