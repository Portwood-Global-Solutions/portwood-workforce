/**
 * Tests for PW_InsightsMetricsSystem: the lead summary counts only the lead's own shifts in the
 * window, for a user with no Portwood access, as the portal guest user is.
 */
@IsTest(testFor='ApexClass:PW_InsightsMetricsSystem')
private class PW_InsightsMetricsSystemTest {
    @IsTest
    static void summarizesOnlyTheLeadsShiftsInTheWindow() {
        User guestLike = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Contact lead = PW_TestDataFactory.contact().insertOne();
        Datetime noon = Datetime.newInstance(Date.today(), Time.newInstance(12, 0, 0, 0));
        List<PW_Shift__c> shifts = PW_TestDataFactoryScheduling.shift()
            .insertRows(
                new List<Map<Schema.SObjectField, Object>>{
                    new Map<Schema.SObjectField, Object>{
                        PW_Shift__c.PW_Lead_Contact__c => lead.Id,
                        PW_Shift__c.PW_Start__c => noon,
                        PW_Shift__c.PW_Capacity__c => 4
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Shift__c.PW_Lead_Contact__c => lead.Id,
                        PW_Shift__c.PW_Start__c => noon.addDays(40),
                        PW_Shift__c.PW_Capacity__c => 4
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Shift__c.PW_Lead_Contact__c => lead.Id,
                        PW_Shift__c.PW_Start__c => noon,
                        PW_Shift__c.PW_Status__c => 'Cancelled'
                    },
                    new Map<Schema.SObjectField, Object>{
                        PW_Shift__c.PW_Start__c => noon,
                        PW_Shift__c.PW_Capacity__c => 9
                    }
                }
            );
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (PW_Shift__c shift : shifts) {
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shift.Id,
                    PW_Assignment__c.PW_Status__c => 'Completed',
                    PW_Assignment__c.PW_Hours__c => 2
                }
            );
        }
        rows.add(
            new Map<Schema.SObjectField, Object>{
                PW_Assignment__c.PW_Shift__c => shifts[0].Id,
                PW_Assignment__c.PW_Status__c => 'No Show'
            }
        );
        PW_TestDataFactoryScheduling.assignment().insertRows(rows);
        System.runAs(guestLike) {
            PW_TeamSummaryDto summary = PW_InsightsMetricsSystem.ledTeamSummary(
                lead.Id,
                noon.addDays(-1),
                noon.addDays(1)
            );
            Assert.areEqual(1, summary.shiftsLed, 'One open shift led in the window');
            Assert.isTrue(summary.fillRate == 0.5, 'Two of four places: ' + summary.fillRate);
            Assert.isTrue(summary.hoursThisMonth == 2, 'Only the hours on the led shift in the window');
            Assert.areEqual(1, summary.noShowsThisMonth, 'One no-show');
        }
    }

    @IsTest
    static void aLeadWithNoShiftsGetsZeros() {
        User guestLike = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Contact lead = PW_TestDataFactory.contact().insertOne();
        System.runAs(guestLike) {
            PW_TeamSummaryDto summary = PW_InsightsMetricsSystem.ledTeamSummary(
                lead.Id,
                Datetime.now().addDays(-1),
                Datetime.now()
            );
            Assert.areEqual(0, summary.shiftsLed, 'No shifts');
            Assert.isTrue(summary.fillRate == 0, 'No places, no rate');
            Assert.isTrue(summary.hoursThisMonth == 0, 'No hours');
            Assert.areEqual(0, summary.noShowsThisMonth, 'No no-shows');
        }
    }
}
