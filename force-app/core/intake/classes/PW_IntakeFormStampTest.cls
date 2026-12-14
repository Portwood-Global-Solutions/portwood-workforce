/**
 * Tests A41's RT-38 fixes: Fastest Human Form is timed from the formStamp getPublicForm issued,
 * never from startedAt; a sooner, altered, other-form, day-old, or missing stamp counts as automated;
 * a caught submission reads the candidates as a real one does before it answers, and never counts
 * against the email typed; and the key is made once, on first use, and never answered.
 */
@IsTest(
    testFor='ApexClass:PW_IntakeFormStamp, ApexClass:PW_IntakeApplicationsService, ApexClass:PW_IntakeApplicationsSubmission, ApexClass:PW_IntakeFormsService'
)
private class PW_IntakeFormStampTest {
    private static final String FAKE_MAC = '0'.repeat(64);

    // Call it inside System.runAs as the site guest.
    private static void send(PW_ApplicationSubmissionDto sent) {
        PW_SubmitResultDto answer = new PW_IntakeApplicationsService().submitApplication(sent);
        Assert.isTrue(answer.accepted, 'The usual thank-you');
    }

    private static Integer savedFor(String email) {
        return [SELECT COUNT() FROM PW_Application__c WHERE PW_Contact__r.Email = :email];
    }

    private static PW_ApplicationSubmissionDto stamped(Id formId, String email, Datetime issued) {
        PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission('Ava Reed', email);
        sent.formStamp = issued == null ? null : PW_IntakeFormStamp.stampFor(formId, issued);
        return sent;
    }

