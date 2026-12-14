/**
 * Every query of the Recognition Views part for staff callers. Each query runs in user mode, so
 * the running user's object, field, and sharing access decide what comes back. Values always go in
 * bind variables.
 */
public inherited sharing class PW_RecognitionViewsSelector {
    private static final Integer MAX_ROWS = 2000;
    private static final String TYPE_HOURS = 'Hours';
    private static final String DOWNLOAD_PATH = '/sfc/servlet.shepherd/version/download/';

    /**
     * Reads one Contact's lifetime hours.
     * @param contactId the Contact
     * @return the Contact, or null when the user cannot see it or it does not exist
     */
    public Contact contactById(Id contactId) {
        List<Contact> people = [
            SELECT Id, PW_Lifetime_Hours__c
            FROM Contact
            WHERE Id = :contactId
            WITH USER_MODE
            LIMIT 1
        ];
        return people.isEmpty() ? null : people[0];
    }

    /**
     * Reads the milestones one person reached, oldest first.
     * @param contactId the Contact
     * @return the Volunteer Milestones with their Milestone's name, type, and threshold
     */
    public List<PW_Volunteer_Milestone__c> milestonesReachedBy(Id contactId) {
        return [
            SELECT
                Id,
                PW_Reached_On__c,
                PW_Milestone__c,
                PW_Milestone__r.Name,
                PW_Milestone__r.PW_Milestone_Type__c,
                PW_Milestone__r.PW_Threshold__c
            FROM PW_Volunteer_Milestone__c
            WHERE PW_Contact__c = :contactId
            WITH USER_MODE
            ORDER BY PW_Reached_On__c ASC NULLS LAST, Id ASC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads the badges one person earned, oldest first.
     * @param contactId the Contact
     * @return the Volunteer Badges with their Badge's name, description, and icon
     */
    public List<PW_Volunteer_Badge__c> badgesEarnedBy(Id contactId) {
        return [
            SELECT
                Id,
                PW_Earned_On__c,
                PW_Badge__c,
                PW_Badge__r.Name,
                PW_Badge__r.PW_Description__c,
                PW_Badge__r.PW_Icon_Name__c
            FROM PW_Volunteer_Badge__c
            WHERE PW_Contact__c = :contactId
            WITH USER_MODE
            ORDER BY PW_Earned_On__c ASC NULLS LAST, Id ASC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads the active hours milestones, lowest threshold first, to find the next one.
     * @return the milestones
     */
    public List<PW_Milestone__c> activeHoursMilestones() {
        return [
            SELECT Id, Name, PW_Threshold__c
            FROM PW_Milestone__c
            WHERE PW_Active__c = TRUE AND PW_Milestone_Type__c = :TYPE_HOURS AND PW_Threshold__c != NULL
            WITH USER_MODE
            ORDER BY PW_Threshold__c ASC, Id ASC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads milestones reached in a date range, newest first.
     * @param fromDate the first day, inclusive
     * @param toDate the last day, inclusive
     * @return the Volunteer Milestones with their person's and Milestone's names
     */
    public List<PW_Volunteer_Milestone__c> milestonesReachedBetween(Date fromDate, Date toDate) {
        return [
            SELECT
                Id,
                PW_Reached_On__c,
                PW_Award_File_Id__c,
                PW_Contact__c,
                PW_Contact__r.Id,
                PW_Contact__r.Name,
                PW_Milestone__r.Name
            FROM PW_Volunteer_Milestone__c
            WHERE PW_Reached_On__c >= :fromDate AND PW_Reached_On__c <= :toDate AND PW_Contact__c != NULL
            WITH USER_MODE
            ORDER BY PW_Reached_On__c DESC, Id DESC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads milestones reached in a date range that have no certificate yet, newest first.
     * @param fromDate the first day, inclusive
     * @param toDate the last day, inclusive
     * @return the Volunteer Milestones with their person's and Milestone's names
     */
    public List<PW_Volunteer_Milestone__c> milestonesWithoutCertificateBetween(Date fromDate, Date toDate) {
        return [
            SELECT Id, PW_Reached_On__c, PW_Award_File_Id__c, PW_Contact__c, PW_Contact__r.Name, PW_Milestone__r.Name
            FROM PW_Volunteer_Milestone__c
            WHERE
                PW_Award_File_Id__c = NULL
                AND PW_Contact__c != NULL
                AND PW_Reached_On__c >= :fromDate
                AND PW_Reached_On__c <= :toDate
            WITH USER_MODE
            ORDER BY PW_Reached_On__c DESC, Id DESC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads badges earned on or after a day, newest first.
     * @param fromDate the first day, inclusive
     * @return the Volunteer Badges with their person's and Badge's names
     */
    public List<PW_Volunteer_Badge__c> badgesEarnedSince(Date fromDate) {
        return [
            SELECT Id, PW_Earned_On__c, PW_Contact__c, PW_Contact__r.Id, PW_Contact__r.Name, PW_Badge__r.Name
            FROM PW_Volunteer_Badge__c
            WHERE PW_Earned_On__c >= :fromDate AND PW_Contact__c != NULL
            WITH USER_MODE
            ORDER BY PW_Earned_On__c DESC, Id DESC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Reads the certificate files a list of Volunteer Milestones points to, in one query, and
     * makes their download links.
     * @param rows Volunteer Milestones with their Award File Id
     * @return the link by Volunteer Milestone Id, for the files the user may see
     */
    public Map<Id, PW_FileLinkDto> certificateLinks(List<PW_Volunteer_Milestone__c> rows) {
        Map<Id, Id> fileByMilestone = new Map<Id, Id>();
        for (PW_Volunteer_Milestone__c row : rows) {
            Id fileId = toId(row.PW_Award_File_Id__c);
            if (fileId != null) {
                fileByMilestone.put(row.Id, fileId);
            }
        }
        Map<Id, PW_FileLinkDto> links = new Map<Id, PW_FileLinkDto>();
        if (fileByMilestone.isEmpty()) {
            return links;
        }
        Set<Id> fileIds = new Set<Id>(fileByMilestone.values());
        Map<Id, ContentVersion> files = new Map<Id, ContentVersion>(
            [SELECT Id, Title, FileExtension FROM ContentVersion WHERE Id IN :fileIds WITH USER_MODE LIMIT :MAX_ROWS]
        );
        for (Id milestoneId : fileByMilestone.keySet()) {
            ContentVersion version = files.get(fileByMilestone.get(milestoneId));
            if (version != null) {
                links.put(milestoneId, linkTo(version));
            }
        }
        return links;
    }

    /**
     * The download link of one file.
     * @param version a Content Version with Title and FileExtension
     * @return the link
     */
    @TestVisible
    private static PW_FileLinkDto linkTo(ContentVersion version) {
        PW_FileLinkDto link = new PW_FileLinkDto();
        link.contentVersionId = version.Id;
        link.fileName = String.isBlank(version.FileExtension)
            ? version.Title
            : version.Title + '.' + version.FileExtension;
        link.downloadUrl = DOWNLOAD_PATH + version.Id;
        return link;
    }

    // A file Id saved as text; null when it is blank or not a record Id.
    private static Id toId(String value) {
        if (String.isBlank(value)) {
            return null;
        }
        try {
            return Id.valueOf(value);
        } catch (StringException error) {
            return null;
        }
    }
}
