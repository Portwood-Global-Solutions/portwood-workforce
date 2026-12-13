/**
 * The Broadcasts part of the Messaging service: who a message reaches, bulk messages a
 * coordinator can stop while they are held, and shift and event reminders.
 *
 * A bulk message saves a Bulk Send with Status Scheduled and Send At (now plus Bulk Send Wait, or
 * the chosen time), then logs one held Message per person through `Messaging.sendTemplated`.
 * `releaseHeldSends` sends them once Send At passes; `stopSend` stops them before then.
 *
 * A bulk send has a kind. Operational (a roster: the people on a shift, role, program, or event)
 * reaches everyone who can get email; News reaches only people who opted in to news email. A
 * blank kind is Operational for a roster and News otherwise, and Operational is refused for an
 * audience that is not a roster, so news never skips the opt-in.
 */
public with sharing class PW_MessagingBroadcastsService implements PW_IMessagingBroadcastsService {
    /** The most people one audience reaches. */
    public static final Integer MAX_AUDIENCE = 2000;
    /** Label key for an audience nobody in which can get email. */
    public static final String LABEL_NO_RECIPIENTS = 'PW_Error_Msg_No_Recipients';
    /** Label key for a bulk message without a subject or words. */
    public static final String LABEL_EMPTY_MESSAGE = 'PW_Error_Msg_Empty_Message';
    /** Label key for a Bulk Send that is no longer held. */
    public static final String LABEL_TOO_LATE = 'PW_Error_Msg_Too_Late_To_Stop';
    /** Label key for a Bulk Send that was not found. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';

    private static final String BULK_TEMPLATE = 'PW_Bulk_Message';
    private static final String STATUS_STOPPED = 'Stopped';
    private static final Integer SAMPLE_SIZE = 5;
    private static final Integer DEFAULT_WAIT_MINUTES = 5;
    private static final Integer NAME_MAX_LENGTH = 80;

    /** Overrides the time in tests. */
    @TestVisible
    private static Datetime nowOverride;

    /**
     * Counts who a message would reach, and who is skipped for opt-out or no email.
     * @param query the audience
     * @return the counts and up to five names
     * @throws PW_Exception PW_Error_Validation for an audience that is not complete
     */
    public PW_AudiencePreviewDto previewAudience(PW_AudienceQueryDto query) {
        return new Audience(query, now(), PW_MessagingBroadcastsSelector.kindFor(query, null)).preview();
    }

    /**
     * Saves a held Bulk Send and logs one held Message per person who can get it.
     * @param draft the Message volunteers wizard's answers
     * @return the Bulk Send, how many were queued and skipped, and when it can no longer be stopped
     * @throws PW_Exception PW_Error_Msg_Empty_Message, PW_Error_Msg_No_Recipients, or PW_Error_Validation
     */
    public PW_SendResultDto sendMessage(PW_MessageDraftDto draft) {
        String words = PW_MessagingBroadcastsSelector.checkedWords(draft);
        Datetime at = now();
        String kind = PW_MessagingBroadcastsSelector.kindFor(draft.audience, draft.kind);
        Audience audience = new Audience(draft.audience, at, kind);
        if (audience.reachable.isEmpty()) {
            throw PW_Exception.validation(LABEL_NO_RECIPIENTS, 'Nobody in the audience can get email');
        }
        PW_Broadcast__c bulkSend = newBulkSend(draft, audience, sendAtFor(draft.sendAt, at));
        bulkSend.PW_Kind__c = kind;
        Database.insert(bulkSend, AccessLevel.USER_MODE);
        Map<String, String> values = new Map<String, String>{ 'subject' => draft.subject, 'message' => words };
        return resultOf(bulkSend, queue(bulkSend.Id, audience.reachable, values), audience);
    }

    /**
     * Stops a held Bulk Send and its Messages.
     * @param batchId the Bulk Send
     * @return how many Messages were stopped
     * @throws PW_Exception PW_Error_Not_Found or PW_Error_Msg_Too_Late_To_Stop
     */
    public Integer stopSend(Id batchId) {
        PW_Broadcast__c bulkSend = batchId?.getSObjectType() == PW_Broadcast__c.SObjectType
            ? new PW_MessagingBroadcastsSelector().selectWithQueued(batchId)
            : null;
        if (bulkSend == null) {
            throw new PW_Exception('No such Bulk Send').withLabelKey(LABEL_NOT_FOUND);
        }
        if (bulkSend.PW_Status__c != PW_MessagingBroadcastsSelector.BULK_SCHEDULED) {
            throw new PW_Exception('The Bulk Send is ' + bulkSend.PW_Status__c).withLabelKey(LABEL_TOO_LATE);
        }
        List<PW_Message__c> held = bulkSend.PW_Messages__r;
        for (PW_Message__c message : held) {
            message.PW_Status__c = STATUS_STOPPED;
        }
        Database.update(new PW_Broadcast__c(Id = bulkSend.Id, PW_Status__c = STATUS_STOPPED), AccessLevel.USER_MODE);
        Database.update(held, AccessLevel.USER_MODE);
        return held.size();
    }

    /**
     * Lists the Bulk Sends that are held and can still be stopped, soonest first.
     * @return one entry per held Bulk Send
     */
    public List<PW_PendingSendDto> listPendingSends() {
        List<PW_PendingSendDto> pending = new List<PW_PendingSendDto>();
        for (PW_Broadcast__c bulkSend : new PW_MessagingBroadcastsSelector().selectPending()) {
            PW_PendingSendDto entry = new PW_PendingSendDto();
            entry.batchId = bulkSend.Id;
            entry.subject = bulkSend.PW_Subject__c;
            entry.kind = bulkSend.PW_Kind__c;
            entry.recipients = (bulkSend.PW_Recipient_Count__c ?? 0).intValue();
            entry.createdByName = bulkSend.CreatedBy?.Name;
            entry.sendsAt = bulkSend.PW_Send_At__c;
            pending.add(entry);
        }
        return pending;
    }

    /**
     * Sends the shift and event reminders whose lead time has come, at most 200 a call.
     * @param asOf the time to judge against; now when null
     * @return how many reminders were logged
     */
    public Integer sendReminders(Datetime asOf) {
        return new PW_ReminderJob.Reminders(asOf ?? now()).send();
    }

    private static PW_Broadcast__c newBulkSend(PW_MessageDraftDto draft, Audience audience, Datetime sendAt) {
        PW_AudienceQueryDto query = draft.audience;
        return new PW_Broadcast__c(
            Name = draft.subject.abbreviate(NAME_MAX_LENGTH),
            PW_Subject__c = draft.subject,
            PW_Body__c = draft.bodyHtml,
            PW_Audience__c = query.kind,
            PW_Audience_Json__c = JSON.serialize(query),
            PW_Status__c = PW_MessagingBroadcastsSelector.BULK_SCHEDULED,
            PW_Send_At__c = sendAt,
            PW_Recipient_Count__c = audience.reachable.size(),
            PW_Shift__c = query.recordId?.getSObjectType() == PW_Shift__c.SObjectType ? query.recordId : null,
            PW_Event__c = query.recordId?.getSObjectType() == PW_Event__c.SObjectType ? query.recordId : null
        );
    }

    private static PW_SendResultDto resultOf(PW_Broadcast__c bulkSend, Integer queued, Audience audience) {
        if (queued == 0) {
            throw PW_Exception.validation(LABEL_NO_RECIPIENTS, 'Messaging refused every person');
        }
        if (queued != audience.reachable.size()) {
            Database.update(
                new PW_Broadcast__c(Id = bulkSend.Id, PW_Recipient_Count__c = queued),
                AccessLevel.USER_MODE
            );
        }
        PW_SendResultDto result = new PW_SendResultDto();
        result.batchId = bulkSend.Id;
        result.queued = queued;
        result.skippedOptOut = audience.optedOut;
        result.stopUntil = bulkSend.PW_Send_At__c;
        return result;
    }

    private static Datetime sendAtFor(Datetime chosen, Datetime at) {
        if (chosen != null && chosen > at) {
            return chosen;
        }
        Decimal wait = PW_Settings__mdt.getInstance('Default')?.PW_Bulk_Send_Delay_Minutes__c;
        return at.addMinutes(wait == null ? DEFAULT_WAIT_MINUTES : wait.intValue());
    }

    private static Integer queue(Id bulkSendId, List<Contact> people, Map<String, String> values) {
        Integer queued = 0;
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (Contact person : people) {
            PW_TemplatedSendDto send = new PW_TemplatedSendDto();
            send.contactId = person.Id;
            send.templateKey = BULK_TEMPLATE;
            send.relatedRecordId = bulkSendId;
            send.mergeValues = values;
            sends.add(send);
            if (sends.size() == PW_MessagingSendsService.MAX_SENDS) {
                queued += queueNow(sends);
                sends.clear();
            }
        }
        return queued + queueNow(sends);
    }

    private static Integer queueNow(List<PW_TemplatedSendDto> sends) {
        Integer queued = 0;
        if (sends.isEmpty()) {
            return queued;
        }
        for (PW_RecordResultDto result : PW_MessagingServices.sends().sendTemplated(sends)) {
            queued += result.success ? 1 : 0;
        }
        return queued;
    }

    private static Datetime now() {
        return nowOverride ?? Datetime.now();
    }

    /**
     * The people an audience reaches, and who it skips.
     */
    private inherited sharing class Audience {
        final List<Contact> reachable = new List<Contact>();
        Integer optedOut = 0;
        Integer noEmail = 0;

        Audience(PW_AudienceQueryDto query, Datetime at, String kind) {
            PW_MessagingBroadcastsSelector.checkAudience(query, MAX_AUDIENCE);
            for (Contact person : new PW_MessagingBroadcastsSelector().selectAudience(query, at, MAX_AUDIENCE)) {
                if (String.isBlank(person.Email)) {
                    noEmail++;
                } else if (PW_MessagingBroadcastsSelector.skips(person, kind)) {
                    optedOut++;
                } else {
                    reachable.add(person);
                }
            }
        }

        PW_AudiencePreviewDto preview() {
            PW_AudiencePreviewDto counts = new PW_AudiencePreviewDto();
            counts.count = reachable.size();
            counts.optedOut = optedOut;
            counts.noEmail = noEmail;
            counts.sampleNames = new List<String>();
            for (Contact person : reachable) {
                if (counts.sampleNames.size() == SAMPLE_SIZE) {
                    break;
                }
                counts.sampleNames.add(person.Name);
            }
            return counts;
        }
    }
}
