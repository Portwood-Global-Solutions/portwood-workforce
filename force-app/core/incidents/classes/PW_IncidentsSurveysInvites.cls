/**
 * The survey invites of the Surveys part (INC-002), split from PW_IncidentsSurveysService to keep
 * it small. Reads and stamps every finished shift and event through PW_IncidentsSurveysSystem.
 */
public inherited sharing class PW_IncidentsSurveysInvites {
    /** The most invites one call sends; the hourly job runs again when a call is full. */
    public static final Integer MAX_INVITES = 200;
    /** Messaging's answer for a person who can never get the email (no address, opted out). */
    public static final String LABEL_NO_RECIPIENT = 'PW_Error_Msg_No_Recipients';
    private static final String TEMPLATE = 'PW_Survey_Invite';
    private static final String DAY_FORMAT = 'EEEE, MMMM d';
    private static Boolean moreInvitesLeft = false;

    /**
     * Emails the survey link once to each person who completed a shift or attended an event that
     * ended in the last PW_IncidentsSurveysSystem.INVITE_DAYS days, at most MAX_INVITES a call,
     * oldest first. Survey Sent On is stamped on rows whose email went (or was held to send later)
     * and on rows that can never get one (no address, opted out). A row whose send failed, such as
     * past the daily limit, stays unstamped and is tried again until its shift or event is too old.
     * @param sentOn the time the invites go out
     * @return how many invites were sent
     */
    public static Integer send(Datetime sentOn) {
        moreInvitesLeft = false;
        List<SObject> rows = due(sentOn);
        if (rows.isEmpty()) {
            return 0;
        }
        Invites invites = new Invites();
        for (SObject row : rows) {
            invites.add(row);
            row.put('PW_Survey_Sent_On__c', sentOn);
        }
        List<PW_RecordResultDto> results = PW_MessagingServices.sends().sendTemplated(invites.sends);
        Integer stamped = stampSettled(rows, results);
        moreInvitesLeft = rows.size() == MAX_INVITES && stamped > 0;
        Integer sent = 0;
        for (PW_RecordResultDto result : results) {
            sent += result?.success == true ? 1 : 0;
        }
        return sent;
    }

    // The rows to invite: assignments first, then registrations, at most MAX_INVITES in all.
    private static List<SObject> due(Datetime sentOn) {
        List<SObject> rows = new List<SObject>();
        rows.addAll(PW_IncidentsSurveysSystem.dueAssignments(sentOn, MAX_INVITES));
        Integer room = MAX_INVITES - rows.size();
        if (room > 0) {
            rows.addAll(PW_IncidentsSurveysSystem.dueRegistrations(sentOn, room));
        }
        return rows;
    }

    // Stamps the rows whose send went, or can never go, so they are not tried again.
    private static Integer stampSettled(List<SObject> rows, List<PW_RecordResultDto> results) {
        List<SObject> stamped = new List<SObject>();
        for (Integer index = 0; index < rows.size(); index++) {
            if (settled(index < results.size() ? results[index] : null)) {
                stamped.add(rows[index]);
            }
        }
        if (!stamped.isEmpty()) {
            PW_IncidentsSurveysSystem.stampSent(stamped);
        }
        return stamped.size();
    }

    // A send that went, or one that can never go, is not tried again.
    private static Boolean settled(PW_RecordResultDto result) {
        return result?.success == true || result?.errorKey == LABEL_NO_RECIPIENT;
    }

    /**
     * Whether this transaction's last call was full and got somewhere, so more invites may be
     * waiting. PW_SurveyInviteJob runs again while it is true.
     * @return true when another call may find more rows
     */
    public static Boolean invitesLeft() {
        return moreInvitesLeft;
    }

    /** The survey invites of one call, sharing one portal link and time zone. */
    private class Invites {
        final List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        final String link = (PW_PortalAddress.baseUrl() ?? '').removeEnd('/') + '/#/surveys';
        final String zone = PW_Settings__mdt.getInstance('Default')?.PW_Default_Time_Zone__c ??
            UserInfo.getTimeZone().getID();

        void add(SObject row) {
            Boolean shift = row instanceof PW_Assignment__c;
            Id contactId = (Id) row.get(shift ? 'PW_Contact__c' : 'PW_Registrant__c');
            Id subjectId = (Id) row.get(shift ? 'PW_Shift__c' : 'PW_Event__c');
            SObject subject = row.getSObject(shift ? 'PW_Shift__r' : 'PW_Event__r');
            PW_TemplatedSendDto send = new PW_TemplatedSendDto();
            send.contactId = contactId;
            send.templateKey = TEMPLATE;
            send.relatedRecordId = subjectId;
            send.mergeValues = new Map<String, String>{
                'what' => (String) subject.get('Name'),
                'day' => ((Datetime) subject.get('PW_End__c'))?.format(DAY_FORMAT, zone),
                'link' => link
            };
            sends.add(send);
        }
    }
}
