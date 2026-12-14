/**
 * Tests the requirement status and pace the Requirements answers work out (GRP-019).
 */
@IsTest(testFor='ApexClass:PW_GroupsRequirementsViews')
private class PW_GroupsRequirementsViewsTest {
    private static final Date TODAY = Date.newInstance(2026, 6, 15);

    private static User noAccess() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static PW_ServiceRequirementViewDto viewOf(String savedStatus, Decimal hoursDone, Integer dueInDays) {
        return PW_GroupsRequirementsViews.view(
            new PW_Service_Requirement__c(
                PW_Target_Hours__c = 20,
                PW_Status__c = savedStatus,
                PW_Due_Date__c = dueInDays == null ? null : Date.today().addDays(dueInDays)
            ),
            hoursDone,
            null
        );
    }

    private static String statusOf(String savedStatus, Decimal hoursDone, Date dueDate) {
        PW_ServiceRequirementViewDto view = new PW_ServiceRequirementViewDto();
        view.targetHours = 20;
        view.hoursDone = hoursDone;
        view.dueDate = dueDate;
        return PW_GroupsRequirementsViews.statusOf(view, savedStatus, TODAY);
    }

    @IsTest
    static void theStatusIsWorkedOutFromTheSavedStatusHoursAndDueDate() {
        Date lastWeek = TODAY.addDays(-7);
        Date nextWeek = TODAY.addDays(7);
        System.runAs(noAccess()) {
            Assert.areEqual('Closed', statusOf('Closed', 20, lastWeek), 'Closed stays Closed');
            Assert.areEqual('Met', statusOf('Met', 5, lastWeek), 'Met stays Met');
            Assert.areEqual('Met', statusOf('Active', 20, lastWeek), 'Hours at the target answer Met');
            Assert.areEqual('Overdue', statusOf('Active', 5, lastWeek), 'Past due short of the target');
            Assert.areEqual('Active', statusOf('Overdue', 5, nextWeek), 'A later due date is Active again');
            Assert.areEqual('Active', statusOf('Active', 5, TODAY), 'Due today is not overdue yet');
            Assert.areEqual('Active', statusOf(null, 5, null), 'No due date is Active');
        }
    }

    @IsTest
    static void paceIsBlankUnlessTheStatusIsActive() {
        System.runAs(noAccess()) {
            PW_ServiceRequirementViewDto met = viewOf('Active', 20, 30);
            PW_ServiceRequirementViewDto overdue = viewOf('Active', 5, -1);
            PW_ServiceRequirementViewDto closed = viewOf('Closed', 5, 30);
            PW_ServiceRequirementViewDto active = viewOf('Active', 5, 30);
            Assert.areEqual('Met', met.status, 'Hours at the target answer Met');
            Assert.isTrue(met.letterReady, 'A met requirement has its letter ready');
            Assert.areEqual('Overdue', overdue.status, 'Past due short of the target answers Overdue');
            Assert.areEqual('Closed', closed.status, 'Closed stays Closed');
            Assert.isNull(met.pace, 'No pace when Met');
            Assert.isNull(overdue.pace, 'No pace when Overdue');
            Assert.isNull(closed.pace, 'No pace when Closed');
            Assert.areEqual('Active', active.status, 'Otherwise Active');
            Assert.isNotNull(active.pace, 'An Active requirement has a pace');
        }
    }
}
