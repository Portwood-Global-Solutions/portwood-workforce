/**
 * Tests for PW_AssignmentStaffSelector: each query returns the rows it names and runs in user mode.
 */
@IsTest(testFor='ApexClass:PW_AssignmentStaffSelector')
private class PW_AssignmentStaffSelectorTest {
    @IsTest
    static void readsShiftsPeopleAndBookings() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_Shift__c target = PW_TestDataFactoryScheduling.shift().withStart(Datetime.now().addDays(2)).insertOne();
            List<Contact> crew = PW_TestDataFactory.createContacts(3);
            List<PW_Assignment__c> rows = PW_TestDataFactoryScheduling.assignment()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Assignment__c.PW_Shift__c => target.Id,
                            PW_Assignment__c.PW_Contact__c => crew[0].Id,
                            PW_Assignment__c.PW_Status__c => 'Confirmed'
                        },
                        new Map<SObjectField, Object>{
                            PW_Assignment__c.PW_Shift__c => target.Id,
                            PW_Assignment__c.PW_Contact__c => crew[1].Id,
                            PW_Assignment__c.PW_Status__c => 'Waitlisted',
                            PW_Assignment__c.PW_Waitlist_Position__c => 1
                        },
                        new Map<SObjectField, Object>{
                            PW_Assignment__c.PW_Shift__c => target.Id,
                            PW_Assignment__c.PW_Contact__c => crew[2].Id,
                            PW_Assignment__c.PW_Status__c => 'Cancelled'
                        }
                    }
                );
            PW_AssignmentStaffSelector selector = new PW_AssignmentStaffSelector();

            Assert.areEqual(1, selector.shiftsById(new Set<Id>{ target.Id }).size(), 'the shift');
            Assert.areEqual(3, selector.contactsById(new Map<Id, Contact>(crew).keySet()).size(), 'the people');
            Assert.areEqual(
                2,
                selector.openOnShift(target.Id, new Set<Id>{ crew[0].Id, crew[2].Id }).size(),
                'the first person and the line, not the cancelled booking'
            );
            Assert.areEqual(1, selector.assignmentsById(new Set<Id>{ rows[0].Id }).size(), 'by Id');
            Assert.areEqual(3, selector.rosterFor(target.Id).size(), 'the whole roster, cancelled included');
            Assert.areEqual(
                1,
                selector.scheduleFor(crew[0].Id, Datetime.now(), Datetime.now().addDays(3)).size(),
                'the person in the time span'
            );
            Assert.areEqual(
                0,
                selector.scheduleFor(crew[2].Id, Datetime.now(), Datetime.now().addDays(3)).size(),
                'cancelled bookings are not on a schedule'
            );
        }
    }
}
