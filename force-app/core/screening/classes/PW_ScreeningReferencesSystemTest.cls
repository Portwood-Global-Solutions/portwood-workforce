/**
 * Tests for the public reference form (Screening.getReferenceForm and Screening.submitReference,
 * SCR-002): PW_ScreeningReferencesSystem and the answer checks in PW_ScreeningReferenceAnswers. The
 * referee runs as a user with no Portwood access at all, as the portal's site guest user does, and
 * reaches a Reference only through the key in its link.
 */
@IsTest(
    testFor='ApexClass:PW_ScreeningReferencesSystem, ApexClass:PW_ScreeningReferenceAnswers, ApexClass:PW_ScreeningReferencesService'
)
private class PW_ScreeningReferencesSystemTest {
    private static final String KNOWS = 'How do you know Ana?';
    private static final String RECOMMEND = 'Would you recommend her?';
    private static final String ANYTHING_ELSE = 'Anything else we should know?';

    private static User referee() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static Contact person(String firstName, String lastName) {
        return PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{
                    Contact.FirstName => firstName,
                    Contact.LastName => lastName,
                    Contact.Email => (firstName + '.' + lastName + '@example.org').toLowerCase()
                }
            }
        )[0];
    }

    // A Reference from Pat Lane whose link key is the one given and which ends in daysLeft days.
    private static PW_TestDataFactoryScreening.ReferenceBuilder linkedReference(String key, Integer daysLeft) {
        return PW_TestDataFactoryScreening.reference()
            .put('PW_Referee_Name__c', 'Pat Lane')
            .put('PW_Referee_Email__c', 'pat.lane@example.org')
            .put('PW_Form_Link_Digest__c', PW_Digest.sha256Hex(key))
            .put('PW_Link_Expires_At__c', Datetime.now().addDays(daysLeft));
    }

    // The active Reference Check form, by question text: two required questions and an optional one.
    private static Map<String, Id> referenceForm() {
        PW_Intake_Form__c form = PW_TestDataFactoryIntake.intakeForm()
            .put('PW_Purpose__c', PW_ScreeningReferencesSystem.PURPOSE)
            .put('PW_Active__c', true)
            .insertOne();
        Map<String, Id> ids = new Map<String, Id>();
        ids.put(KNOWS, question(form.Id, KNOWS, 'Text').put('PW_Required__c', true).insertOne().Id);
        ids.put(
            RECOMMEND,
            question(form.Id, RECOMMEND, 'Picklist')
                .put('PW_Required__c', true)
                .put('PW_Options__c', 'Yes\nWith Reservations\nNo')
                .insertOne()
                .Id
        );
        ids.put(ANYTHING_ELSE, question(form.Id, ANYTHING_ELSE, 'Long Text').insertOne().Id);
        return ids;
    }

    private static PW_TestDataFactoryIntake.FormQuestionBuilder question(Id formId, String text, String answerType) {
        return PW_TestDataFactoryIntake.formQuestion()
            .withIntakeForm(formId)
            .put('PW_Question_Text__c', text)
            .put('PW_Answer_Type__c', answerType);
    }

    private static PW_AnswerInputDto answer(Id questionId, String value) {
        PW_AnswerInputDto given = new PW_AnswerInputDto();
        given.questionId = questionId;
        given.value = value;
        return given;
    }

    private static PW_ReferenceResponseDto response(String key, List<PW_AnswerInputDto> answers) {
        PW_ReferenceResponseDto sent = new PW_ReferenceResponseDto();
        sent.referenceKey = key;
        sent.refereeName = 'Pat Lane';
        sent.answers = answers;
        return sent;
    }

    private static PW_Exception refusalOfSubmit(PW_ReferenceResponseDto sent) {
        try {
            PW_ScreeningServices.references().submitReference(sent);
        } catch (PW_Exception refusal) {
            return refusal;
        }
        return null;
    }

    private static PW_Exception refusalOfOpen(String key) {
        try {
            PW_ScreeningServices.references().getReferenceForm(key);
        } catch (PW_Exception refusal) {
            return refusal;
        }
        return null;
    }

    private static PW_Reference__c reread(Id referenceId) {
        return [
            SELECT
                PW_Status__c,
                PW_Received_On__c,
                PW_Recommends__c,
                PW_Response__c,
                PW_Referee_Name__c,
                PW_Form_Link_Digest__c
            FROM PW_Reference__c
            WHERE Id = :referenceId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    @IsTest
    static void opensThePublicReferenceFormBehindASingleUseLink() {
        String key = PW_Digest.randomUrlValue();
        Contact ana = person('Ana', 'Ruiz');
        PW_Reference__c reference = linkedReference(key, 10).withContact(ana.Id).insertOne();
        Map<String, Id> questions = referenceForm();

        System.runAs(referee()) {
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            PW_ReferenceFormViewDto view = PW_ScreeningServices.references().getReferenceForm(key);
            Assert.isTrue(Limits.getQueries() - queries <= 3, 'Within 3 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() - statements <= 1, 'Within 1 DML statement');
            Assert.isTrue(Limits.getCpuTime() - cpu <= 500, 'Within 500 ms of CPU');
            Test.stopTest();

            Assert.areEqual('Ana', view.volunteerFirstName, 'Shows the first name');
            Assert.areEqual(
                PW_ScreeningReferencesSystem.organizationName(),
                view.organizationName,
                'Shows the organization'
            );
            Assert.areEqual(Datetime.now().addDays(10).date(), view.expiresOn, 'Shows the last day the link works');
            Assert.areEqual(3, view.questions.size(), 'Shows the 3 questions');
            Assert.areEqual(questions.get(KNOWS), view.questions[0].questionId, 'In order');
            Assert.areEqual(KNOWS, view.questions[0].label, 'With their text');
            Assert.isTrue(view.questions[0].required, 'Required questions say so');
            Assert.isFalse(view.questions[2].required, 'Optional ones too');
            Assert.areEqual(
                new List<String>{ 'Yes', 'With Reservations', 'No' },
                view.questions[1].options,
                'A choice lists its options'
            );
            String shown = JSON.serialize(view);
            for (String hidden : new List<String>{ 'Ruiz', 'ana.ruiz@example.org', ana.Id, reference.Id, key }) {
                Assert.isFalse(shown.contains(hidden), 'The answer never carries ' + hidden);
            }
        }
        PW_Reference__c after = reread(reference.Id);
        Assert.areEqual('Requested', after.PW_Status__c, 'Opening the form does not use the link up');
        Assert.areEqual(PW_Digest.sha256Hex(key), after.PW_Form_Link_Digest__c, 'The link still works');
    }

    @IsTest
    static void usedExpiredAndUnknownLinksGetTheSameAnswer() {
        Contact ana = person('Ana', 'Ruiz');
        String used = PW_Digest.randomUrlValue();
        String expired = PW_Digest.randomUrlValue();
        linkedReference(used, 10).withContact(ana.Id).put('PW_Status__c', 'Received').insertOne();
        linkedReference(expired, -1).withContact(ana.Id).insertOne();
        referenceForm();

        System.runAs(referee()) {
            Set<String> answers = new Set<String>();
            for (String key : new List<String>{ used, expired, PW_Digest.randomUrlValue(), 'not-a-key', null }) {
                PW_Exception refusal = refusalOfOpen(key);
                Assert.areEqual(
                    PW_ScreeningReferencesSystem.LABEL_LINK_USED,
                    refusal?.getLabelKey(),
                    'Refused with PW_Error_Scr_Link_Used'
                );
                answers.add(refusal.getLabelKey() + '|' + refusal.getMessage());
            }
            Assert.areEqual(1, answers.size(), 'Nobody can tell a used link from an expired or unknown one');
        }
    }

    @IsTest
    static void guessingReferenceLinksIsRateLimited() {
        String key = PW_Digest.randomUrlValue();
        PW_Reference__c reference = linkedReference(key, 10).withContact(person('Ana', 'Ruiz').Id).insertOne();
        Map<String, Id> questions = referenceForm();
        PW_TestDataFactoryPlatform.rateLimitBucket()
            .put(
                'PW_Bucket_Digest__c',
                PW_Digest.sha256Hex(PW_ScreeningReferencesSystem.LIMIT_PREFIX + PW_SourceNetwork.UNKNOWN)
            )
            .put('PW_Count__c', 999999)
            .insertOne();

        System.runAs(referee()) {
            Integer queries = Limits.getQueries();
            Assert.areEqual(
                PW_Exception.LABEL_RATE_LIMITED,
                refusalOfOpen(key)?.getLabelKey(),
                'Opening the form is refused with PW_Error_Rate_Limited'
            );
            Assert.areEqual(1, Limits.getQueries() - queries, 'Only the count is read; no Reference is');
            Assert.areEqual(
                PW_Exception.LABEL_RATE_LIMITED,
                refusalOfSubmit(
                        response(
                            key,
                            new List<PW_AnswerInputDto>{
                                answer(questions.get(KNOWS), 'Coach'),
                                answer(questions.get(RECOMMEND), 'Yes')
                            }
                        )
                    )
                    ?.getLabelKey(),
                'Sending answers is refused with PW_Error_Rate_Limited'
            );
        }
        Assert.areEqual('Requested', reread(reference.Id).PW_Status__c, 'No Reference changes');
    }

    @IsTest
    static void storesARefereesAnswersAndUsesUpTheLink() {
        String key = PW_Digest.randomUrlValue();
        Contact ana = person('Ana', 'Ruiz');
        PW_Screening_Step__c twoReferences = PW_TestDataFactoryScreening.screeningStep()
            .put('Name', 'Two references')
            .put('PW_Step_Type__c', 'Reference')
            .put('PW_References_Needed__c', 2)
            .insertOne();
        PW_Volunteer_Screening__c step = PW_TestDataFactoryScreening.volunteerScreening()
            .withContact(ana.Id)
            .withScreeningStep(twoReferences.Id)
            .withStatus('Not Started')
            .insertOne();
        PW_Reference__c reference = linkedReference(key, 10)
            .withContact(ana.Id)
            .put('PW_Volunteer_Screening__c', step.Id)
            .insertOne();
        Map<String, Id> questions = referenceForm();

        System.runAs(referee()) {
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            PW_SubmitResultDto result = PW_ScreeningServices.references()
                .submitReference(
                    response(
                        key,
                        new List<PW_AnswerInputDto>{
                            answer(questions.get(KNOWS), 'Coach for 3 years'),
                            answer(questions.get(RECOMMEND), 'Yes'),
                            answer(questions.get(ANYTHING_ELSE), '   ')
                        }
                    )
                );
            Assert.isTrue(Limits.getQueries() - queries <= 3, 'Within 3 SOQL queries');
            Assert.isTrue(Limits.getDmlStatements() - statements <= 3, 'Within 3 DML statements');
            Assert.isTrue(Limits.getCpuTime() - cpu <= 800, 'Within 800 ms of CPU');
            Test.stopTest();

            Assert.isTrue(result.accepted, 'The answers are accepted');
            Assert.areEqual(PW_ScreeningReferencesSystem.MESSAGE_THANKS, result.messageKey, 'With a thank-you');
            Assert.areEqual(
                PW_ScreeningReferencesSystem.LABEL_LINK_USED,
                refusalOfOpen(key)?.getLabelKey(),
                'The same key opens nothing again'
            );
        }
        PW_Reference__c after = reread(reference.Id);
        Assert.areEqual('Received', after.PW_Status__c, 'The Reference is received');
        Assert.isTrue(after.PW_Received_On__c > Datetime.now().addMinutes(-5), 'Received On is now');
        Assert.areEqual('Yes', after.PW_Recommends__c, 'Would Recommend is Yes');
        Assert.areEqual(
            KNOWS + '\nCoach for 3 years\n\n' + RECOMMEND + '\nYes',
            after.PW_Response__c,
            'The answers are kept, question by question'
        );
        Assert.isNull(after.PW_Form_Link_Digest__c, 'The used link matches nothing');
        Assert.areEqual(
            'In Progress',
            [SELECT PW_Status__c FROM PW_Volunteer_Screening__c WHERE Id = :step.Id WITH SYSTEM_MODE LIMIT 1]
            .PW_Status__c,
            'Her Reference step is In Progress'
        );
    }

    @IsTest
    static void aReferenceLinkWorksOnlyOnce() {
        String key = PW_Digest.randomUrlValue();
        PW_Reference__c reference = linkedReference(key, 10).withContact(person('Ana', 'Ruiz').Id).insertOne();
        Map<String, Id> questions = referenceForm();

        System.runAs(referee()) {
            PW_ScreeningServices.references()
                .submitReference(
                    response(
                        key,
                        new List<PW_AnswerInputDto>{
                            answer(questions.get(KNOWS), 'Coach'),
                            answer(questions.get(RECOMMEND), 'With Reservations')
                        }
                    )
                );

            PW_Exception again = refusalOfSubmit(
                response(
                    key,
                    new List<PW_AnswerInputDto>{
                        answer(questions.get(KNOWS), 'Someone else'),
                        answer(questions.get(RECOMMEND), 'No')
                    }
                )
            );

            Assert.areEqual(
                PW_ScreeningReferencesSystem.LABEL_LINK_USED,
                again?.getLabelKey(),
                'A second send is refused with PW_Error_Scr_Link_Used'
            );
        }
        // Read back as the test's own user: the referee can see no Reference records.
        PW_Reference__c after = reread(reference.Id);
        Assert.areEqual(
            KNOWS + '\nCoach\n\n' + RECOMMEND + '\nWith Reservations',
            after.PW_Response__c,
            'The Response keeps the first answers'
        );
        Assert.areEqual('With Reservations', after.PW_Recommends__c, 'So does the recommendation');
    }

    @IsTest
    static void aRequiredAnswerMissingIsRefused() {
        String key = PW_Digest.randomUrlValue();
        PW_Reference__c reference = linkedReference(key, 10).withContact(person('Ana', 'Ruiz').Id).insertOne();
        Map<String, Id> questions = referenceForm();

        System.runAs(referee()) {
            PW_Exception refusal = refusalOfSubmit(
                response(
                    key,
                    new List<PW_AnswerInputDto>{
                        answer(questions.get(KNOWS), ''),
                        answer(questions.get(RECOMMEND), 'Yes')
                    }
                )
            );

            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal?.getLabelKey(), 'Refused with PW_Error_Validation');
            Assert.areEqual(
                3,
                PW_ScreeningServices.references().getReferenceForm(key).questions.size(),
                'The link still works'
            );
        }
        Assert.areEqual('Requested', reread(reference.Id).PW_Status__c, 'The Reference still waits');
    }

    @IsTest
    static void aReferenceLinkCannotWriteToAnotherVolunteersReference() {
        String anaKey = PW_Digest.randomUrlValue();
        PW_Reference__c anas = linkedReference(anaKey, 10).withContact(person('Ana', 'Ruiz').Id).insertOne();
        PW_Reference__c bens = linkedReference(PW_Digest.randomUrlValue(), 10)
            .withContact(person('Ben', 'Cole').Id)
            .put('PW_Referee_Name__c', 'Sam Ortiz')
            .insertOne();
        Map<String, Id> questions = referenceForm();
        PW_Intake_Form__c bensForm = PW_TestDataFactoryIntake.intakeForm()
            .put('PW_Purpose__c', PW_ScreeningReferencesSystem.PURPOSE)
            .put('PW_Active__c', false)
            .insertOne();
        Id bensQuestion = question(bensForm.Id, 'How do you know Ben?', 'Text').insertOne().Id;

        System.runAs(referee()) {
            PW_Exception refusal = refusalOfSubmit(
                response(
                    anaKey,
                    new List<PW_AnswerInputDto>{
                        answer(questions.get(KNOWS), 'Coach'),
                        answer(questions.get(RECOMMEND), 'Yes'),
                        answer(bensQuestion, 'Never met him')
                    }
                )
            );

            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusal?.getLabelKey(), 'Refused with PW_Error_Validation');
        }
        Assert.areEqual('Requested', reread(bens.Id).PW_Status__c, 'Ben\'s Reference is unchanged');
        Assert.isNull(reread(bens.Id).PW_Response__c, 'Nothing was written to it');
        Assert.areEqual('Requested', reread(anas.Id).PW_Status__c, 'Neither is Ana\'s');
    }

    @IsTest
    static void answersThatDoNotFitTheFormAreRefused() {
        String key = PW_Digest.randomUrlValue();
        PW_Reference__c reference = linkedReference(key, 10).withContact(person('Ana', 'Ruiz').Id).insertOne();
        Map<String, Id> questions = referenceForm();
        Id formId = [
            SELECT PW_Intake_Form__c
            FROM PW_Form_Question__c
            WHERE Id = :questions.get(KNOWS)
            WITH SYSTEM_MODE
        ]
        .PW_Intake_Form__c;
        Id days = question(formId, 'Which days suit you?', 'Multi-Select')
            .put('PW_Options__c', 'Mon\nTue')
            .insertOne()
            .Id;
        PW_AnswerInputDto knows = answer(questions.get(KNOWS), 'Coach');
        PW_AnswerInputDto recommends = answer(questions.get(RECOMMEND), 'Yes');
        List<PW_AnswerInputDto> tooMany = new List<PW_AnswerInputDto>();
        for (Integer i = 0; i <= PW_ScreeningReferenceAnswers.MAX_ANSWERS; i++) {
            tooMany.add(knows);
        }
        PW_ReferenceResponseDto nameless = response(key, new List<PW_AnswerInputDto>{ knows, recommends });
        nameless.refereeName = ' ';
        List<PW_ReferenceResponseDto> misfits = new List<PW_ReferenceResponseDto>{
            nameless,
            response(key, new List<PW_AnswerInputDto>{ knows, answer(questions.get(RECOMMEND), 'Maybe') }),
            response(key, new List<PW_AnswerInputDto>{ knows, recommends, answer(days, 'Mon;Sun') }),
            response(key, new List<PW_AnswerInputDto>{ knows, knows, recommends }),
            response(key, new List<PW_AnswerInputDto>{ knows, recommends, null }),
            response(key, tooMany),
            response(key, null)
        };

        System.runAs(referee()) {
            for (PW_ReferenceResponseDto misfit : misfits) {
                Assert.areEqual(
                    PW_Exception.LABEL_VALIDATION,
                    refusalOfSubmit(misfit)?.getLabelKey(),
                    'Refused with PW_Error_Validation: ' + JSON.serialize(misfit)
                );
            }
            Assert.areEqual(
                PW_ScreeningReferencesSystem.LABEL_LINK_USED,
                refusalOfSubmit(null)?.getLabelKey(),
                'Nothing sent opens nothing'
            );
            PW_ScreeningServices.references()
                .submitReference(
                    response(key, new List<PW_AnswerInputDto>{ knows, recommends, answer(days, 'Mon; Tue') })
                );
        }
        Assert.isTrue(reread(reference.Id).PW_Response__c.endsWith('Mon; Tue'), 'Answers that fit are kept');
    }
}
