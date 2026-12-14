/**
 * Tests A41's RT-34 fix and the coordinator-visibility fix: a known and an unknown email cost the
 * public form the same database work with Make Households on and off, because the new Contact's
 * household waits for the Application Submitted follow-up and a known applicant's typed name and
 * phone are kept in an As sent answer instead; the follow-up gives the new Contact its household,
 * the owner Portwood Settings names, and staff sharing; and a Contact made anywhere else still gets
 * its household at once.
 */
@IsTest(
    testFor='ApexClass:PW_IntakeApplicationsNewApplicants, ApexClass:PW_IntakeApplicationsSubmission, ApexClass:PW_IntakeApplicationsSystem, ApexClass:PW_ContactTriggerHandler, ApexClass:PW_ApplicationSubmittedHandler'
)
private class PW_IntakeSameWorkTest {
    private static String workOf(PW_ApplicationSubmissionDto sent) {
        Integer queries = Limits.getQueries();
        Integer statements = Limits.getDmlStatements();
        Integer rows = Limits.getDmlRows();
        new PW_IntakeApplicationsService().submitApplication(sent);
        return (Limits.getQueries() - queries) +
            ' SOQL, ' +
            (Limits.getDmlStatements() - statements) +
            ' DML, ' +
            (Limits.getDmlRows() - rows) +
            ' rows';
    }

    private static void setUp(Boolean makeHouseholds) {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_PeopleHouseholdsSystem.settingsOverride = new PW_Settings__mdt(PW_Make_Households__c = makeHouseholds);
        PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', null);
    }

    // Call it inside System.runAs as the site guest: a known email, then an unknown one.
    private static List<String> knownThenUnknown() {
        return new List<String>{
            workOf(PW_IntakeApplicationsTestData.submission('Ava Reed', 'ava.reed@example.org')),
            workOf(PW_IntakeApplicationsTestData.submission('New Person', 'new.person@example.org'))
        };
    }

