/**
 * Tests for PW_DataRequestsRequestsSelector (DRQ-001): staff read data requests and people in user
 * mode, so an admin or a coordinator finds requests others made, and a user without access to
 * Data Requests reads none.
 */
@IsTest(testFor='ApexClass:PW_DataRequestsRequestsSelector')
private class PW_DataRequestsRequestsSelectorTest {
    private static User staff(String access) {
        return PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            access == null ? new List<String>() : new List<String>{ access }
        );
    }

    private static List<PW_Data_Request__c> requestsFor(List<Contact> people, List<String> statuses) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < people.size(); i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Data_Request__c.PW_Contact__c => people[i].Id,
                    PW_Data_Request__c.PW_Status__c => statuses[i]
                }
            );
        }
        return PW_TestDataFactoryOperations.dataRequest().insertRows(rows);
    }

    @IsTest
    static void aCoordinatorReadsRequestsOthersMadeByStatusAndById() {
        User coordinator = staff('PW_Coordinator');
        List<Contact> people;
        System.runAs(coordinator) {
            people = PW_TestDataFactory.createContacts(3);
        }
        // The requests are made by the test's own user, as the portal makes them: not the coordinator.
        List<PW_Data_Request__c> made = requestsFor(people, new List<String>{ 'Received', 'Verifying', 'Declined' });
        PW_DataRequestsRequestsSelector selector = new PW_DataRequestsRequestsSelector();
        System.runAs(coordinator) {
            Test.startTest();
            List<PW_Data_Request__c> open = selector.requestsWithStatuses(new Set<String>{ 'Received', 'Verifying' });
            List<PW_Data_Request__c> byId = selector.requestsByIds(new Set<Id>{ made[2].Id });
            List<Contact> seen = selector.visibleContacts(new Map<Id, Contact>(people).keySet());
            Test.stopTest();
            Assert.areEqual(2, open.size(), 'The two open requests');
            Assert.areEqual(made[0].Id, open[0].Id, 'Oldest first');
            Assert.areEqual(people[0].Id, open[0].PW_Contact__c, 'With the person');
            Assert.isNotNull(open[0].PW_Contact__r?.Name, 'And their name');
            Assert.areEqual(1, byId.size(), 'The request asked for');
            Assert.areEqual('Declined', byId[0].PW_Status__c, 'With its status');
            Assert.areEqual(3, seen.size(), 'The coordinator sees the people');
        }
    }

    @IsTest
    static void aUserWithoutAccessReadsNoRequests() {
        requestsFor(PW_TestDataFactory.createContacts(1), new List<String>{ 'Received' });
        PW_DataRequestsRequestsSelector selector = new PW_DataRequestsRequestsSelector();
        System.runAs(staff(null)) {
            Test.startTest();
            try {
                List<PW_Data_Request__c> found = selector.requestsWithStatuses(new Set<String>{ 'Received' });
                Assert.areEqual(0, found.size(), 'No requests without access');
            } catch (QueryException refused) {
                Assert.isTrue(refused.getMessage().length() > 0, 'User mode refuses the read');
            }
            Test.stopTest();
        }
    }
}
