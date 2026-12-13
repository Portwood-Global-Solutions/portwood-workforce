/**
 * Tests for the reads of the Hours roster: HRS-001 in score/tasks/hrs.yaml.
 */
@IsTest(testFor='ApexClass:PW_HoursRosterSelector')
private class PW_HoursRosterSelectorTest {
    // An admin with Portwood's Admin access, so every read runs in user mode with the field access a
    // fresh org gives through the permission set group, not through the test runner's profile.
    private static User self() {
        return PW_TestDataFactory.user()
            .withProfile('System Administrator')
            .withPermissionSetGroup('PW_Admin')
            .insertOne();
    }

    @IsTest
    static void readsAShiftWithItsRosterAndTimeZone() {
        User admin = self();
        PW_Location__c place = PW_TestDataFactoryPrograms.location()
            .put('PW_Time_Zone__c', 'America/Denver')
            .insertOne();
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().put('PW_Location__c', place.Id).insertOne();
        PW_Assignment__c booked = PW_TestDataFactoryScheduling.assignment()
            .withShift(shift.Id)
            .withStatus('Confirmed')
            .insertOne();
        PW_HoursRosterSelector selector = new PW_HoursRosterSelector();

        PW_Shift__c read;
        Map<Id, PW_Assignment__c> rows;
        System.runAs(admin) {
            read = selector.selectShiftWithRoster(shift.Id);
            rows = selector.selectForRoster(new Set<Id>{ booked.Id });

            Assert.areEqual(
                'America/Denver',
                read.PW_Location__r.PW_Time_Zone__c,
                'The location time zone comes along'
            );
            Assert.areEqual(1, read.PW_Assignments__r.size(), 'The roster comes along');
            Assert.areEqual(shift.Id, rows.get(booked.Id).PW_Shift__c, 'The assignment is read with its shift');
            Assert.areEqual(
                'America/Denver',
                rows.get(booked.Id).PW_Shift__r.PW_Location__r.PW_Time_Zone__c,
                'With the time zone'
            );
            Assert.areEqual(shift.Id, selector.selectShift(shift.Id).Id, 'A shift is read alone');
            Assert.areEqual(
                1,
                selector.selectOnShiftFor(shift.Id, booked.PW_Contact__c).size(),
                'A person is found on the shift'
            );
        }
    }

    @IsTest
    static void answersNothingForMissingRecords() {
        User admin = self();
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().insertOne();
        Id missing = shift.Id;
        delete as system shift;
        PW_HoursRosterSelector selector = new PW_HoursRosterSelector();
        PW_Shift__c read;
        System.runAs(admin) {
            read = selector.selectShift(missing);

            Assert.isNull(read, 'No shift');
            Assert.isNull(selector.selectShiftWithRoster(missing), 'No shift with roster');
            Assert.isNull(selector.selectContactByEmail('nobody@example.org'), 'No one by email');
            Assert.isNull(selector.selectContactByNameAndPhone('No', 'Body', '555-0000'), 'No one by name and phone');
        }
    }

    @IsTest
    static void findsPeopleAndCurrentWaivers() {
        User admin = self();
        Contact rosa = PW_TestDataFactory.contact()
            .withEmail('rosa.diaz@example.org')
            .put('FirstName', 'Rosa')
            .put('LastName', 'Diaz')
            .put('Phone', '555-0199')
            .insertOne();
        Contact sam = PW_TestDataFactory.contact().insertOne();
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .withContact(rosa.Id)
            .withStatus('Valid')
            .withExpiresOn(null)
            .insertOne();
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .withContact(sam.Id)
            .withStatus('Valid')
            .withExpiresOn(Date.today().addDays(-1))
            .insertOne();
        PW_HoursRosterSelector selector = new PW_HoursRosterSelector();
        Contact byEmail;
        System.runAs(admin) {
            byEmail = selector.selectContactByEmail('rosa.diaz@example.org');

            Assert.areEqual(rosa.Id, byEmail.Id, 'Found by email');
            Assert.areEqual(rosa.Id, selector.selectContactByEmail('rosa.diaz@example.org').Id, 'Found by email');
            Assert.areEqual(
                rosa.Id,
                selector.selectContactByNameAndPhone('Rosa', 'Diaz', '555-0199').Id,
                'Found by name and phone'
            );
            Assert.isTrue(selector.hasCurrentWaiver(rosa.Id), 'A waiver with no end date counts');
            Assert.isFalse(selector.hasCurrentWaiver(sam.Id), 'An expired waiver does not count');
        }
    }
}