    @IsTest
    static void knownAndUnknownEmailsCostTheSameWorkWithHouseholdsOn() {
        setUp(true);
        List<String> work;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            work = knownThenUnknown();
        }
        Assert.areEqual(work[0], work[1], 'Known, then unknown, with Make Households on');
        Assert.isNull(
            [SELECT AccountId FROM Contact WHERE Email = 'new.person@example.org'].AccountId,
            'The household waits for the follow-up'
        );
    }

    @IsTest
    static void knownAndUnknownEmailsCostTheSameWorkWithHouseholdsOff() {
        setUp(false);
        List<String> work;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            work = knownThenUnknown();
        }
        Assert.areEqual(work[0], work[1], 'Known, then unknown, with Make Households off');
    }

    @IsTest
    static void aKnownApplicantsTypedNameAndPhoneAreKeptAndTheirContactIsUnchanged() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', '555-0100');
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission(
            'Ava Reede',
            'ava.reed@example.org'
        );
        sent.phone = '555-0199';
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            new PW_IntakeApplicationsService().submitApplication(sent);
        }
        List<PW_Application_Answer__c> asSent = [
            SELECT PW_Answer_Text__c
            FROM PW_Application_Answer__c
            WHERE PW_Question_Text__c = :PW_IntakeApplicationsSubmission.AS_SENT
        ];
        Assert.areEqual(1, asSent.size(), 'One As sent answer');
        Assert.areEqual('Ava Reede, 555-0199', asSent[0].PW_Answer_Text__c, 'The name and phone typed');
        Contact after = [SELECT LastName, Phone FROM Contact WHERE Id = :ava.Id];
        Assert.areEqual('Reed', after.LastName, 'Her Contact keeps its name');
        Assert.areEqual('555-0100', after.Phone, 'And its phone');
    }

    @IsTest
    static void theFollowUpGivesTheNewApplicantAHouseholdAnOwnerAndSharing() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_PeopleHouseholdsSystem.settingsOverride = new PW_Settings__mdt(PW_Make_Households__c = true);
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            new PW_IntakeApplicationsService()
                .submitApplication(PW_IntakeApplicationsTestData.submission('New Person', 'new.person@example.org'));
        }
        Id formOwnerId = [SELECT OwnerId FROM PW_Intake_Form__c WHERE Id = :form.Id].OwnerId;
        PW_Application__c application = [SELECT Id, PW_Contact__c FROM PW_Application__c];
        Integer settled;
        Integer queued;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            settled = PW_IntakeApplicationsNewApplicants.settle(new Set<Id>{ application.Id });
            queued = Limits.getQueueableJobs();
            Test.stopTest();
        }
        Contact person = [
            SELECT OwnerId, AccountId, Account.OwnerId
            FROM Contact
            WHERE Id = :application.PW_Contact__c
        ];
        Assert.areEqual(1, settled, 'One new applicant');
        Assert.isNotNull(person.AccountId, 'A household');
        Assert.areEqual(formOwnerId, person.OwnerId, 'Owned by the form owner while Household Owner is blank');
        Assert.areEqual(formOwnerId, person.Account.OwnerId, 'And so is the household');
        Assert.areEqual(1, queued, 'Chapters sharing is queued');
        Assert.areEqual(0, PW_IntakeApplicationsNewApplicants.settle(new Set<Id>{ application.Id }), 'Only once');
    }

    @IsTest
    static void householdOwnerWinsAndAContactADuplicateRuleChoseIsLeftAlone() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        User casey = PW_IntakeApplicationsTestData.coordinator();
        PW_IntakeApplicationsNewApplicants.settings = new PW_Settings__mdt(PW_Household_Owner__c = casey.Username);
        PW_PeopleHouseholdsSystem.settingsOverride = new PW_Settings__mdt(PW_Make_Households__c = false);
        Contact chosen = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', '555-0100');
        PW_IntakeApplicationsNewPerson.simulated = new PW_IntakeApplicationsNewPerson.Result();
        PW_IntakeApplicationsNewPerson.simulated.matchedIds = new List<Id>{ chosen.Id };
        PW_IntakeApplicationsNewPerson.simulated.duplicate = true;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            new PW_IntakeApplicationsService()
                .submitApplication(PW_IntakeApplicationsTestData.submission('Ava Reed', 'ava.r@example.org'));
            PW_IntakeApplicationsNewPerson.simulated = null;
            new PW_IntakeApplicationsService()
                .submitApplication(PW_IntakeApplicationsTestData.submission('New Person', 'new.person@example.org'));
        }
        Set<Id> applicationIds = new Map<Id, PW_Application__c>([SELECT Id FROM PW_Application__c]).keySet();
        Integer settled;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            settled = PW_IntakeApplicationsNewApplicants.settle(applicationIds);
        }
        Assert.areEqual(1, settled, 'Only the new applicant');
        Assert.areEqual(
            casey.Id,
            [SELECT OwnerId FROM Contact WHERE Email = 'new.person@example.org'].OwnerId,
            'Household Owner owns the new applicant'
        );
        Assert.areNotEqual(casey.Id, [SELECT OwnerId FROM Contact WHERE Id = :chosen.Id].OwnerId, 'Ava is untouched');
    }

    @IsTest
    static void aContactMadeAnywhereElseStillGetsItsHouseholdAtOnce() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_PeopleHouseholdsSystem.settingsOverride = new PW_Settings__mdt(PW_Make_Households__c = true);
        PW_ApplicationDetailDto detail;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            detail = new PW_IntakeApplicationsService()
                .submitPaperApplication(PW_IntakeApplicationsTestData.submission('Dee Moss', 'dee@example.org'));
        }
        Assert.isNotNull(
            [SELECT AccountId FROM Contact WHERE Email = 'dee@example.org'].AccountId,
            'A paper applicant gets a household in the same transaction'
        );
        Assert.areEqual(
            0,
            [
                SELECT COUNT()
                FROM PW_Application_Answer__c
                WHERE PW_Question_Text__c = :PW_IntakeApplicationsSubmission.AS_SENT
            ],
            'Staff type the application, so nothing is kept As sent'
        );
    }

    @IsTest
    static void twoHundredNewApplicantsAreSettledWithinBudget() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_PeopleHouseholdsSystem.settingsOverride = new PW_Settings__mdt(PW_Make_Households__c = true);
        List<Map<Schema.SObjectField, Object>> people = new List<Map<Schema.SObjectField, Object>>();
        for (Integer i = 0; i < PW_ApplicationSubmittedHandler.CHUNK; i++) {
            people.add(
                new Map<Schema.SObjectField, Object>{
                    Contact.FirstName => 'New',
                    Contact.LastName => 'Person' + i,
                    Contact.PW_Volunteer_Status__c => 'Applicant'
                }
            );
        }
        PW_ContactTriggerHandler.holdHouseholds();
        List<Id> contactIds = new List<Id>(new Map<Id, Contact>(PW_TestDataFactory.createContacts(people)).keySet());
        PW_ContactTriggerHandler.releaseHouseholds();
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Id contactId : contactIds) {
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Application__c.PW_Contact__c => contactId,
                    PW_Application__c.PW_Intake_Form__c => form.Id,
                    PW_Application__c.PW_Status__c => 'Submitted',
                    PW_Application__c.PW_Source__c => 'Portal'
                }
            );
        }
        Set<Id> applicationIds = new Map<Id, PW_Application__c>(PW_TestDataFactoryIntake.application().insertRows(rows))
            .keySet();
        Integer settled;
        Integer queries;
        Integer dml;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            settled = PW_IntakeApplicationsNewApplicants.settle(applicationIds);
            queries = Limits.getQueries();
            dml = Limits.getDmlStatements();
            Test.stopTest();
        }
        Assert.areEqual(200, settled, 'All 200');
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM Contact WHERE Id IN :contactIds AND AccountId = NULL],
            'Each has a household'
        );
        Assert.isTrue(queries <= 7, 'Within autoApproveApplications\' SOQL budget of 7, used ' + queries);
        Assert.isTrue(dml <= 3, 'And its DML budget of 3, used ' + dml);
    }
}
