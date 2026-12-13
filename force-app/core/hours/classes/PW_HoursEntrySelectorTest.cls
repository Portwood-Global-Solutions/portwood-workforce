/**
 * Tests the queries of the staff side of the Entry part of the Hours service. Every record comes
 * from PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_HoursEntrySelector')
private class PW_HoursEntrySelectorTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
    }

    @IsTest
    static void selectWithHoursNearKeepsToTheDaysAndLeavesOutRejectedHours() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.contact().put('LastName', 'Ruiz').insertOne();
            Date day = Date.today().addDays(-2);
            PW_TestDataFactoryScheduling.timeEntry()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Time_Entry__c.PW_Contact__c => ana.Id,
                            PW_Time_Entry__c.PW_Date__c => day
                        },
                        new Map<SObjectField, Object>{
                            PW_Time_Entry__c.PW_Contact__c => ana.Id,
                            PW_Time_Entry__c.PW_Date__c => day,
                            PW_Time_Entry__c.PW_Status__c => 'Rejected'
                        },
                        new Map<SObjectField, Object>{
                            PW_Time_Entry__c.PW_Contact__c => ana.Id,
                            PW_Time_Entry__c.PW_Date__c => day.addDays(-20)
                        }
                    }
                );
            PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
                .withStart(Datetime.newInstance(day, Time.newInstance(9, 0, 0, 0)))
                .withEnd(Datetime.newInstance(day, Time.newInstance(12, 0, 0, 0)))
                .insertOne();
            PW_TestDataFactoryScheduling.assignment()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Assignment__c.PW_Shift__c => shift.Id,
                            PW_Assignment__c.PW_Contact__c => ana.Id,
                            PW_Assignment__c.PW_Status__c => 'Completed',
                            PW_Assignment__c.PW_Hours__c => 3
                        }
                    }
                );

            List<Contact> found = new PW_HoursEntrySelector().selectWithHoursNear(new Set<Id>{ ana.Id }, day, day);

            Assert.areEqual(1, found.size(), 'Ana is read');
            Assert.areEqual(1, found[0].PW_Time_Entries__r.size(), 'Only the entry on the day that is not rejected');
            Assert.areEqual(1, found[0].PW_Assignments__r.size(), 'The shift hours on the day');
        }
    }

    @IsTest
    static void selectProgramsPlacementsAndTotalsReadByIds() {
        System.runAs(coordinator()) {
            Contact ana = PW_TestDataFactory.contact().put('PW_Lifetime_Hours__c', 7).insertOne();
            PW_Program__c program = PW_TestDataFactoryPrograms.program().put('Name', 'Food Pantry').insertOne();
            PW_Role__c role = PW_TestDataFactoryPrograms.role().withProgram(program.Id).insertOne();
            PW_Placement__c placement = PW_TestDataFactoryScheduling.placement()
                .withContact(ana.Id)
                .withRole(role.Id)
                .insertOne();
            PW_HoursEntrySelector selector = new PW_HoursEntrySelector();

            Map<Id, PW_Program__c> programs = selector.selectPrograms(new Set<Id>{ program.Id });
            Map<Id, PW_Placement__c> placements = selector.selectPlacements(new Set<Id>{ placement.Id });
            Map<Id, Contact> totals = selector.selectTotals(new Set<Id>{ ana.Id });

            Assert.areEqual('Food Pantry', programs.get(program.Id).Name, 'The program is read');
            Assert.areEqual(
                program.Id,
                placements.get(placement.Id).PW_Role__r.PW_Program__c,
                'The placement carries its program'
            );
            Assert.areEqual(7, totals.get(ana.Id).PW_Lifetime_Hours__c, 'The totals are read');
        }
    }
}
