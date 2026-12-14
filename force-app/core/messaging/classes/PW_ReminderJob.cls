/**
 * Sends shift and event reminders each hour: `Messaging.sendReminders` logs one reminder per
 * booking or registration whose lead time has come, through `Messaging.sendTemplated`.
 *
 * Each reminder carries one-click Confirm and Cancel links (MSG-011): one secret per booking, sent
 * only in the email. The reminder's Message keeps just the secret's digest (Link Digest) and Link
 * Expires On, the shift or event start; PW_MessagingPreferencesService.applyOneClick reads them.
 *
 * Reminders Sent on an Assignment or Registration and the link fields on a Message are managed by
 * Portwood and read-only for every user, so `saveRemindersSent` writes them in system mode. It
 * writes only those fields, only on the records whose reminder Messaging accepted.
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
    private static final String CONFIRM = 'Confirm';
    private static final String CANCEL = 'Cancel';
    // Per template: the person field, the shift or event, its merge key, and its portal page.
    private static final Map<String, List<String>> SHAPE_BY_TEMPLATE = new Map<String, List<String>>{
        SHIFT_REMINDER => new List<String>{ 'PW_Contact__c', 'PW_Shift__r', 'shift', '#/schedule' },
        EVENT_REMINDER => new List<String>{ 'PW_Registrant__c', 'PW_Event__r', 'event', '#/events' }
    };

    // Tests have no portal site, so they name the address the links use.
    @TestVisible
    private static String oneClickBaseOverride;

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
     * Saves how many reminders each booking or registration has had, and each reminder's link
     * digest and expiry, in one save.
     * @param records Assignments and Registrations with only Id and Reminders Sent set, then
     *     Messages with only Id, Link Digest, and Link Expires On set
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
        // Per send, in order: the one-click secret (null without a portal address) and its expiry.
        private final List<String> secrets = new List<String>();
        private final List<Datetime> expiries = new List<Datetime>();
        private Boolean linkBaseRead = false;
        private String linkBase;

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
            addOneClickLinks(reminder.mergeValues, startsAt);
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
            List<SObject> links = new List<SObject>();
            for (Integer i = 0; i < results.size(); i++) {
                if (results[i].success) {
                    done.add(marks[i]);
                    addLinkDigest(links, results[i].recordId, i);
                }
            }
            Integer sent = done.size();
            // One save: the bookings first, then the Messages, so each type is one chunk.
            done.addAll(links);
            saveRemindersSent(done);
            return sent;
        }

        private void addOneClickLinks(Map<String, String> mergeValues, Datetime startsAt) {
            String base = oneClickBase();
            String secret = base == null ? null : PW_Digest.randomUrlValue();
            mergeValues.put(
                'confirmLink',
                secret == null ? '' : PW_MessagingPreferencesService.oneClickLink(base, secret, CONFIRM)
            );
            mergeValues.put(
                'cancelLink',
                secret == null ? '' : PW_MessagingPreferencesService.oneClickLink(base, secret, CANCEL)
            );
            secrets.add(secret);
            expiries.add(startsAt);
        }

        private void addLinkDigest(List<SObject> links, Id messageId, Integer index) {
            if (secrets[index] != null && messageId?.getSObjectType() == PW_Message__c.SObjectType) {
                links.add(
                    new PW_Message__c(
                        Id = messageId,
                        PW_Link_Digest__c = PW_MessagingPreferencesService.linkDigest(secrets[index]),
                        PW_Link_Expires_On__c = expiries[index]
                    )
                );
            }
        }

        // The checked portal address (RT-08), read once a pass; with none, reminders carry no links.
        private String oneClickBase() {
            if (!linkBaseRead) {
                linkBase = oneClickBaseOverride ?? PW_PortalAddress.baseUrl();
                linkBaseRead = true;
            }
            return String.isBlank(linkBase) ? null : linkBase;
        }

        private Integer due(Datetime startsAt, Decimal alreadySent, Decimal ownLeadHours) {
            Decimal hoursLeft = (startsAt.getTime() - asOf.getTime()) / MILLIS_PER_HOUR;
            Decimal firstLead = ownLeadHours ?? firstHours;
            Integer level = hoursLeft <= secondHours ? 2 : (hoursLeft <= firstLead ? 1 : 0);
            return level > (alreadySent ?? 0) ? level : 0;
        }
    }
}
