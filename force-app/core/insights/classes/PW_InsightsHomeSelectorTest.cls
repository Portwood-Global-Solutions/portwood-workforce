/**
 * Tests for PW_InsightsHomeSelector: short shifts in a window, waivers expiring, and open
 * incidents, counted in user mode.
 */
@IsTest(testFor='ApexClass:PW_InsightsHomeSelector')
private class PW_InsightsHomeSelectorTest {
    @IsTest
    static void countsOnlyWhatIsWaiting() {
        User casey = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
        Datetime tomorrow = Datetime.now().addDays(1);
        PW_TestDataFactoryScheduling.shift()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Shift__c.PW_Start__c => tomorrow,
                        PW_Shift__c.PW_End__c => tomorrow.addHours(2)
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Shift__c.PW_Start__c => tomorrow.addDays(9),
                        PW_Shift__c.PW_End__c => tomorrow.addDays(9).addHours(2)
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Shift__c.PW_Start__c => tomorrow,
                        PW_Shift__c.PW_End__c => tomorrow.addHours(2),
                        PW_Shift__c.PW_Status__c => 'Cancelled'
                    }
                }
            );
        PW_TestDataFactoryOperations.incident()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{ PW_Incident__c.PW_Status__c => 'Open' },
                    new Map<Schema.SObjectField, Object>{ PW_Incident__c.PW_Status__c => 'Investigating' },
                    new Map<Schema.SObjectField, Object>{ PW_Incident__c.PW_Status__c => 'Closed' }
                }
            );
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Waiver_Acceptance__c.PW_Status__c => 'Valid',
                        PW_Waiver_Acceptance__c.PW_Expires_On__c => Date.today().addDays(10)
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Waiver_Acceptance__c.PW_Status__c => 'Valid',
                        PW_Waiver_Acceptance__c.PW_Expires_On__c => Date.today().addDays(90)
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Waiver_Acceptance__c.PW_Status__c => 'Revoked',
                        PW_Waiver_Acceptance__c.PW_Expires_On__c => Date.today().addDays(10)
                    }
                }
            );
        System.runAs(casey) {
            PW_InsightsHomeSelector selector = new PW_InsightsHomeSelector();
            Assert.areEqual(
                1,
                selector.countShiftsShort(Datetime.now(), Datetime.now().addDays(3)),
                'Open, soon, short'
            );
            Assert.areEqual(0, selector.countIncidentsOpen(), 'Incidents are never shared (A23): none she reported');
            Assert.areEqual(
                1,
                selector.countWaiversExpiring(Date.today(), Date.today().addDays(30)),
                'Valid, expiring soon'
            );
        }
        User sam = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Safety_Officer' }
        );
        System.runAs(sam) {
            Assert.areEqual(
                2,
                new PW_InsightsHomeSelector().countIncidentsOpen(),
                'The safety officer sees open and investigating'
            );
        }
    }
}
