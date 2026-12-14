/**
 * Tests for Screening.enrollApprovedVolunteers: run as a user with no Portwood permission set, as
 * Intake's auto-approval runs as the Automated Process user, it puts approved people on a plan with
 * enrollVolunteers' rules and answers, within budget, while enrollVolunteers still refuses such a
 * user.
 */
@IsTest(
    testFor='ApexClass:PW_ScreeningApprovalService, ApexClass:PW_ScreeningPipelineSystem, ApexClass:PW_ScreeningPipelineEnrollment'
)
private class PW_ScreeningApprovalServiceTest {
    private static User nobody() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    // An active plan for the program, with one step per name.
    private static PW_Screening_Plan__c plan(Id programId, List<String> stepNames) {
        PW_Screening_Plan__c saved = PW_TestDataFactoryScreening.screeningPlan()
            .put('Name', 'Food Bank basics')
            .put('PW_Program__c', programId)
            .put('PW_Active__c', true)
            .insertOne();
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (String stepName : stepNames) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Screening_Step__c.PW_Screening_Plan__c => saved.Id,
                    PW_Screening_Step__c.Name => stepName,
                    PW_Screening_Step__c.PW_Step_Type__c => 'Interview',
                    PW_Screening_Step__c.PW_Order__c => rows.size() + 1,
                    PW_Screening_Step__c.PW_Required__c => true
                }
            );
        }
        PW_TestDataFactoryScreening.screeningStep().insertRows(rows);
        return saved;
    }

    private static List<Id> idsOf(List<SObject> records) {
        return new List<Id>(new Map<Id, SObject>(records).keySet());
    }

    @IsTest
    static void aUserWithNoPortwoodAccessEnrollsAnApprovedPerson() {
        PW_Program__c foodBank = PW_TestDataFactoryPrograms.program().put('Name', 'Food Bank').insertOne();
        PW_Screening_Plan__c basics = plan(foodBank.Id, new List<String>{ 'Interview', 'Orientation', 'Tour' });
        Contact ana = PW_TestDataFactory.createContacts(1)[0];
        PW_Application__c approved = PW_TestDataFactoryIntake.application()
            .withContact(ana.Id)
            .put('PW_Program__c', foodBank.Id)
            .put('PW_Status__c', 'Approved')
            .insertOne();
        List<PW_RecordResultDto> results;
        String staffRefusal;
        System.runAs(nobody()) {
            results = PW_ScreeningServices.approval().enrollApprovedVolunteers(basics.Id, new List<Id>{ ana.Id });
            try {
                PW_ScreeningServices.pipeline().enrollVolunteers(basics.Id, new List<Id>{ ana.Id });
            } catch (PW_Exception error) {
                staffRefusal = error.getLabelKey();
            }
        }
        Assert.isTrue(results[0].success, 'Ana is on the plan');
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, staffRefusal, 'enrollVolunteers still checks the user');
        List<PW_Volunteer_Screening__c> created = [
            SELECT PW_Status__c, PW_Application__c
            FROM PW_Volunteer_Screening__c
            WHERE PW_Contact__c = :ana.Id
        ];
        Assert.areEqual(3, created.size(), 'One per step');
        for (PW_Volunteer_Screening__c progress : created) {
            Assert.areEqual('Not Started', progress.PW_Status__c, 'Not Started');
            Assert.areEqual(approved.Id, progress.PW_Application__c, 'Linked to her application');
        }
    }

    @IsTest
    static void someoneAlreadyOnThePlanOrAnInactivePlanIsRefusedPerRow() {
        PW_Program__c foodBank = PW_TestDataFactoryPrograms.program().insertOne();
        PW_Screening_Plan__c basics = plan(foodBank.Id, new List<String>{ 'Interview' });
        PW_Screening_Plan__c retired = plan(foodBank.Id, new List<String>{ 'Interview' });
        retired.PW_Active__c = false;
        update retired;
        List<Id> people = idsOf(PW_TestDataFactory.createContacts(2));
        List<PW_RecordResultDto> again;
        List<PW_RecordResultDto> inactive;
        System.runAs(nobody()) {
            PW_ScreeningServices.approval().enrollApprovedVolunteers(basics.Id, new List<Id>{ people[0] });
            again = PW_ScreeningServices.approval().enrollApprovedVolunteers(basics.Id, people);
            inactive = PW_ScreeningServices.approval().enrollApprovedVolunteers(retired.Id, people);
        }
        Assert.areEqual('PW_Error_Scr_Already_Enrolled', again[0].errorKey, 'Already on the plan');
        Assert.isTrue(again[1].success, 'The other goes on it');
        Assert.areEqual('PW_Error_Validation', inactive[0].errorKey, 'An inactive plan');
        Assert.areEqual('PW_Error_Validation', inactive[1].errorKey, 'An inactive plan, for every row');
    }

    @IsTest
    static void twoHundredPeopleStayWithinBudget() {
        PW_Program__c foodBank = PW_TestDataFactoryPrograms.program().insertOne();
        PW_Screening_Plan__c basics = plan(foodBank.Id, new List<String>{ 'Interview', 'Orientation' });
        List<Id> crowd = idsOf(PW_TestDataFactory.createContacts(200));
        Integer queries;
        Integer statements;
        Integer cpu;
        List<PW_RecordResultDto> results;
        System.runAs(nobody()) {
            Test.startTest();
            results = PW_ScreeningServices.approval().enrollApprovedVolunteers(basics.Id, crowd);
            queries = Limits.getQueries();
            statements = Limits.getDmlStatements();
            cpu = Limits.getCpuTime();
            Test.stopTest();
        }
        for (PW_RecordResultDto result : results) {
            Assert.isTrue(result.success, 'Each is on the plan');
        }
        Assert.areEqual(400, [SELECT COUNT() FROM PW_Volunteer_Screening__c], 'Two records each');
        Assert.isTrue(queries <= 3, 'Budget is 3 SOQL; used ' + queries);
        Assert.isTrue(statements <= 1, 'Budget is 1 DML; used ' + statements);
        Assert.isTrue(cpu <= 1500, 'Budget is 1500 ms CPU; used ' + cpu);
    }
}
