/**
 * Tests for PW_DataRequestsCareSelector: reads run in user mode, so a user without Portwood access
 * reads nothing, and totals start at zero for people with no hours.
 */
@IsTest(testFor='ApexClass:PW_DataRequestsCareSelector')
private class PW_DataRequestsCareSelectorTest {
    @IsTest
    static void aUserWithoutAccessReadsNothing() {
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            try {
                new PW_DataRequestsCareSelector().errorLogsBefore(Datetime.now());
                Assert.fail('User mode refuses an object the user cannot read');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'The query is refused');
            }
        }
    }

    @IsTest
    static void totalsStartAtZero() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Contact person = PW_TestDataFactory.contact().insertOne();
            PW_DataRequestsCareSelector.Totals totals = new PW_DataRequestsCareSelector()
                .totalsOf(new Set<Id>{ person.Id })
                .get(person.Id);
            Assert.areEqual(0, totals.hours, 'No hours');
            Assert.areEqual(0, totals.shifts, 'No shifts');
        }
    }
}
