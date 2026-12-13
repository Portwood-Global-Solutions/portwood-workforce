/**
 * Emails for the Calendar part of the ShiftGeneration service: builds PW_Shift_Changed,
 * PW_Shift_Cancelled, and PW_Location_Closed sends and hands them to Messaging.sendTemplated.
 */
public with sharing class PW_ShiftGenerationCalendarNotices {
    private String portalLink;
    private String templateKey;

    /**
     * Sends PW_Shift_Changed to the people booked on shifts whose time or place changed.
     * @param before the shifts before the change, with their active bookings
     * @param after the changed shifts as the calendar shows them
     * @param movedIds the shifts whose time or place changed
     */
    public void shiftsChanged(List<PW_Shift__c> before, List<PW_ShiftViewDto> after, Set<Id> movedIds) {
        templateKey = 'PW_Shift_Changed';
        Map<Id, PW_Shift__c> beforeById = new Map<Id, PW_Shift__c>(before);
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (PW_ShiftViewDto view : after) {
            if (movedIds.contains(view.shiftId)) {
                Map<String, String> values = new Map<String, String>{
                    'shiftName' => view.roleName,
                    'shiftStart' => view.startsAt.format(),
                    'locationName' => view.locationName ?? '',
                    'manageLink' => link()
                };
                sends.addAll(toBooked(beforeById.get(view.shiftId), values));
            }
        }
        send(sends);
    }

    /**
     * Sends PW_Shift_Cancelled to the people booked on cancelled shifts.
     * @param shifts the cancelled shifts, with their active bookings
     * @param reason why
     * @param offered the open shift offered for each role, if any
     * @return how many emails were sent
     */
    public Integer shiftsCancelled(List<PW_Shift__c> shifts, String reason, Map<Id, PW_Shift__c> offered) {
        templateKey = 'PW_Shift_Cancelled';
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (PW_Shift__c shift : shifts) {
            Map<String, String> values = new Map<String, String>{
                'shiftName' => shift.PW_Role__r.Name,
                'shiftStart' => shift.PW_Start__c.format(),
                'reason' => reason,
                'findLink' => link() + offerOf(offered.get(shift.PW_Role__c))
            };
            sends.addAll(toBooked(shift, values));
        }
        return send(sends);
    }

    /**
     * Sends PW_Location_Closed to the people booked on the cancelled shifts.
     * @param shifts the cancelled shifts, with their active bookings
     * @param values locationName, closedOn, and reason; findLink is added
     * @return how many emails were sent
     */
    public Integer locationClosed(List<PW_Shift__c> shifts, Map<String, String> values) {
        templateKey = 'PW_Location_Closed';
        values.put('findLink', link());
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (PW_Shift__c shift : shifts) {
            sends.addAll(toBooked(shift, values));
        }
        return send(sends);
    }

    /**
     * Sends PW_Location_Closed to the registrants of the cancelled events.
     * @param contactIds the registrants
     * @param locationId the closed location
     * @param values locationName, closedOn, reason, and findLink
     * @return how many emails were sent
     */
    public Integer toAttendees(Set<Id> contactIds, Id locationId, Map<String, String> values) {
        templateKey = 'PW_Location_Closed';
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (Id contactId : contactIds) {
            sends.add(sendTo(contactId, locationId, values));
        }
        return send(sends);
    }

    private String offerOf(PW_Shift__c other) {
        return other == null ? '' : '?shift=' + other.Id;
    }

    private List<PW_TemplatedSendDto> toBooked(PW_Shift__c shift, Map<String, String> values) {
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (PW_Assignment__c booking : shift.PW_Assignments__r) {
            sends.add(sendTo(booking.PW_Contact__c, shift.Id, values));
        }
        return sends;
    }

    private PW_TemplatedSendDto sendTo(Id contactId, Id relatedId, Map<String, String> values) {
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.contactId = contactId;
        send.templateKey = templateKey;
        send.relatedRecordId = relatedId;
        send.mergeValues = values.clone();
        return send;
    }

    private String link() {
        portalLink = portalLink ?? PW_PortalAddress.baseUrl() ?? '';
        return portalLink;
    }

    private Integer send(List<PW_TemplatedSendDto> sends) {
        if (!sends.isEmpty()) {
            PW_MessagingServices.sends().sendTemplated(sends);
        }
        return sends.size();
    }
}
