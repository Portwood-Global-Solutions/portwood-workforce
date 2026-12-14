/**
 * Tests for PW_EligibilityChecksSelector: every named query runs in user mode with its binds.
 */
@IsTest(testFor='ApexClass:PW_EligibilityChecksSelector')
private class PW_EligibilityChecksSelectorTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    @IsTest
    static void everyQueryRunsWithItsBinds() {
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().insertOne();
        PW_Assignment__c booking = PW_TestDataFactoryScheduling.assignment().withShift(shift.Id).insertOne();
        Map<String, Object> binds = new Map<String, Object>{
            'shiftIds' => new Set<Id>{ shift.Id },
            'roleIds' => new Set<Id>{ shift.PW_Role__c },
            'programIds' => new Set<Id>(),
            'contactIds' => new Set<Id>{ booking.PW_Contact__c },
            'contactId' => booking.PW_Contact__c,
            'templateIds' => new Set<Id>(),
            'credentialTypes' => new List<String>{ 'Training' },
            'skillIds' => new Set<Id>(),
            'bookedStatuses' => new List<String>{ 'Confirmed' },
            'openStatuses' => new List<String>{ 'Not Started' },
            'newcomerStatuses' => new List<String>{ 'Applicant' },
            'earliestStart' => shift.PW_Start__c.addDays(-1),
            'latestEnd' => shift.PW_End__c.addDays(1)
        };
        System.runAs(runner()) {
            PW_EligibilityChecksSelector selector = new PW_EligibilityChecksSelector();
            for (PW_EligibilityChecksSelector.Query name : PW_EligibilityChecksSelector.Query.values()) {
                Assert.isTrue(PW_EligibilityChecksSelector.soql(name).contains(' WHERE '), name + ' is filtered');
                Assert.isNotNull(selector.read(name, binds), name + ' runs');
            }
            Assert.areEqual(
                1,
                selector.read(PW_EligibilityChecksSelector.Query.SHIFTS, binds).size(),
                'The shift is found'
            );
            Assert.areEqual(
                1,
                selector.read(PW_EligibilityChecksSelector.Query.BOOKINGS, binds).size(),
                'The booking is found'
            );
            Assert.areEqual(
                1,
                selector.read(PW_EligibilityChecksSelector.Query.CONTACTS, binds).size(),
                'The person is found'
            );
        }
    }

    @IsTest
    static void aUserWithoutAccessReadsNothing() {
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().insertOne();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            try {
                List<SObject> rows = new PW_EligibilityChecksSelector()
                    .read(
                        PW_EligibilityChecksSelector.Query.SHIFTS,
                        new Map<String, Object>{ 'shiftIds' => new Set<Id>{ shift.Id } }
                    );
                Assert.areEqual(0, rows.size(), 'No shift is visible');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'User mode refuses the query');
            }
        }
    }
}
