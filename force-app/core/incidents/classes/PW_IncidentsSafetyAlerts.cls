/**
 * Tells the safety contacts about incidents (INC-001): the active users in the Safety Officer
 * permission set group and the Safety Inbox address in Portwood Settings. Each incident is one
 * PW_Incident_Alert email per contact, sent through Messaging.sendTemplated, and one in-app
 * notification (type PW_Safety_Alert) for the users when the org has that type.
 */
public inherited sharing class PW_IncidentsSafetyAlerts {
    /** The email template key. */
    public static final String TEMPLATE = 'PW_Incident_Alert';
    /** The label key when nobody gets incident alerts. */
    public static final String LABEL_NO_SAFETY_CONTACT = 'PW_Error_Inc_No_Safety_Contact';
    private static final String SETTINGS_RECORD = 'Default';
    private static final Integer SENDS_PER_CALL = 200;
    private static final String WHEN_FORMAT = 'EEE, MMM d, h:mm a';
    private static final String SEPARATOR = ' · ';

    @TestVisible
    private static PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);

    /**
     * Tells every safety contact about each incident.
     * @param incidents the incidents, read through PW_IncidentsSafetySystem.incidentsForAlert
     * @return how many people were told; 0 when there are no incidents
     * @throws PW_Exception when nobody gets incident alerts
     */
    public static Integer tell(List<PW_Incident__c> incidents) {
        if (incidents.isEmpty()) {
            return 0;
        }
        Set<Id> officerIds = PW_IncidentsSafetySystem.safetyOfficerIds();
        String inbox = PW_IncidentsSafetyChecks.blankToNull(settings?.PW_Safety_Email__c);
        if (officerIds.isEmpty() && inbox == null) {
            throw new PW_Exception('No active safety officer and no Safety Inbox')
                .withLabelKey(LABEL_NO_SAFETY_CONTACT);
        }
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        List<String> recipients = new List<String>();
        for (PW_Incident__c incident : incidents) {
            Map<String, String> values = mergeValues(incident);
            for (Id userId : officerIds) {
                PW_TemplatedSendDto send = send(incident.Id, values);
                send.userId = userId;
                sends.add(send);
                recipients.add(userId);
            }
            if (inbox != null) {
                PW_TemplatedSendDto send = send(incident.Id, values);
                send.emailAddress = inbox;
                sends.add(send);
                recipients.add(inbox.toLowerCase());
            }
        }
        Set<String> told = emailed(sends, recipients);
        told.addAll(notifyInApp(incidents, officerIds));
        return told.size();
    }

    /**
     * The template's merge values for one incident: kind, level, place, when, who, and link.
     * @param incident the incident
     * @return the values
     */
    @TestVisible
    private static Map<String, String> mergeValues(PW_Incident__c incident) {
        String zone = settings?.PW_Default_Time_Zone__c ?? UserInfo.getTimeZone().getID();
        return new Map<String, String>{
            'kind' => incident.PW_Incident_Type__c,
            'level' => incident.PW_Severity__c,
            'place' => place(incident),
            'when' => incident.PW_Occurred_At__c?.format(WHEN_FORMAT, zone),
            'who' => incident.PW_Reported_By__r?.Name ?? incident.CreatedBy?.Name,
            'link' => URL.getOrgDomainUrl().toExternalForm() +
            '/' +
            incident.Id
        };
    }

    private static String place(PW_Incident__c incident) {
        List<String> parts = new List<String>();
        addIfSet(parts, incident.PW_Shift__r?.Name ?? incident.PW_Event__r?.Name);
        addIfSet(parts, incident.PW_Location__r?.Name ?? incident.PW_Shift__r?.PW_Location__r?.Name);
        return String.join(parts, ', ');
    }

    private static void addIfSet(List<String> parts, String value) {
        if (String.isNotBlank(value)) {
            parts.add(value);
        }
    }

    private static PW_TemplatedSendDto send(Id incidentId, Map<String, String> values) {
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.templateKey = TEMPLATE;
        send.relatedRecordId = incidentId;
        send.mergeValues = values.clone();
        return send;
    }

    private static Set<String> emailed(List<PW_TemplatedSendDto> sends, List<String> recipients) {
        Set<String> told = new Set<String>();
        for (Integer first = 0; first < sends.size(); first += SENDS_PER_CALL) {
            List<PW_TemplatedSendDto> batch = new List<PW_TemplatedSendDto>();
            for (Integer i = first; i < Math.min(first + SENDS_PER_CALL, sends.size()); i++) {
                batch.add(sends[i]);
            }
            List<PW_RecordResultDto> results = PW_MessagingServices.sends().sendTemplated(batch);
            for (Integer i = 0; i < results.size(); i++) {
                if (results[i]?.success == true) {
                    told.add(recipients[first + i]);
                }
            }
        }
        return told;
    }

    private static Set<String> notifyInApp(List<PW_Incident__c> incidents, Set<Id> officerIds) {
        Id typeId = officerIds.isEmpty() ? null : PW_IncidentsSafetySystem.alertTypeId();
        if (typeId == null) {
            return new Set<String>();
        }
        Set<String> userIds = new Set<String>();
        for (Id userId : officerIds) {
            userIds.add(userId);
        }
        for (PW_Incident__c incident : incidents) {
            Map<String, String> values = mergeValues(incident);
            Messaging.CustomNotification note = new Messaging.CustomNotification();
            note.setNotificationTypeId(typeId);
            note.setTargetId(incident.Id);
            note.setTitle(
                Label.PW_Email_Incident_Alert_Subject.replace('{kind}', values.get('kind'))
                    .replace('{level}', values.get('level'))
            );
            note.setBody(String.join(new List<String>{ values.get('place'), values.get('when') }, SEPARATOR));
            note.send(userIds);
        }
        return userIds;
    }
}
