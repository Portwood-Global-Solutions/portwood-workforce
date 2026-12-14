/**
 * Tests A41's RT-37 fixes: a stranger sending someone's email to a closed form never uses up that
 * person's applications; plus-addressing shares one per-email allowance while the saved email
 * stays as typed; the per-network limit still stops a flood across many emails; and a second
 * application while one waits is saved, linked, and flagged Possible Duplicate.
 */
@IsTest(
    testFor='ApexClass:PW_IntakeApplicationsService, ApexClass:PW_IntakeApplicationsSubmission, ApexClass:PW_IntakeApplicationsSystem'
)
private class PW_IntakeLimitsTest {
    private static final String RATE_LIMITED = 'PW_Error_Rate_Limited';

    // Call it inside System.runAs as the site guest; null means the usual thank-you.
    private static String answerFor(String fullName, String email, String slug) {
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission(fullName, email);
        sent.formSlug = slug;
        try {
            PW_SubmitResultDto result = new PW_IntakeApplicationsService().submitApplication(sent);
            return result.accepted ? null : 'not accepted';
        } catch (PW_Exception refusal) {
            return refusal.getLabelKey();
        }
    }

    @IsTest
    static void aClosedFormNeverUsesUpSomeonesApplications() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        List<String> stranger = new List<String>();
        List<String> ava = new List<String>();
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            for (Integer i = 0; i < 5; i++) {
                stranger.add(answerFor('Ava Reed', 'ava.reed@example.org', 'closed-form'));
            }
            for (Integer i = 0; i < 4; i++) {
                ava.add(answerFor('Ava Reed', 'ava.reed@example.org', PW_IntakeApplicationsTestData.SLUG));
            }
        }
        Assert.areEqual(new Set<String>{ 'PW_Error_Int_Form_Closed' }, new Set<String>(stranger), 'Closed each time');
        Assert.areEqual(new List<String>{ null, null, null, RATE_LIMITED }, ava, 'Ava still has her 3 for today');
        Assert.areEqual(3, [SELECT COUNT() FROM PW_Application__c], 'Three saved');
    }

    @IsTest
    static void plusAddressingSharesOneAllowanceAndTheEmailIsSavedAsTyped() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        List<String> answers = new List<String>();
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            for (
                String email : new List<String>{
                    'ava+1@example.org',
                    'AVA+2@Example.org',
                    'ava@example.org',
                    'ava+4@example.org'
                }
            ) {
                answers.add(answerFor('Ava Reed', email, PW_IntakeApplicationsTestData.SLUG));
            }
        }
        Assert.areEqual(new List<String>{ null, null, null, RATE_LIMITED }, answers, 'The fourth is refused');
        Set<String> saved = new Set<String>();
        for (PW_Application__c application : [SELECT PW_Contact__r.Email FROM PW_Application__c]) {
            saved.add(application.PW_Contact__r.Email);
        }
        Assert.isTrue(saved.contains('ava+1@example.org'), 'Saved as typed: ' + saved);
        Assert.areEqual(3, saved.size(), 'Three emails saved');
        Assert.areEqual('ava@example.org', PW_IntakeApplicationsService.emailKey(' AVA+2@Example.org '), 'The key');
        Assert.areEqual('a.va@example.org', PW_IntakeApplicationsService.emailKey('a.va+x@example.org'), 'Dots kept');
    }

    @IsTest
    static void theNetworkLimitStillStopsAFloodAcrossManyEmails() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeApplicationsService.settings = new PW_Settings__mdt(
            PW_Form_Min_Seconds__c = 5,
            PW_Applications_Per_Day__c = 3,
            PW_Forms_Per_Hour__c = 3
        );
        List<String> answers = new List<String>();
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            for (Integer i = 0; i < 5; i++) {
                answers.add(answerFor('Person ' + i, 'person' + i + '@example.org', 'closed-form'));
            }
        }
        Assert.areEqual('PW_Error_Int_Form_Closed', answers[2], 'The third still counts');
        Assert.areEqual(RATE_LIMITED, answers[3], 'The fourth from one network is refused');
        Assert.areEqual(RATE_LIMITED, answers[4], 'And stays refused');
    }

    @IsTest
    static void aSecondApplicationWhileOneWaitsIsFlagged() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', null);
        Id waiting = PW_IntakeApplicationsTestData.applications(form.Id, new List<Id>{ ava.Id }, 'Submitted')[0].Id;
        String answer;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            answer = answerFor('Ava Reed', 'ava.reed@example.org', PW_IntakeApplicationsTestData.SLUG);
        }
        PW_Application__c second = [
            SELECT PW_Contact__c, PW_Possible_Duplicate__c, PW_Matched_Existing__c
            FROM PW_Application__c
            WHERE Id != :waiting
        ];
        Assert.isNull(answer, 'The usual thank-you');
        Assert.areEqual(ava.Id, second.PW_Contact__c, 'Linked to Ava');
        Assert.isTrue(second.PW_Matched_Existing__c, 'By her email');
        Assert.isTrue(second.PW_Possible_Duplicate__c, 'Flagged for a coordinator');
    }

    @IsTest
    static void aDecidedApplicationDoesNotFlagTheNextOne() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', null);
        Id decided = PW_IntakeApplicationsTestData.applications(form.Id, new List<Id>{ ava.Id }, 'Declined')[0].Id;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            answerFor('Ava Reed', 'ava.reed@example.org', PW_IntakeApplicationsTestData.SLUG);
        }
        Assert.isFalse(
            [SELECT PW_Possible_Duplicate__c FROM PW_Application__c WHERE Id != :decided].PW_Possible_Duplicate__c,
            'Nothing is waiting'
        );
    }
}