    @IsTest
    static void aStampFromGetPublicFormTimesTheFormAndStartedAtIsIgnored() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeFormViewDto view;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            view = new PW_IntakeFormsService().getPublicForm(PW_IntakeApplicationsTestData.SLUG);
            PW_ApplicationSubmissionDto sentNow = PW_IntakeApplicationsTestData.submission(
                'Ava Reed',
                'ava@example.org'
            );
            sentNow.formStamp = view.formStamp;
            sentNow.startedAt = Datetime.now().addMinutes(-2);
            send(sentNow);
            send(stamped(form.Id, 'ben@example.org', Datetime.now().addSeconds(-6)));
        }
        Assert.isTrue(view.formStamp.startsWith(String.valueOf(form.Id) + '.'), 'The form and the time');
        Assert.areEqual(
            0,
            savedFor('ava@example.org'),
            'Sent at once after the stamp: automated, whatever startedAt says'
        );
        Assert.areEqual(1, savedFor('ben@example.org'), 'Six seconds after the stamp is saved');
    }

    @IsTest
    static void alteredOtherFormStaleFutureAndMissingStampsSaveNothing() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        Datetime twoMinutesAgo = Datetime.now().addMinutes(-2);
        String good = PW_IntakeFormStamp.stampFor(form.Id, twoMinutesAgo);
        Id otherForm = PW_TestDataFactoryIntake.intakeForm()
            .put('Name', 'Other')
            .put('PW_Url_Slug__c', 'other-form')
            .insertOne()
            .Id;
        List<String> stamps = new List<String>{
            good.substringBeforeLast('.') +
            '.' +
            FAKE_MAC,
            String.valueOf(form.Id) +
            '.' +
            (twoMinutesAgo.getTime() - 1000) +
            '.' +
            good.substringAfterLast('.'),
            PW_IntakeFormStamp.stampFor(otherForm, twoMinutesAgo),
            PW_IntakeFormStamp.stampFor(form.Id, Datetime.now().addHours(-25)),
            PW_IntakeFormStamp.stampFor(form.Id, Datetime.now().addMinutes(10)),
            'not-a-stamp',
            String.valueOf(form.Id) +
            '.' +
            '9'.repeat(40) +
            '.' +
            FAKE_MAC,
            null
        };
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            for (Integer i = 0; i < stamps.size(); i++) {
                PW_ApplicationSubmissionDto sent = PW_IntakeApplicationsTestData.submission(
                    'Ava Reed',
                    'ava' + i + '@example.org'
                );
                sent.formStamp = stamps[i];
                send(sent);
            }
        }
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM PW_Application__c WHERE PW_Intake_Form__c != NULL],
            'Nothing saved for any of them'
        );
        Assert.areEqual(0, [SELECT COUNT() FROM Contact], 'No Contact either');
        Assert.isNotNull(PW_IntakeFormStamp.issuedAt(good, form.Id), 'The untouched stamp still passes');
    }

    @IsTest
    static void aCaughtSubmissionReadsTheCandidatesBeforeItAnswers() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_ApplicationSubmissionDto honeypot = PW_IntakeApplicationsTestData.submission('Bot One', 'bot1@example.org');
        honeypot.honeypot = 'https://spam.example.org';
        List<PW_ApplicationSubmissionDto> caught = new List<PW_ApplicationSubmissionDto>{
            honeypot,
            stamped(form.Id, 'bot2@example.org', Datetime.now()),
            stamped(form.Id, 'bot3@example.org', null)
        };
        List<Integer> queries = new List<Integer>();
        Integer real;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            for (PW_ApplicationSubmissionDto sent : caught) {
                Integer before = Limits.getQueries();
                new PW_IntakeApplicationsService().submitApplication(sent);
                queries.add(Limits.getQueries() - before);
            }
            Integer before = Limits.getQueries();
            new PW_IntakeApplicationsService()
                .submitApplication(PW_IntakeApplicationsTestData.submission('New Person', 'new.person@example.org'));
            real = Limits.getQueries() - before;
        }
        // The network count, the form, the email match, the bounded candidates, and the waiting check.
        Assert.areEqual(new List<Integer>{ 5, 5, 5 }, queries, 'The reads a real one makes, then the answer');
        Assert.isTrue(real > 5, 'A real one reads the same, then counts the email and saves: ' + real);
        Assert.areEqual(1, [SELECT COUNT() FROM PW_Application__c], 'Only the real one is saved');
    }

    @IsTest
    static void aCaughtSubmissionNeverUsesUpTheEmailTyped() {
        PW_IntakeApplicationsTestData.volunteerWithUs();
        List<Boolean> accepted = new List<Boolean>();
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            for (Integer i = 0; i < 5; i++) {
                PW_ApplicationSubmissionDto bot = PW_IntakeApplicationsTestData.submission(
                    'Ava Reed',
                    'ava.reed@example.org'
                );
                bot.honeypot = 'filled';
                new PW_IntakeApplicationsService().submitApplication(bot);
            }
            for (Integer i = 0; i < 3; i++) {
                accepted.add(
                    new PW_IntakeApplicationsService()
                        .submitApplication(PW_IntakeApplicationsTestData.submission('Ava Reed', 'ava.reed@example.org'))
                        .accepted
                );
            }
        }
        Assert.areEqual(new List<Boolean>{ true, true, true }, accepted, 'Ava still has her 3 for today');
        Assert.areEqual(3, [SELECT COUNT() FROM PW_Application__c], 'Only hers are saved');
    }

    @IsTest
    static void theKeyIsMadeOnceOnFirstUseAndNeverAnswered() {
        PW_Intake_Form__c form = PW_IntakeApplicationsTestData.volunteerWithUs();
        PW_IntakeFormViewDto first;
        PW_IntakeFormViewDto second;
        Integer firstDml;
        Integer secondDml;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            Integer before = Limits.getDmlStatements();
            first = new PW_IntakeFormsService().getPublicForm(PW_IntakeApplicationsTestData.SLUG);
            firstDml = Limits.getDmlStatements() - before;
            before = Limits.getDmlStatements();
            second = new PW_IntakeFormsService().getPublicForm(PW_IntakeApplicationsTestData.SLUG);
            secondDml = Limits.getDmlStatements() - before;
        }
        PW_Intake_Setting__c saved = [
            SELECT PW_Form_Stamp_Key__c
            FROM PW_Intake_Setting__c
            WHERE SetupOwnerId = :UserInfo.getOrganizationId()
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(1, firstDml, 'Made on first use');
        Assert.areEqual(0, secondDml, 'Kept after that');
        Assert.areEqual(64, saved.PW_Form_Stamp_Key__c.length(), '32 random bytes');
        Assert.isFalse(JSON.serialize(first).contains(saved.PW_Form_Stamp_Key__c), 'Never answered');
        Assert.isNotNull(PW_IntakeFormStamp.issuedAt(second.formStamp, form.Id), 'Both stamps under one key');
        Assert.isFalse(
            Schema.SObjectType.PW_Intake_Setting__c.fields.PW_Form_Stamp_Key__c.isAccessible() &&
            [
                SELECT COUNT()
                FROM PermissionSet
                WHERE
                    Name LIKE 'PW_%'
                    AND Id IN (
                        SELECT ParentId
                        FROM FieldPermissions
                        WHERE Field = 'PW_Intake_Setting__c.PW_Form_Stamp_Key__c' AND PermissionsRead = TRUE
                    )
            ] > 0,
            'No Portwood permission set reads the key'
        );
    }

    @IsTest
    static void theGuestCannotReadTheKey() {
        PW_IntakeFormStamp.issue(PW_IntakeApplicationsTestData.volunteerWithUs().Id);
        Boolean readable;
        String refused;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            readable = Schema.SObjectType.PW_Intake_Setting__c.fields.PW_Form_Stamp_Key__c.isAccessible();
            try {
                Database.query('SELECT PW_Form_Stamp_Key__c FROM PW_Intake_Setting__c WITH USER_MODE LIMIT 1');
            } catch (QueryException blocked) {
                refused = blocked.getTypeName();
            }
        }
        Assert.isFalse(readable, 'The guest has no read on the key');
        Assert.isNotNull(refused, 'A user-mode query is refused');
    }

    @IsTest
    static void aRaceForTheFirstKeyKeepsTheOneSavedFirst() {
        String winner = PW_IntakeFormStamp.makeKey(null);
        String reread;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            reread = PW_IntakeFormStamp.makeKey(null);
        }
        Assert.areEqual(winner, reread, 'The second insert fails and reads the first back');
    }

    @IsTest
    static void twoHundredStampsAreCheckedWithinTheBudget() {
        Id formId = PW_IntakeApplicationsTestData.volunteerWithUs().Id;
        List<String> stamps = new List<String>();
        for (Integer i = 0; i < 200; i++) {
            stamps.add(PW_IntakeFormStamp.stampFor(formId, Datetime.now().addMinutes(-2 - i)));
        }
        Integer checked = 0;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            for (String stamp : stamps) {
                checked += PW_IntakeFormStamp.issuedAt(stamp, formId) == null ? 0 : 1;
            }
            Assert.isTrue(Limits.getCpuTime() < 2000, 'Within the CPU budget: ' + Limits.getCpuTime());
            Assert.isTrue(Limits.getHeapSize() < 6000 * 1024, 'Within the heap budget: ' + Limits.getHeapSize());
            Assert.areEqual(0, Limits.getQueries(), 'No queries once the key is read');
            Test.stopTest();
        }
        Assert.areEqual(200, checked, 'Every one passes');
    }
}
