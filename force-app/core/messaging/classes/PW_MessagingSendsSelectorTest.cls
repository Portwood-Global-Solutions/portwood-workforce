/**
 * Tests for PW_MessagingSendsSelector.
 */
@IsTest(testFor='ApexClass:PW_MessagingSendsSelector')
private class PW_MessagingSendsSelectorTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void findsOnlyHeldTemplatedEmail() {
        System.runAs(runner()) {
            Contact ava = PW_TestDataFactory.createContacts(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        Contact.PW_Quiet_Start_Hour__c => 22,
                        Contact.PW_Quiet_End_Hour__c => 7
                    }
                }
            )[0];
            List<PW_Message__c> messages = PW_TestDataFactoryEngagement.message()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Message__c.PW_Contact__c => ava.Id,
                            PW_Message__c.PW_Template_Name__c => 'PW_Shift_Confirmation'
                        },
                        new Map<SObjectField, Object>{
                            PW_Message__c.PW_Contact__c => ava.Id,
                            PW_Message__c.PW_Template_Name__c => 'PW_Shift_Confirmation',
                            PW_Message__c.PW_Status__c => 'Sent'
                        },
                        new Map<SObjectField, Object>{
                            PW_Message__c.PW_Contact__c => ava.Id,
                            PW_Message__c.PW_Template_Name__c => null
                        }
                    }
                );
            PW_MessagingSendsSelector selector = new PW_MessagingSendsSelector();
            Test.startTest();
            List<PW_Message__c> held = selector.selectHeld(Datetime.now(), Datetime.now().addMinutes(1), 200);
            List<PW_Message__c> tooNew = selector.selectHeld(Datetime.now(), Datetime.now().addHours(-1), 200);
            Map<Id, Contact> quiet = selector.selectQuietHours(new Set<Id>{ ava.Id });
            Test.stopTest();
            Assert.areEqual(1, held.size(), 'Only the Queued templated Message is held');
            Assert.areEqual(messages[0].Id, held[0].Id, 'The held Message is the Queued confirmation');
            Assert.areEqual(0, tooNew.size(), 'Messages saved after the cut-off are left alone');
            Assert.areEqual(22, quiet.get(ava.Id).PW_Quiet_Start_Hour__c, 'Quiet hours are read');
            Assert.areEqual(0, selector.selectQuietHours(new Set<Id>()).size(), 'No Contacts, no rows');
        }
    }
}
