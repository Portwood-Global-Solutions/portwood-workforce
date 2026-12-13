/**
 * Step decisions and interviews for PW_ScreeningPipelineService (decideSteps, scheduleInterview),
 * and the emails they send: Interview Booked, with a calendar file, and Screening Cleared for anyone
 * who has now finished every required step of a plan. The Cleared email's link needs the portal's
 * address, so PW_ScreeningClearedJob sends it after the decisions are saved. Reads through
 * PW_ScreeningPipelineSelector and writes in user mode. Only someone who may edit Background Checks
 * (a describe check: Safety Officers and admins) can decide a Background Check step.
 */
public with sharing class PW_ScreeningPipelineDecisions {
    private static final String LABEL_CHECK_LOCKED = 'PW_Error_Scr_Check_Step_Locked';
    private static final String FAILED = 'Failed';
    private static final String IN_PROGRESS = 'In Progress';
    private static final String INTERVIEW = 'Interview';
    private static final String CHECK_STEP = 'Background Check';
    private static final Set<String> DECISIONS = new Set<String>{ 'Passed', FAILED, 'Waived' };
    private static final Integer MAX_NOTE = 1000;
    private static final Integer MAX_PLACE = 255;
    private static final Integer MAX_INTERVIEW_MINUTES = 480;

    private final PW_ScreeningPipelineSelector selector;

    /**
     * Builds the helper.
     * @param selector the Pipeline selector
     */
    public PW_ScreeningPipelineDecisions(PW_ScreeningPipelineSelector selector) {
        this.selector = selector;
    }

    /**
     * Passes, fails, or waives people on their steps. A Failed status needs a note. Anyone who has
     * now finished every required step of the plan gets the Screening Cleared email.
     * @param decision the Screening Progress records, the new status, and an optional note
     * @return the updated cards, in the order given
     */
    public List<PW_ScreeningCardDto> decide(PW_StepDecisionDto decision) {
        check(decision);
        requireAccess(Schema.SObjectType.PW_Volunteer_Screening__c.isUpdateable());
        Set<Id> ids = new Set<Id>(decision.volunteerScreeningIds);
        Map<Id, PW_Volunteer_Screening__c> found = new Map<Id, PW_Volunteer_Screening__c>(selector.progressByIds(ids));
        requireValid(found.size() == ids.size());
        Map<Id, Set<Id>> finishedOf = new Map<Id, Set<Id>>();
        List<PW_Volunteer_Screening__c> changes = new List<PW_Volunteer_Screening__c>();
        for (PW_Volunteer_Screening__c progress : found.values()) {
            requireDecidable(progress);
            if (finishes(decision.status, progress.PW_Status__c)) {
                addTo(finishedOf, progress.PW_Screening_Step__r.PW_Screening_Plan__c, progress.PW_Contact__c);
            }
            changes.add(changeOf(progress.Id, decision));
            progress.PW_Status__c = decision.status;
        }
        Database.update(changes, AccessLevel.USER_MODE);
        sendCleared(finishedOf);
        List<PW_ScreeningCardDto> cards = new List<PW_ScreeningCardDto>();
        for (Id progressId : decision.volunteerScreeningIds) {
            PW_ScreeningCardDto card = PW_ScreeningPipelineService.toCard(found.get(progressId), null);
            card.reviewerName = UserInfo.getName();
            cards.add(card);
        }
        return cards;
    }

    /**
     * Books an interview: saves when, how long, and where on the Screening Progress, moves it to
     * In Progress, and emails the person.
     * @param request the Screening Progress of an Interview step, and the time, length, and place
     * @return the person's card
     */
    public PW_ScreeningCardDto book(PW_InterviewRequestDto request) {
        requireValid(isBooking(request));
        requireAccess(Schema.SObjectType.PW_Volunteer_Screening__c.isUpdateable());
        List<PW_Volunteer_Screening__c> found = selector.progressByIds(new Set<Id>{ request.volunteerScreeningId });
        if (found.isEmpty()) {
            throw PW_Exception.validation(
                PW_ScreeningPipelineService.LABEL_NOT_FOUND,
                'The Screening Progress is gone or hidden'
            );
        }
        PW_Volunteer_Screening__c progress = found[0];
        requireValid(
            progress.PW_Screening_Step__r.PW_Step_Type__c == INTERVIEW &&
            PW_ScreeningPipelineSelector.OPEN_STATUSES.contains(progress.PW_Status__c)
        );
        String place = request.place.trim();
        Database.update(
            new PW_Volunteer_Screening__c(
                Id = progress.Id,
                PW_Status__c = IN_PROGRESS,
                PW_Interview_At__c = request.startsAt,
                PW_Interview_Minutes__c = request.durationMinutes,
                PW_Interview_Place__c = place
            ),
            AccessLevel.USER_MODE
        );
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.contactId = progress.PW_Contact__c;
        send.templateKey = PW_ScreeningPipelineService.TEMPLATE_INTERVIEW;
        send.relatedRecordId = progress.Id;
        send.mergeValues = new Map<String, String>{
            'planName' => progress.PW_Screening_Step__r.PW_Screening_Plan__r.Name,
            'interviewStart' => request.startsAt.format('EEEE, MMMM d, yyyy h:mm a z'),
            'interviewPlace' => place
        };
        send.calendarInvite = inviteFor(progress, request, place);
        PW_MessagingServices.sends().sendTemplated(new List<PW_TemplatedSendDto>{ send });
        progress.PW_Status__c = IN_PROGRESS;
        return PW_ScreeningPipelineService.toCard(progress, null);
    }

    // The calendar file for the interview. The Screening Progress Id is the event key, so a new
    // time replaces the old one in the person's calendar.
    private static PW_CalendarInviteDto inviteFor(
        PW_Volunteer_Screening__c progress,
        PW_InterviewRequestDto request,
        String place
    ) {
        PW_CalendarInviteDto invite = new PW_CalendarInviteDto();
        invite.eventKey = progress.Id;
        invite.title = progress.PW_Screening_Step__r.PW_Screening_Plan__r.Name;
        invite.startsAt = request.startsAt;
        invite.durationMinutes = request.durationMinutes;
        invite.place = place;
        return invite;
    }

    private static void check(PW_StepDecisionDto decision) {
        requireValid(decision?.volunteerScreeningIds != null);
        PW_ScreeningPipelineService.requireAtMost(
            decision.volunteerScreeningIds.size(),
            PW_ScreeningPipelineService.MAX_ITEMS
        );
        requireValid(isDecision(decision));
    }

    // A decision is Passed, Failed, or Waived; Failed needs a note; a note fits the field.
    private static Boolean isDecision(PW_StepDecisionDto decision) {
        return DECISIONS.contains(decision.status) &&
            (decision.status != FAILED || String.isNotBlank(decision.note)) &&
            (decision.note == null ||
            decision.note.length() <= MAX_NOTE);
    }

    // A booking names a record, a future start, a length up to 8 hours, and a place.
    private static Boolean isBooking(PW_InterviewRequestDto request) {
        return request?.volunteerScreeningId != null &&
            request.startsAt > Datetime.now() &&
            request.durationMinutes > 0 &&
            request.durationMinutes <= MAX_INTERVIEW_MINUTES &&
            String.isNotBlank(request.place) &&
            request.place.trim().length() <= MAX_PLACE;
    }

    private static void requireValid(Boolean valid) {
        if (!valid) {
            throw PW_ScreeningPipelineService.invalid();
        }
    }

    private static void requireAccess(Boolean allowed) {
        if (!allowed) {
            throw PW_ScreeningPipelineService.noAccess();
        }
    }

    // Safety Officers and admins may edit Background Checks; coordinators may not see them.
    private static void requireDecidable(PW_Volunteer_Screening__c progress) {
        if (
            progress.PW_Screening_Step__r.PW_Step_Type__c == CHECK_STEP &&
            !Schema.SObjectType.PW_Background_Check__c.isUpdateable()
        ) {
            throw PW_Exception.validation(LABEL_CHECK_LOCKED, 'Only a safety officer decides this step');
        }
    }

    private static Boolean finishes(String decided, String was) {
        return PW_ScreeningPipelineService.DONE.contains(decided) && !PW_ScreeningPipelineService.DONE.contains(was);
    }

    private static void addTo(Map<Id, Set<Id>> idsOf, Id key, Id value) {
        if (!idsOf.containsKey(key)) {
            idsOf.put(key, new Set<Id>());
        }
        idsOf.get(key).add(value);
    }

    private static PW_Volunteer_Screening__c changeOf(Id progressId, PW_StepDecisionDto decision) {
        PW_Volunteer_Screening__c change = new PW_Volunteer_Screening__c(
            Id = progressId,
            PW_Status__c = decision.status,
            PW_Completed_On__c = Date.today(),
            PW_Reviewer__c = UserInfo.getUserId()
        );
        if (String.isNotBlank(decision.note)) {
            change.PW_Notes__c = decision.note.trim();
        }
        return change;
    }

    // Emails everyone who just finished a step and has now finished every required step of its
    // plan.
    private void sendCleared(Map<Id, Set<Id>> finishedOf) {
        if (finishedOf.isEmpty()) {
            return;
        }
        Set<Id> people = new Set<Id>();
        for (Set<Id> contactIds : finishedOf.values()) {
            people.addAll(contactIds);
        }
        PW_ScreeningPipelineProgress done = new PW_ScreeningPipelineProgress(selector, finishedOf.keySet(), people);
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (Id planId : finishedOf.keySet()) {
            for (Id contactId : done.clearedOn(planId, finishedOf.get(planId))) {
                PW_TemplatedSendDto send = new PW_TemplatedSendDto();
                send.contactId = contactId;
                send.templateKey = PW_ScreeningPipelineService.TEMPLATE_CLEARED;
                send.relatedRecordId = planId;
                send.mergeValues = new Map<String, String>{ 'roleName' => done.scopeName(planId) };
                sends.add(send);
            }
        }
        if (!sends.isEmpty()) {
            System.enqueueJob(new PW_ScreeningClearedJob(sends));
        }
    }
}
