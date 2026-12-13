/**
 * The Surveys part of the Incidents service (INC-002): the short survey after a shift or event,
 * the satisfaction report per program or lead, and the hourly survey invites.
 *
 * Volunteers list and answer surveys from the portal, so those reads and writes go through
 * PW_IncidentsSurveysSystem and are limited to the signed-in Contact's own completed shifts and
 * attended events; any other Id answers PW_Error_Not_Found. The satisfaction report runs as the
 * caller. Invites are sent by PW_IncidentsSurveysInvites.
 */
public inherited sharing class PW_IncidentsSurveysService implements PW_IIncidentsSurveysService {
    private static final String SUBJECT_SHIFT = 'Shift';
    private static final String SUBJECT_EVENT = 'Event';
    private static final Integer COMMENT_MAX = 2000;
    private static final Set<Integer> RATINGS = new Set<Integer>{ 1, 2, 3, 4, 5 };
    private static final Set<String> GROUPINGS = new Set<String>{
        PW_IncidentsSurveysScores.BY_PROGRAM,
        PW_IncidentsSurveysScores.BY_LEAD
    };
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_BAD_RATING = 'PW_Error_Inc_Bad_Rating';
    private static final String LABEL_ALREADY_ANSWERED = 'PW_Error_Inc_Already_Answered';

    /**
     * Surveys waiting for the signed-in volunteer: shifts they completed and events they attended
     * in the last week that they have not rated.
     * @param identity the resolved portal identity
     * @return the surveys, newest first
     */
    public List<PW_SurveyPromptDto> listMySurveys(PW_Identity identity) {
        Id contactId = selfContact(identity);
        Datetime now = Datetime.now();
        Datetime since = now.addDays(-PW_IncidentsSurveysSystem.DAYS_OPEN);
        List<PW_Assignment__c> shifts = PW_IncidentsSurveysSystem.completedAssignments(contactId, since, now);
        List<PW_Registration__c> events = PW_IncidentsSurveysSystem.attendedRegistrations(contactId, since, now);
        Set<Id> done = PW_IncidentsSurveysSystem.answeredSubjects(contactId);
        List<PW_SurveyPromptDto> prompts = new List<PW_SurveyPromptDto>();
        for (PW_Assignment__c served : shifts) {
            if (done.add(served.PW_Shift__c)) {
                prompts.add(prompt(served.PW_Shift__c, SUBJECT_SHIFT, served.PW_Shift__r));
            }
        }
        for (PW_Registration__c came : events) {
            if (done.add(came.PW_Event__c)) {
                prompts.add(prompt(came.PW_Event__c, SUBJECT_EVENT, came.PW_Event__r));
            }
        }
        return prompts;
    }

    /**
     * Saves the signed-in volunteer's rating for a shift they completed or an event they attended.
     * @param identity the resolved portal identity
     * @param input the rating, comment, and whether to hide their name
     * @return accepted
     */
    public PW_SubmitResultDto submitSurvey(PW_Identity identity, PW_SurveyInputDto input) {
        Id contactId = selfContact(identity);
        if (input?.subjectId == null || input.comment?.length() > COMMENT_MAX) {
            throw PW_IncidentsSafetyChecks.invalid('A survey needs a shift or event and a short comment');
        }
        if (!RATINGS.contains(input.rating)) {
            throw PW_Exception.validation(LABEL_BAD_RATING, 'The rating is not 1 to 5');
        }
        PW_Survey_Response__c response = servedSubject(contactId, input.subjectId);
        if (PW_IncidentsSurveysSystem.answered(contactId, response.PW_Booking__c ?? response.PW_Registration__c)) {
            throw PW_Exception.validation(LABEL_ALREADY_ANSWERED, 'This survey was answered');
        }
        response.PW_Contact__c = contactId;
        response.PW_Rating__c = input.rating;
        response.PW_Comments__c = PW_IncidentsSafetyChecks.blankToNull(input.comment);
        response.PW_Anonymous__c = input.anonymous == true;
        response.PW_Submitted_On__c = Datetime.now();
        PW_IncidentsSurveysSystem.insertResponses(new List<PW_Survey_Response__c>{ response });
        PW_SubmitResultDto result = new PW_SubmitResultDto();
        result.accepted = true;
        return result;
    }

    /**
     * Average ratings per program or lead in a date range, small groups hidden.
     * @param query the range, the grouping, and the programs to count (none means all)
     * @return one row per program or lead, sorted by name
     */
    public List<PW_SatisfactionRowDto> getSatisfaction(PW_SatisfactionQueryDto query) {
        if (!Schema.SObjectType.PW_Survey_Response__c.isAccessible()) {
            throw PW_Exception.notAuthorized('The caller cannot read survey answers');
        }
        PW_DateRangeDto range = query?.range;
        if (range?.startDate == null || range.endDate == null || !GROUPINGS.contains(query.groupBy)) {
            throw PW_IncidentsSafetyChecks.invalid('A satisfaction report needs a date range and a grouping');
        }
        return PW_IncidentsSurveysScores.rows(
            query,
            PW_IncidentsSafetyChecks.rangeStart(range),
            PW_IncidentsSafetyChecks.rangeEnd(range)
        );
    }

    /**
     * Emails the survey link (template PW_Survey_Invite) once to each person who completed a shift
     * or attended an event that ended in the last 3 days. See PW_IncidentsSurveysInvites.send.
     * @param asOf the time the invites go out; null means now
     * @return how many invites were sent
     */
    public Integer sendSurveyInvites(Datetime asOf) {
        return PW_IncidentsSurveysInvites.send(asOf ?? Datetime.now());
    }

    private static Id selfContact(PW_Identity identity) {
        if (identity?.hasScope(PW_Identity.SCOPE_SELF) != true) {
            throw PW_Exception.notAuthorized('The session lacks the self scope');
        }
        return identity.contactId;
    }

    /**
     * A new answer tied to the shift the person completed or the event they attended.
     * @param contactId the signed-in person
     * @param subjectId the Shift or Event the client named
     * @return the answer, with its assignment or registration, program, event, and lead
     */
    private static PW_Survey_Response__c servedSubject(Id contactId, Id subjectId) {
        SObjectType kind = subjectId.getSobjectType();
        if (kind == PW_Shift__c.SObjectType) {
            PW_Assignment__c served = PW_IncidentsSurveysSystem.servedShift(contactId, subjectId);
            if (served != null) {
                return new PW_Survey_Response__c(
                    PW_Booking__c = served.Id,
                    PW_Program__c = served.PW_Shift__r.PW_Role__r.PW_Program__c,
                    PW_Event__c = served.PW_Shift__r.PW_Event__c,
                    PW_Lead_Contact__c = served.PW_Shift__r.PW_Lead_Contact__c
                );
            }
        } else if (kind == PW_Event__c.SObjectType) {
            PW_Registration__c came = PW_IncidentsSurveysSystem.attendedEvent(contactId, subjectId);
            if (came != null) {
                return new PW_Survey_Response__c(
                    PW_Registration__c = came.Id,
                    PW_Program__c = came.PW_Event__r.PW_Program__c,
                    PW_Event__c = came.PW_Event__c
                );
            }
        }
        throw new PW_Exception('No completed shift or attended event of this person has this Id')
            .withLabelKey(LABEL_NOT_FOUND);
    }

    private static PW_SurveyPromptDto prompt(Id subjectId, String kind, SObject subject) {
        PW_SurveyPromptDto dto = new PW_SurveyPromptDto();
        dto.subjectId = subjectId;
        dto.subjectKind = kind;
        dto.subjectName = (String) subject.get('Name');
        dto.servedOn = ((Datetime) subject.get('PW_End__c'))?.date();
        return dto;
    }
}
