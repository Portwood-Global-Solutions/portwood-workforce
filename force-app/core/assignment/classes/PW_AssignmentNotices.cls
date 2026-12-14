/**
 * The emails and waitlist fills a booking change needs, for every way of booking. They run in
 * NoticeJob after the change commits, so a slow or failed email never undoes a booking.
 */
public inherited sharing class PW_AssignmentNotices {
    private static final Integer MAX_SHIFTS_TO_FILL = 50;
    private final List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
    private final Set<Id> shiftsToFill = new Set<Id>();

    /**
     * Adds the confirmation or waitlist email for a new booking.
     * @param shift the shift, read with its role and place
     * @param answer the booking's result
     * @param notify Email to send it, else None
     */
    public void booked(PW_Shift__c shift, PW_AssignmentResultDto answer, String notify) {
        if (notify != PW_AssignmentBooking.NOTIFY_EMAIL) {
            return;
        }
        Map<String, String> values = shiftValues(shift);
        values.put('locationName', new PW_AssignmentViews.Place(shift).name);
        values.put(PW_AssignmentBooking.MANAGE_LINK, null);
        String template = 'PW_Shift_Confirmation';
        if (answer.status == PW_AssignmentBooking.WAITLISTED) {
            template = 'PW_Waitlist_Joined';
            values.put('position', String.valueOf(answer.waitlistPosition));
        }
        sends.add(send(answer, template, values));
    }

    /**
     * Adds what a cancelled booking needs: the email, and a waitlist fill when it held a spot.
     * @param row the booking, read with its shift, before its status changes
     * @param notify Email to email the person, else None
     * @param oldStatus the status before the cancel
     */
    public void cancelled(PW_Assignment__c row, String notify, String oldStatus) {
        if (notify == PW_AssignmentBooking.NOTIFY_EMAIL && row.PW_Contact__c != null) {
            Map<String, String> values = shiftValues(row.PW_Shift__r);
            values.put(PW_AssignmentBooking.FIND_LINK, null);
            sends.add(send(PW_AssignmentBooking.resultOf(row), 'PW_Booking_Cancelled', values));
        }
        if (PW_AssignmentBooking.HOLDS_A_SPOT.contains(oldStatus)) {
            shiftsToFill.add(row.PW_Shift__c);
        }
    }

    /**
     * Queues the job when there is anything to do, or runs it now when no job can be queued.
     */
    public void enqueue() {
        if (sends.isEmpty() && shiftsToFill.isEmpty()) {
            return;
        }
        NoticeJob job = new NoticeJob(sends, shiftsToFill);
        if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(job);
        } else {
            job.execute(null);
        }
    }

    private PW_TemplatedSendDto send(PW_AssignmentResultDto answer, String template, Map<String, String> values) {
        PW_TemplatedSendDto email = new PW_TemplatedSendDto();
        email.contactId = answer.contactId;
        email.relatedRecordId = answer.assignmentId;
        email.templateKey = template;
        email.mergeValues = values;
        return email;
    }

    private Map<String, String> shiftValues(PW_Shift__c shift) {
        String zone = new PW_AssignmentViews.Place(shift).timeZone;
        if (String.isBlank(zone)) {
            PW_Settings__mdt settings = PW_Settings__mdt.getInstance('Default');
            zone = String.isBlank(settings?.PW_Default_Time_Zone__c)
                ? UserInfo.getTimeZone().getID()
                : settings.PW_Default_Time_Zone__c;
        }
        return new Map<String, String>{
            'shiftName' => shift.Name,
            'shiftStart' => shift.PW_Start__c?.format('EEE, MMM d, h:mm a', zone)
        };
    }

    /**
     * Runs after a booking change commits: sends its emails through Messaging.sendTemplated, with
     * the portal links filled in, and fills freed spots through Waitlist.promoteNext. A failure is
     * logged to PW_ErrorLog; the booking change stands.
     */
    public inherited sharing class NoticeJob implements Queueable {
        private final List<PW_TemplatedSendDto> sends;
        private final List<Id> shiftsToFill;

        /**
         * Builds the job.
         * @param sends the emails, with blank link merge values to fill
         * @param shiftsToFill the shifts with a freed spot
         */
        public NoticeJob(List<PW_TemplatedSendDto> sends, Set<Id> shiftsToFill) {
            this.sends = sends;
            this.shiftsToFill = new List<Id>(shiftsToFill);
        }

        /**
         * Sends the emails and fills the spots.
         * @param context the job context, or null when run inline
         */
        public void execute(QueueableContext context) {
            if (context != null) {
                System.attachFinalizer(new PW_JobFinalizer('PW_AssignmentNotices.NoticeJob'));
            }
            try {
                if (!sends.isEmpty()) {
                    fillLinks();
                    PW_MessagingServices.sends().sendTemplated(sends);
                }
                fill();
            } catch (Exception error) {
                PW_ErrorLog.log('PW_AssignmentNotices.NoticeJob', error);
            }
        }

        // Hands freed spots to the waitlist, at most 50 shifts a promoteNext call (A21).
        private void fill() {
            List<Id> batch = new List<Id>();
            for (Id shiftId : shiftsToFill) {
                batch.add(shiftId);
                if (batch.size() == MAX_SHIFTS_TO_FILL) {
                    PW_WaitlistServices.core().promoteNext(batch);
                    batch = new List<Id>();
                }
            }
            if (!batch.isEmpty()) {
                PW_WaitlistServices.core().promoteNext(batch);
            }
        }

        private void fillLinks() {
            String base = PW_PortalAddress.baseUrl();
            base = base == null ? '' : base.removeEnd('/');
            for (PW_TemplatedSendDto email : sends) {
                if (email.mergeValues.containsKey(PW_AssignmentBooking.MANAGE_LINK)) {
                    email.mergeValues.put(PW_AssignmentBooking.MANAGE_LINK, base + '/#/schedule');
                }
                if (email.mergeValues.containsKey(PW_AssignmentBooking.FIND_LINK)) {
                    email.mergeValues.put(PW_AssignmentBooking.FIND_LINK, base + '/#/shifts');
                }
            }
        }
    }
}
