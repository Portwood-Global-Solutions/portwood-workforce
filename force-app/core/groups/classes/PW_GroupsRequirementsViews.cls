/**
 * Turns Service Requirements into the Requirements part's answers (ServiceRequirementView in
 * score/contracts/groups.yaml), with the pace rule from the contract summary: pace compares the
 * hours done with the share of time used from the day the requirement was made to its due date.
 * It is On Track when hoursDone is at least targetHours times (days passed / days in all), Behind
 * otherwise, blank unless the status is Active, and On Track when there is no due date.
 */
public inherited sharing class PW_GroupsRequirementsViews {
    /** Status of a requirement still being worked on. */
    public static final String STATUS_ACTIVE = 'Active';
    /** Status of a requirement whose hours are met. */
    public static final String STATUS_MET = 'Met';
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
        view.status = record.PW_Status__c;
        view.letterReady = isMet(view.hoursDone, view.targetHours);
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
