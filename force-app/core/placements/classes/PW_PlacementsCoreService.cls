/**
 * The Core part of the Placements service (PLC-001): ongoing commitments such as mentoring,
 * tutoring, or board service, with a schedule, a supervisor, and a term. Staff save, list, and end
 * placements in user mode, so a person without a Portwood staff group sees and changes none. The
 * portal's My Commitments and hours logging run through `PW_PlacementsCoreSystem`, which checks the
 * resolved identity itself. Emails go through Messaging.sendTemplated.
 */
public with sharing class PW_PlacementsCoreService implements PW_IPlacementsCoreService {
    /** Label key: the person already has this commitment on those dates. */
    public static final String LABEL_OVERLAP = 'PW_Error_Plc_Overlap';
    /** Label key: the commitment has ended. */
    public static final String LABEL_ENDED = 'PW_Error_Plc_Ended';
    /** Label key: no such placement to see. */
    public static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    /** How many days ahead the weekly reminder looks. */
    public static final Integer REMINDER_DAYS = 30;
    /** Every placement status. */
    public static final Set<String> STATUSES = new Set<String>{ 'Proposed', 'Active', 'Paused', 'Completed', 'Ended' };
    /** Every end reason. */
    public static final Set<String> REASONS = new Set<String>{
        'Term Complete',
        'Moved Away',
        'Schedule Changed',
        'Personal Reasons',
        'Not a Good Fit',
        'Other'
    };

    private static final String LOG_SOURCE = 'PW_PlacementsCoreService';
    private static final String PROPOSED = 'Proposed';
    private static final String TERM_COMPLETE = 'Term Complete';
    private static final String THANK_YOU = 'PW_Placement_Thank_You';
    private static final Integer MAX_SCHEDULE = 255;
    private static final Decimal MAX_WEEKLY_HOURS = 168;

    /**
     * Placements.savePlacement: saves a new placement, or changes the one whose Id is given.
     * @param draft the placement's person, role, supervisor, schedule, and term
     * @return the placement at a glance
     */
    public PW_PlacementViewDto savePlacement(PW_PlacementDraftDto draft) {
        checkDraft(draft);
        PW_PlacementsCoreSelector selector = new PW_PlacementsCoreSelector(AccessLevel.USER_MODE);
        if (selector.overlaps(draft)) {
            throw new PW_Exception('An open placement in this role overlaps these dates').withLabelKey(LABEL_OVERLAP);
        }
        PW_Placement__c record = new PW_Placement__c(
            Id = draft.placementId,
            PW_Contact__c = draft.contactId,
            PW_Role__c = draft.roleId,
            PW_Supervisor_User__c = draft.supervisorUserId,
            PW_Schedule__c = draft.scheduleText.trim(),
            PW_Start_Date__c = draft.startDate,
            PW_End_Date__c = draft.endDate,
            PW_Hours_Per_Week__c = draft.hoursPerWeek
        );
        try {
            if (record.Id == null) {
                record.PW_Status__c = PROPOSED;
                Database.insert(record, AccessLevel.USER_MODE);
            } else {
                Database.update(record, AccessLevel.USER_MODE);
            }
        } catch (DmlException refused) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, refused.getDmlMessage(0));
        }
        return viewOf(selector, selector.byId(record.Id));
    }

    /**
     * Placements.listPlacements: placements for staff, by end date.
     * @param filter the statuses, roles, and staff supervisor to show; empty shows all
     * @return the placements at a glance
     */
    public List<PW_PlacementViewDto> listPlacements(PW_PlacementFilterDto filter) {
        Set<String> statuses = new Set<String>(filter?.statuses ?? new List<String>());
        if (!STATUSES.containsAll(statuses)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'Unknown placement status');
        }
        PW_PlacementsCoreSelector selector = new PW_PlacementsCoreSelector(AccessLevel.USER_MODE);
        List<PW_Placement__c> records = selector.filtered(
            statuses,
            new Set<Id>(filter?.roleIds ?? new List<Id>()),
            filter?.supervisorUserId
        );
        return PW_PlacementsCoreSelector.views(
            records,
            selector.hoursByPlacement(PW_PlacementsCoreSelector.idsOf(records))
        );
    }

    /**
     * Placements.endPlacement: ends a placement on a date, with a reason, and thanks the person once.
     * @param placementId the placement
     * @param endDate its last day, on or after its start
     * @param reason why it ends; Term Complete marks it Completed, any other reason Ended
     * @return the placement at a glance
     */
    public PW_PlacementViewDto endPlacement(Id placementId, Date endDate, String reason) {
        PW_PlacementsCoreSelector selector = new PW_PlacementsCoreSelector(AccessLevel.USER_MODE);
        PW_Placement__c record = placementId == null ? null : selector.byId(placementId);
        checkEnd(record, endDate, reason);
        record.PW_Status__c = reason == TERM_COMPLETE ? 'Completed' : 'Ended';
        record.PW_End_Date__c = endDate;
        record.PW_End_Reason__c = reason;
        Database.update(
            new PW_Placement__c(
                Id = record.Id,
                PW_Status__c = record.PW_Status__c,
                PW_End_Date__c = endDate,
                PW_End_Reason__c = reason
            ),
            AccessLevel.USER_MODE
        );
        PW_PlacementViewDto view = viewOf(selector, record);
        if (record.PW_Thanked_On__c == null) {
            thank(record, view);
        }
        return view;
    }

    /**
     * Placements.listMyCommitments: the signed-in volunteer's own placements.
     * @param identity the resolved portal identity, which needs the self scope
     * @return the placements at a glance
     */
    public List<PW_PlacementViewDto> listMyCommitments(PW_Identity identity) {
        return new PW_PlacementsCoreSystem().listMyCommitments(identity);
    }

    /**
     * Placements.logMyPlacementHours: the signed-in volunteer logs hours on their own placement.
     * @param identity the resolved portal identity, which needs the self scope
     * @param entry the placement, day, hours, and what was done
     * @return the Pending hours line
     */
    public PW_TimeEntryViewDto logMyPlacementHours(PW_Identity identity, PW_PlacementHoursInputDto entry) {
        return new PW_PlacementsCoreSystem().logMyPlacementHours(identity, entry);
    }

    /**
     * Placements.remindEndingPlacements: emails each active placement's staff supervisor (or its
     * owner) when it ends in the next 30 days. Reads at most 200; PW_PlacementReminderJob takes
     * every one, 200 a batch.
     * @param asOf the first day of the window; null means today
     * @return how many reminders were sent
     */
    public Integer remindEndingPlacements(Date asOf) {
        Date firstDay = asOf ?? Date.today();
        return PW_PlacementReminderJob.remind(
            new PW_PlacementsCoreSelector(AccessLevel.USER_MODE)
                .endingBetween(firstDay, firstDay.addDays(REMINDER_DAYS))
        );
    }

    private static void checkEnd(PW_Placement__c record, Date endDate, String reason) {
        if (record == null) {
            throw new PW_Exception('No placement to end').withLabelKey(LABEL_NOT_FOUND);
        }
        if (PW_PlacementsCoreSelector.CLOSED.contains(record.PW_Status__c)) {
            throw new PW_Exception('The placement has already ended').withLabelKey(LABEL_ENDED);
        }
        if (endDate == null || endDate < record.PW_Start_Date__c || !REASONS.contains(reason)) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'An end needs a reason and a day on or after the start'
            );
        }
    }

    private static void checkDraft(PW_PlacementDraftDto draft) {
        Boolean valid =
            draft != null &&
            draft.contactId != null &&
            draft.roleId != null &&
            draft.startDate != null &&
            String.isNotBlank(draft.scheduleText) &&
            draft.scheduleText.trim().length() <= MAX_SCHEDULE &&
            (draft.endDate == null ||
            draft.endDate >= draft.startDate) &&
            (draft.hoursPerWeek == null || (draft.hoursPerWeek >= 0 && draft.hoursPerWeek <= MAX_WEEKLY_HOURS)) &&
            (draft.placementId == null ||
            draft.placementId.getSObjectType() == PW_Placement__c.SObjectType);
        if (!valid) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The placement needs a fix');
        }
    }

    private static PW_PlacementViewDto viewOf(PW_PlacementsCoreSelector selector, PW_Placement__c record) {
        return PW_PlacementsCoreSelector.views(
            new List<PW_Placement__c>{ record },
            selector.hoursByPlacement(new Set<Id>{ record.Id })
        )[0];
    }

    // The thank-you is sent once; a failed send is logged and never undoes the end.
    private static void thank(PW_Placement__c record, PW_PlacementViewDto view) {
        PW_TemplatedSendDto thanks = new PW_TemplatedSendDto();
        thanks.contactId = record.PW_Contact__c;
        thanks.templateKey = THANK_YOU;
        thanks.relatedRecordId = record.Id;
        thanks.mergeValues = new Map<String, String>{
            'role' => view.roleName,
            'start' => view.startDate?.format(),
            'end' => view.endDate?.format(),
            'hours' => String.valueOf(view.hoursThisTerm)
        };
        try {
            List<PW_RecordResultDto> results = PW_MessagingServices.sends()
                .sendTemplated(new List<PW_TemplatedSendDto>{ thanks });
            if (results[0].success == true) {
                new PW_PlacementsCoreSystem().markThanked(record.Id);
            }
        } catch (PW_Exception refused) {
            PW_ErrorLog.log(LOG_SOURCE, refused, record.Id);
        }
    }
}
