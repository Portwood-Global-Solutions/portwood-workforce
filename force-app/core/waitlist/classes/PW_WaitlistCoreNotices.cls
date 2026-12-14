/**
 * What a waitlist promotion tells the world, for `PW_WaitlistCoreService`: one
 * PW_Assignment_Changed__e (Change "Promoted") per promotion, a PW_Waitlist_Promoted email to each
 * promoted person, and a PW_Waitlist_Skipped email to each skipped person not told before on that
 * shift. A failed send is logged to PW_ErrorLog and never undoes a promotion.
 */
public inherited sharing class PW_WaitlistCoreNotices {
    private static final String SOURCE = 'PW_WaitlistCoreNotices';

    @TestVisible
    private static List<PW_Assignment_Changed__e> lastPublished = new List<PW_Assignment_Changed__e>();

    private final PW_WaitlistCorePass pass;
    private String manageLink = '';

    /**
     * Builds the notices for a pass.
     * @param pass the promotion pass, after it ran
     */
    public PW_WaitlistCoreNotices(PW_WaitlistCorePass pass) {
        this.pass = pass;
    }

    /**
     * Publishes the events and queues the emails for the people promoted and skipped.
     */
    public void sendAll() {
        sendFor(untold());
    }

    /**
     * Publishes the events and queues the emails for the people promoted; staff picks skip nobody.
     */
    public void sendPromoted() {
        sendFor(new List<PW_Assignment__c>());
    }

    private void sendFor(List<PW_Assignment__c> toTell) {
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        List<PW_Assignment_Changed__e> events = new List<PW_Assignment_Changed__e>();
        if (!pass.promoted.isEmpty()) {
            String base = PW_MagicLinkService.portalBaseUrl();
            manageLink = String.isBlank(base) ? '' : base.removeEnd('/') + '/#/shifts';
        }
        for (PW_Assignment__c row : pass.promoted) {
            events.add(promotedEvent(row));
            sends.add(message(row, PW_WaitlistCoreService.PROMOTED_TEMPLATE));
        }
        for (PW_Assignment__c row : toTell) {
            sends.add(message(row, PW_WaitlistCoreService.SKIPPED_TEMPLATE));
        }
        publish(events);
        deliver(sends);
    }

    private List<PW_Assignment__c> untold() {
        Set<String> ids = new Set<String>();
        for (PW_Assignment__c row : pass.skipped) {
            ids.add(String.valueOf(row.Id));
        }
        Set<String> told = ids.isEmpty() ? new Set<String>() : PW_WaitlistCoreSystem.alreadyToldSkipped(ids);
        List<PW_Assignment__c> toTell = new List<PW_Assignment__c>();
        for (PW_Assignment__c row : pass.skipped) {
            if (!told.contains(String.valueOf(row.Id))) {
                toTell.add(row);
            }
        }
        return toTell;
    }

    private PW_Assignment_Changed__e promotedEvent(PW_Assignment__c row) {
        return new PW_Assignment_Changed__e(
            PW_Record_Id__c = row.Id,
            PW_Shift_Id__c = row.PW_Shift__c,
            PW_Contact_Id__c = row.PW_Contact__c,
            PW_Change_Type__c = 'Promoted',
            PW_Old_Status__c = PW_WaitlistCoreService.WAITLISTED,
            PW_New_Status__c = PW_WaitlistCoreService.CONFIRMED
        );
    }

    private PW_TemplatedSendDto message(PW_Assignment__c row, String templateKey) {
        PW_Shift__c shift = pass.shifts.get(row.PW_Shift__c);
        PW_TemplatedSendDto out = new PW_TemplatedSendDto();
        out.contactId = row.PW_Contact__c;
        out.templateKey = templateKey;
        out.relatedRecordId = row.Id;
        out.mergeValues = new Map<String, String>{
            'shiftName' => shift.Name,
            'shiftStart' => shift.PW_Start__c.format()
        };
        if (templateKey == PW_WaitlistCoreService.SKIPPED_TEMPLATE) {
            out.mergeValues.put('reason', PW_Exception.labelText(pass.reasons.get(row.Id)));
        } else {
            out.mergeValues.put('locationName', shift.PW_Location__r?.Name ?? '');
            out.mergeValues.put('manageLink', manageLink);
        }
        return out;
    }

    private void publish(List<PW_Assignment_Changed__e> events) {
        if (!events.isEmpty()) {
            EventBus.publish(events);
            lastPublished = events;
        }
    }

    private void deliver(List<PW_TemplatedSendDto> sends) {
        if (sends.isEmpty()) {
            return;
        }
        try {
            PW_MessagingServices.sends().sendTemplated(sends);
        } catch (Exception error) {
            PW_ErrorLog.log(SOURCE, error);
        }
    }
}
