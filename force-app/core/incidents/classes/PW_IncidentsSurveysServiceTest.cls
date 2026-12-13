/**
 * Tests for the volunteer's side of surveys (card INC-002): the surveys waiting after shifts and
 * events, saving a rating, and the refusals. Calls run as a user with no Portwood access, as the
 * portal's site guest user does.
 */
@IsTest(testFor='ApexClass:PW_IncidentsSurveysService, ApexClass:PW_IncidentsSurveysSystem')
private class PW_IncidentsSurveysServiceTest {
    @IsTest
    static void aVolunteerSeesTheShiftsAndEventsTheyHaveNotRated() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            Contact ava = PW_TestDataFactory.contact().insertOne();
            Id friday = served(ava.Id, Datetime.now().addDays(-1), 'Completed').PW_Shift__c;
            PW_Assignment__c thursday = served(ava.Id, Datetime.now().addDays(-2), 'Completed');
            served(ava.Id, Datetime.now().addDays(-10), 'Completed');
            served(ava.Id, Datetime.now().addDays(-1), 'No Show');
            PW_TestDataFactoryEngagement.surveyResponse()
                .put('PW_Contact__c', ava.Id)
                .put('PW_Booking__c', thursday.Id)
                .insertOne();
            PW_Event__c fair = PW_TestDataFactoryEvents.event()
                .withStart(Datetime.now().addHours(-6))
                .withEnd(Datetime.now().addHours(-2))
                .insertOne();
            PW_TestDataFactoryEvents.registration()
                .withEvent(fair.Id)
                .withRegistrant(ava.Id)
                .withStatus('Attended')
                .insertOne();
            List<PW_SurveyPromptDto> prompts;
            System.runAs(PW_IncidentsSafetyTestSupport.staff(null)) {
                Integer queries = Limits.getQueries();
                prompts = service().listMySurveys(new PW_Identity(ava.Id, PW_Identity.MODE_MAGIC_LINK, null));
                Assert.isTrue(Limits.getQueries() - queries <= 3, 'Within 3 SOQL');
            }
            Assert.areEqual(2, prompts.size(), 'Friday Pack and the fair: ' + JSON.serialize(prompts));
            Assert.areEqual(friday, prompts[0].subjectId, 'The shift comes first');
            Assert.areEqual('Shift', prompts[0].subjectKind, 'A shift survey');
            Assert.areEqual(Date.today().addDays(-1), prompts[0].servedOn, 'Served yesterday');
            Assert.areEqual(fair.Id, prompts[1].subjectId, 'Then the event');
            Assert.areEqual('Event', prompts[1].subjectKind, 'An event survey');
            Assert.areEqual(fair.Name, prompts[1].subjectName, 'Named for the event');
        }
    }

    @IsTest
    static void aVolunteerRatesAShiftTheyServed() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            Contact ava = PW_TestDataFactory.contact().insertOne();
            Contact leo = PW_TestDataFactory.contact().insertOne();
            PW_Program__c foodBank = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Role__c sorter = PW_TestDataFactoryPrograms.role().withProgram(foodBank.Id).insertOne();
            PW_Shift__c friday = PW_TestDataFactoryScheduling.shift()
                .withRole(sorter.Id)
                .withStart(Datetime.now().addHours(-28))
                .withEnd(Datetime.now().addHours(-24))
                .put('PW_Lead_Contact__c', leo.Id)
                .insertOne();
            PW_Assignment__c booking = PW_TestDataFactoryScheduling.assignment()
                .withShift(friday.Id)
                .withContact(ava.Id)
                .withStatus('Completed')
                .insertOne();
            PW_SubmitResultDto result;
            System.runAs(PW_IncidentsSafetyTestSupport.staff(null)) {
                Integer queries = Limits.getQueries();
                Integer writes = Limits.getDmlStatements();
                result = service().submitSurvey(magicLink(ava.Id), input(friday.Id, 5, '  Great team.  '));
                Assert.isTrue(Limits.getQueries() - queries <= 3, 'Within 3 SOQL');
                Assert.isTrue(Limits.getDmlStatements() - writes <= 1, 'Within 1 DML');
            }
            Assert.isTrue(result.accepted, 'The rating is saved');
            PW_Survey_Response__c saved = responses()[0];
            Assert.areEqual(ava.Id, saved.PW_Contact__c, 'From Ava');
            Assert.areEqual(booking.Id, saved.PW_Booking__c, 'For her assignment');
            Assert.areEqual(foodBank.Id, saved.PW_Program__c, 'In Food Bank');
            Assert.areEqual(leo.Id, saved.PW_Lead_Contact__c, 'Led by Leo');
            Assert.areEqual(5, saved.PW_Rating__c, 'Five stars');
            Assert.areEqual('Great team.', saved.PW_Comments__c.trim(), 'With her comment');
            Assert.isFalse(saved.PW_Anonymous__c, 'With her name');
            Assert.isTrue(saved.PW_Submitted_On__c >= Datetime.now().addMinutes(-1), 'Submitted now');
        }
    }

    @IsTest
    static void aVolunteerRatesAnEventTheyCameTo() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            Contact ava = PW_TestDataFactory.contact().insertOne();
            PW_Program__c tutoring = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Event__c fair = PW_TestDataFactoryEvents.event()
                .withProgram(tutoring.Id)
                .withStart(Datetime.now().addHours(-6))
                .withEnd(Datetime.now().addHours(-2))
                .insertOne();
            PW_Registration__c came = PW_TestDataFactoryEvents.registration()
                .withEvent(fair.Id)
                .withRegistrant(ava.Id)
                .withStatus('Attended')
                .insertOne();
            PW_SurveyInputDto rating = input(fair.Id, 4, null);
            rating.anonymous = true;
            System.runAs(PW_IncidentsSafetyTestSupport.staff(null)) {
                Assert.isTrue(service().submitSurvey(magicLink(ava.Id), rating).accepted, 'Saved');
            }
            PW_Survey_Response__c saved = responses()[0];
            Assert.areEqual(came.Id, saved.PW_Registration__c, 'For her registration');
            Assert.areEqual(fair.Id, saved.PW_Event__c, 'For the fair');
            Assert.areEqual(tutoring.Id, saved.PW_Program__c, 'In the program of the fair');
            Assert.isTrue(saved.PW_Anonymous__c, 'Without her name');
            Assert.isNull(saved.PW_Comments__c, 'No comment');
        }
    }

    @IsTest
    static void aBadOrRepeatedRatingIsRefused() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            Contact ava = PW_TestDataFactory.contact().insertOne();
            PW_Assignment__c friday = served(ava.Id, Datetime.now().addDays(-1), 'Completed');
            PW_Assignment__c thursday = served(ava.Id, Datetime.now().addDays(-2), 'Completed');
            PW_TestDataFactoryEngagement.surveyResponse()
                .put('PW_Contact__c', ava.Id)
                .put('PW_Booking__c', thursday.Id)
                .put('PW_Rating__c', 4)
                .insertOne();
            List<String> keys = new List<String>();
            System.runAs(PW_IncidentsSafetyTestSupport.staff(null)) {
                for (Integer rating : new List<Integer>{ 0, 6, -1, null }) {
                    keys.add(refusal(magicLink(ava.Id), input(friday.PW_Shift__c, rating, null)));
                }
                keys.add(refusal(magicLink(ava.Id), input(thursday.PW_Shift__c, 2, null)));
            }
            Assert.areEqual(
                new List<String>{
                    'PW_Error_Inc_Bad_Rating',
                    'PW_Error_Inc_Bad_Rating',
                    'PW_Error_Inc_Bad_Rating',
                    'PW_Error_Inc_Bad_Rating',
                    'PW_Error_Inc_Already_Answered'
                },
                keys,
                'Each refusal names its reason'
            );
            List<PW_Survey_Response__c> saved = responses();
            Assert.areEqual(1, saved.size(), 'Only the earlier answer is saved');
            Assert.areEqual(4, saved[0].PW_Rating__c, 'It keeps its rating');
        }
    }

    @IsTest
    static void aVolunteerCannotRateWhatTheyDidNotServe() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            Contact ava = PW_TestDataFactory.contact().insertOne();
            Contact ben = PW_TestDataFactory.contact().insertOne();
            Id otherTeam = served(ben.Id, Datetime.now().addDays(-1), 'Completed').PW_Shift__c;
            Id noShow = served(ava.Id, Datetime.now().addDays(-1), 'No Show').PW_Shift__c;
            PW_Event__c fair = PW_TestDataFactoryEvents.event().insertOne();
            PW_TestDataFactoryEvents.registration().withEvent(fair.Id).withRegistrant(ava.Id).insertOne();
            List<String> keys = new List<String>();
            System.runAs(PW_IncidentsSafetyTestSupport.staff(null)) {
                for (Id subjectId : new List<Id>{ otherTeam, noShow, fair.Id, ben.Id }) {
                    keys.add(refusal(magicLink(ava.Id), input(subjectId, 5, null)));
                }
                keys.add(refusal(magicLink(ava.Id), input(null, 5, null)));
                keys.add(refusal(magicLink(ava.Id), input(otherTeam, 5, 'x'.repeat(2001))));
            }
            Assert.areEqual(
                new List<String>{
                    'PW_Error_Not_Found',
                    'PW_Error_Not_Found',
                    'PW_Error_Not_Found',
                    'PW_Error_Not_Found',
                    PW_Exception.LABEL_VALIDATION,
                    PW_Exception.LABEL_VALIDATION
                },
                keys,
                'Ids outside her own shifts and events are not found'
            );
            Assert.areEqual(0, responses().size(), 'No answer is saved');
        }
    }

    @IsTest
    static void aSessionWithoutTheSelfScopeIsRefusedBeforeAnyQuery() {
        System.runAs(PW_IncidentsSafetyTestSupport.admin()) {
            Contact ava = PW_TestDataFactory.contact().insertOne();
            Id friday = served(ava.Id, Datetime.now().addDays(-1), 'Completed').PW_Shift__c;
            List<String> keys = new List<String>();
            Integer queries;
            System.runAs(PW_IncidentsSafetyTestSupport.staff(null)) {
                queries = Limits.getQueries();
                for (
                    PW_Identity identity : new List<PW_Identity>{
                        null,
                        new PW_Identity(ava.Id, PW_Identity.MODE_KIOSK, null)
                    }
                ) {
                    try {
                        service().listMySurveys(identity);
                        keys.add('listed');
                    } catch (PW_Exception e) {
                        keys.add(e.getLabelKey());
                    }
                    keys.add(refusal(identity, input(friday, 5, null)));
                }
                queries = Limits.getQueries() - queries;
            }
            Assert.areEqual(
                new List<String>{
                    PW_Exception.LABEL_NOT_AUTHORIZED,
                    PW_Exception.LABEL_NOT_AUTHORIZED,
                    PW_Exception.LABEL_NOT_AUTHORIZED,
                    PW_Exception.LABEL_NOT_AUTHORIZED
                },
                keys,
                'No session, or a kiosk session, is not authorized'
            );
            Assert.areEqual(0, queries, 'No query ran');
        }
    }

    private static PW_IIncidentsSurveysService service() {
        return PW_IncidentsServices.surveys();
    }

    private static PW_Identity magicLink(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    private static PW_SurveyInputDto input(Id subjectId, Integer rating, String comment) {
        PW_SurveyInputDto dto = new PW_SurveyInputDto();
        dto.subjectId = subjectId;
        dto.rating = rating;
        dto.comment = comment;
        return dto;
    }

    private static String refusal(PW_Identity identity, PW_SurveyInputDto input) {
        try {
            service().submitSurvey(identity, input);
            return 'accepted';
        } catch (PW_Exception e) {
            return e.getLabelKey();
        }
    }

    /**
     * An assignment on a 4-hour shift that ended at a given time.
     * @param contactId the person
     * @param ended when the shift ended
     * @param status the assignment status
     * @return the saved assignment
     */
    private static PW_Assignment__c served(Id contactId, Datetime ended, String status) {
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
            .withStart(ended.addHours(-4))
            .withEnd(ended)
            .insertOne();
        return PW_TestDataFactoryScheduling.assignment()
            .withShift(shift.Id)
            .withContact(contactId)
            .withStatus(status)
            .insertOne();
    }

    private static List<PW_Survey_Response__c> responses() {
        return [
            SELECT
                PW_Contact__c,
                PW_Booking__c,
                PW_Registration__c,
                PW_Program__c,
                PW_Event__c,
                PW_Lead_Contact__c,
                PW_Rating__c,
                PW_Comments__c,
                PW_Anonymous__c,
                PW_Submitted_On__c
            FROM PW_Survey_Response__c
            WITH SYSTEM_MODE
            ORDER BY CreatedDate
            LIMIT 50
        ];
    }
}
