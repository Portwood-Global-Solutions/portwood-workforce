/**
 * Turns Service Requirements into the Requirements part's answers (ServiceRequirementView in
 * score/contracts/groups.yaml), with the pace rule from the contract summary: pace compares the
 * hours done with the share of time used from the day the requirement was made to its due date.
 * It is On Track when hoursDone is at least targetHours times (days passed / days in all), Behind
 * otherwise, blank unless the status is Active, and On Track when there is no due date.
 *
 * The status is worked out, not just read (GRP-019): Closed when saved Closed; Met when saved Met or
 * its approved hours reach the target; Overdue when its due date has passed short of the target;
 * otherwise Active. The letter still saves Met.
 */
public inherited sharing class PW_GroupsRequirementsViews {
    /** Status of a requirement still being worked on. */
    public static final String STATUS_ACTIVE = 'Active';
    /** Status of a requirement whose hours are met. */
    public static final String STATUS_MET = 'Met';
    /** Status of a requirement whose due date has passed short of its target. */
    public static final String STATUS_OVERDUE = 'Overdue';
    /** Status of a requirement staff closed. */
    public static final String STATUS_CLOSED = 'Closed';
    private static final String ON_TRACK = 'On Track';
    private static final String BEHIND = 'Behind';
    private static final String DOWNLOAD_PATH = '/sfc/servlet.shepherd/version/download/';

    /**
     * One requirement with its progress.
     * @param record the requirement, with its Contact's name
     * @param hoursDone the Approved hours tied to it
     * @param letter the letter staff may download, or null (always null in portal answers)
     * @return the answer
     */
    public static PW_ServiceRequirementViewDto view(
        PW_Service_Requirement__c record,
        Decimal hoursDone,
        PW_FileLinkDto letter
    ) {
        PW_ServiceRequirementViewDto view = new PW_ServiceRequirementViewDto();
        view.requirementId = record.Id;
        view.contactId = record.PW_Contact__c;
        view.contactName = record.PW_Contact__r?.Name;
        view.kind = record.PW_Requirement_Type__c;
        view.targetHours = record.PW_Target_Hours__c;
        view.hoursDone = hoursDone == null ? 0 : hoursDone;
        view.dueDate = record.PW_Due_Date__c;
        view.letterReady = isMet(view.hoursDone, view.targetHours);
        view.status = statusOf(view, record.PW_Status__c, Date.today());
        view.letter = letter;
        if (view.status == STATUS_ACTIVE) {
            Date madeOn = record.CreatedDate == null ? Date.today() : record.CreatedDate.date();
            view.pace = onTrack(view, madeOn, Date.today()) ? ON_TRACK : BEHIND;
        }
        return view;
    }

    /**
     * Says whether the hours done reach the target.
     * @param hoursDone the Approved hours
     * @param targetHours the target
     * @return true when met
     */
    public static Boolean isMet(Decimal hoursDone, Decimal targetHours) {
        return targetHours != null && hoursDone >= targetHours;
    }

    /**
     * A file staff may download.
     * @param file the ContentVersion
     * @return the link
     */
    public static PW_FileLinkDto fileLink(ContentVersion file) {
        PW_FileLinkDto link = new PW_FileLinkDto();
        link.contentVersionId = file.Id;
        link.fileName = String.isBlank(file.FileExtension) ? file.Title : file.Title + '.' + file.FileExtension;
        link.downloadUrl = DOWNLOAD_PATH + file.Id;
        return link;
    }

    /**
     * A requirement's status as it stands: Closed when saved Closed; Met when saved Met or its
     * approved hours reach the target; Overdue when its due date has passed short of the target;
     * otherwise Active.
     * @param view the answer, with its hours done, target, and due date
     * @param savedStatus the status on the record
     * @param today the day to judge by
     * @return the status
     */
    public static String statusOf(PW_ServiceRequirementViewDto view, String savedStatus, Date today) {
        if (savedStatus == STATUS_CLOSED) {
            return STATUS_CLOSED;
        }
        if (savedStatus == STATUS_MET || isMet(view.hoursDone, view.targetHours)) {
            return STATUS_MET;
        }
        return view.dueDate != null && view.dueDate < today ? STATUS_OVERDUE : STATUS_ACTIVE;
    }

    @TestVisible
    private static Boolean onTrack(PW_ServiceRequirementViewDto view, Date madeOn, Date today) {
        if (view.dueDate == null) {
            return true;
        }
        Integer daysInAll = Math.max(madeOn.daysBetween(view.dueDate), 1);
        Integer daysPassed = Math.min(Math.max(madeOn.daysBetween(today), 0), daysInAll);
        return view.hoursDone * daysInAll >= view.targetHours * daysPassed;
    }
}
