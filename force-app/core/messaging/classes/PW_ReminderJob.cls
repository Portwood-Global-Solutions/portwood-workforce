/**
 * Sends shift and event reminders each hour: `Messaging.sendReminders` logs one reminder per
 * booking or registration whose lead time has come, through `Messaging.sendTemplated`.
 *
 * Reminders Sent on an Assignment or Registration is managed by Portwood and read-only for every
 * user, so `saveRemindersSent` writes it in system mode. It writes only that one field, only on
 * the records whose reminder Messaging accepted.
 */
public inherited sharing class PW_ReminderJob implements Schedulable, PW_JobCatalog.ScheduledJob {
    private static final String SOURCE = 'PW_ReminderJob';
    private static final Integer BATCH = 200;
    private static final Integer MOST_LEAD_HOURS = 168;
    private static final Decimal DEFAULT_FIRST_HOURS = 48;
    private static final Decimal DEFAULT_SECOND_HOURS = 3;
    private static final Decimal MILLIS_PER_HOUR = 3600000;
    private static final String REMINDERS_SENT = 'PW_Reminders_Sent__c';
    private static final String SHIFT_REMINDER = 'PW_Shift_Reminder';
    private static final String EVENT_REMINDER = 'PW_Event_Reminder';
    // Per template: the person field, the shift or event, its merge key, and its portal page.
    private static final Map<String, List<String>> SHAPE_BY_TEMPLATE = new Map<String, List<String>>{
        SHIFT_REMINDER => new List<String>{ 'PW_Contact__c', 'PW_Shift__r', 'shift', '#/schedule' },
        EVENT_REMINDER => new List<String>{ 'PW_Registrant__c', 'PW_Event__r', 'event', '#/events' }
    };

    /**
     * Runs at the top of every hour.
     * @return the cron expression
     */
    public String cronExpression() {
        return '0 0 * * * ?';
    }

    /**
     * Queues the reminders, so a failure is logged by the job finalizer.
     * @param context the schedulable context
     */
    public void execute(SchedulableContext context) {
        System.enqueueJob(new Run());
    }

    /**
     * Saves how many reminders each booking or registration has had.
     * @param records Assignments and Registrations with only Id and Reminders Sent set
     */
    public static void saveRemindersSent(List<SObject> records) {
        if (!records.isEmpty()) {
            Database.update(records, false, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * The queued work: sends the reminders that are due now.
     */
    public inherited sharing class Run implements Queueable {
        /**
         * Sends the reminders, with the job finalizer logging a failure.
         * @param context the queueable context
         */
        public void execute(QueueableContext context) {
            System.attachFinalizer(new PW_JobFinalizer(SOURCE));
            PW_MessagingServices.broadcasts().sendReminders(Datetime.now());
        }
    }

    /**
     * One pass of reminders at one moment: the first reminder at the person's own lead time (else
     * First Reminder in Portwood Settings), the second at Second Reminder. A booking that is
     * already inside the second window gets one reminder, not two.
     */
    public inherited sharing class Reminders {
        private final Datetime asOf;
        private final Decimal firstHours;
        private final Decimal secondHours;
        private final String zone;
        private final String portalUrl;
        private final List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        private final List<SObject> marks = new List<SObject>();

        /**
         * Reads Portwood Settings for one pass.
         * @param asOf the time to judge against
         */
        public Reminders(Datetime asOf) {
            PW_Settings__mdt settings = PW_Settings__mdt.getInstance('Default');
            this.asOf = asOf;
            firstHours = settings?.PW_First_Reminder_Hours__c ?? DEFAULT_FIRST_HOURS;
            secondHours = settings?.PW_Second_Reminder_Hours__c ?? DEFAULT_SECOND_HOURS;
            zone = String.isBlank(settings?.PW_Default_Time_Zone__c)
                ? UserInfo.getTimeZone().getID()
                : settings.PW_Default_Time_Zone__c;
            portalUrl = settings?.PW_Portal_Url__c ?? '';
        }

        /**
         * Logs the reminders that are due, at most 200, and saves Reminders Sent on each.
         * @return how many reminders were logged
         */
        public Integer send() {
            PW_MessagingBroadcastsSelector selector = new PW_MessagingBroadcastsSelector();
            Datetime horizon = asOf.addHours(MOST_LEAD_HOURS);
            List<PW_Assignment__c> bookings = selector.selectDueAssignments(asOf, horizon, BATCH);
            for (PW_Assignment__c booking : bookings) {
                consider(booking, SHIFT_REMINDER);
            }
            if (bookings.size() < BATCH) {
                for (
                    PW_Registration__c ticket : selector.selectDueRegistrations(asOf, horizon, BATCH - bookings.size())
                ) {
                    consider(ticket, EVENT_REMINDER);
                }
            }
            return deliver();
        }

        private void consider(SObject row, String templateKey) {
            List<String> shape = SHAPE_BY_TEMPLATE.get(templateKey);
            SObject happening = row.getSObject(shape[1]);
            Datetime startsAt = (Datetime) happening.get('PW_Start__c');
            Decimal ownLead = (Decimal) row.getSObject(shape[0].replace('__c', '__r')).get('PW_Reminder_Lead_Hours__c');
            Integer level = due(startsAt, (Decimal) row.get(REMINDERS_SENT), ownLead);
            if (level == 0) {
                return;
            }
            PW_TemplatedSendDto reminder = new PW_TemplatedSendDto();
            reminder.contactId = (Id) row.get(shape[0]);
            reminder.templateKey = templateKey;
            reminder.relatedRecordId = row.Id;
            reminder.mergeValues = new Map<String, String>{
                shape[2] => (String) happening.get('Name'),
                'when' => startsAt.format('EEE, MMM d, h:mm a', zone),
                'place' => (String) happening.getSObject('PW_Location__r')?.get('Name') ?? '',
                'link' => String.isBlank(portalUrl) ? '' : portalUrl + shape[3]
            };
            sends.add(reminder);
            SObject mark = row.getSObjectType().newSObject(row.Id);
            mark.put(REMINDERS_SENT, level);
            marks.add(mark);
        }

        private Integer deliver() {
            if (sends.isEmpty()) {
                return 0;
            }
            List<PW_RecordResultDto> results = PW_MessagingServices.sends().sendTemplated(sends);
            List<SObject> done = new List<SObject>();
            for (Integer i = 0; i < results.size(); i++) {
                if (results[i].success) {
                    done.add(marks[i]);
                }
            }
            saveRemindersSent(done);
            return done.size();
        }

        private Integer due(Datetime startsAt, Decimal alreadySent, Decimal ownLeadHours) {
            Decimal hoursLeft = (startsAt.getTime() - asOf.getTime()) / MILLIS_PER_HOUR;
            Decimal firstLead = ownLeadHours ?? firstHours;
            Integer level = hoursLeft <= secondHours ? 2 : (hoursLeft <= firstLead ? 1 : 0);
            return level > (alreadySent ?? 0) ? level : 0;
        }
    }
}
