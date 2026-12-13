/**
 * Staff queries of the Signing part of the Waiver service. Every query runs in user mode, so a user
 * without Portwood access reads nothing.
 */
public inherited sharing class PW_WaiverSigningSelector {
    private static final Integer MAX_ROWS = 2000;
    private static final Integer MAX_BOOKINGS = 5000;
    private static final String CONFIRMED = 'Confirmed';
    private static final String ACTIVE = 'Active';
    private static final String WAIVER = 'Waiver';

    /**
     * The signatures that cover people, newest first.
     * @param contactIds the people
     * @return the signatures, with the waiver, the person, and the guardian names
     */
    public List<PW_Waiver_Acceptance__c> selectSignatures(Set<Id> contactIds) {
        return [
            SELECT
                Id,
                PW_Contact__r.Name,
                PW_Guardian__r.Name,
                PW_Accepted_By__c,
                PW_Typed_Name__c,
                PW_Accepted_On__c,
                PW_Status__c,
                PW_Expires_On__c,
                PW_Pdf_File_Id__c,
                PW_Template_Version__c,
                PW_Waiver_Template__r.Name,
                PW_Waiver_Template__r.PW_Version__c
            FROM PW_Waiver_Acceptance__c
            WHERE PW_Contact__c IN :contactIds
            WITH USER_MODE
            ORDER BY PW_Accepted_On__c DESC NULLS LAST, Id
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The signed PDF files the running user may see.
     * @param versionIds ContentVersion Ids
     * @return the files by Id
     */
    public Map<Id, ContentVersion> selectFiles(Set<Id> versionIds) {
        return new Map<Id, ContentVersion>(
            [SELECT Id, Title, FileExtension FROM ContentVersion WHERE Id IN :versionIds WITH USER_MODE]
        );
    }

    /**
     * One waiver version's series.
     * @param templateId the version
     * @return the version, or null when the user cannot see it
     */
    public PW_Waiver_Template__c selectTemplate(Id templateId) {
        List<PW_Waiver_Template__c> found = [
            SELECT Id, PW_Series__c
            FROM PW_Waiver_Template__c
            WHERE Id = :templateId
            WITH USER_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * One shift.
     * @param shiftId the shift
     * @return the shift, or null when the user cannot see it
     */
    public PW_Shift__c selectShift(Id shiftId) {
        List<PW_Shift__c> found = [SELECT Id FROM PW_Shift__c WHERE Id = :shiftId WITH USER_MODE LIMIT 1];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * The Confirmed Assignments on one shift.
     * @param shiftId the shift
     * @return the bookings, with each person and the shift's role and start
     */
    public List<PW_Assignment__c> selectBookingsOnShift(Id shiftId) {
        return [
            SELECT PW_Contact__c, PW_Contact__r.Name, PW_Shift__r.PW_Role__c, PW_Shift__r.PW_Start__c
            FROM PW_Assignment__c
            WHERE PW_Shift__c = :shiftId AND PW_Status__c = :CONFIRMED
            WITH USER_MODE
            ORDER BY PW_Contact__r.Name
            LIMIT :MAX_BOOKINGS
        ];
    }

    /**
     * The Confirmed Assignments on shifts that start in a window, soonest first.
     * @param fromTime the earliest start
     * @param toTime the latest start (exclusive)
     * @return the bookings, with each person and each shift's role and start
     */
    public List<PW_Assignment__c> selectBookingsBetween(Datetime fromTime, Datetime toTime) {
        return [
            SELECT PW_Contact__c, PW_Contact__r.Name, PW_Shift__r.PW_Role__c, PW_Shift__r.PW_Start__c
            FROM PW_Assignment__c
            WHERE
                PW_Status__c = :CONFIRMED
                AND PW_Shift__r.PW_Start__c >= :fromTime
                AND PW_Shift__r.PW_Start__c < :toTime
            WITH USER_MODE
            ORDER BY PW_Shift__r.PW_Start__c, PW_Contact__r.Name
            LIMIT :MAX_BOOKINGS
        ];
    }

    /**
     * The active Waiver requirements on roles.
     * @param roleIds the roles
     * @return the role requirements, with each waiver's series
     */
    public List<PW_Role_Requirement__c> selectWaiverRequirements(Set<Id> roleIds) {
        return [
            SELECT PW_Requirement__r.PW_Waiver_Template__r.PW_Series__c, PW_Role__c
            FROM PW_Role_Requirement__c
            WHERE
                PW_Requirement__r.PW_Requirement_Type__c = :WAIVER
                AND PW_Requirement__r.PW_Active__c = TRUE
                AND PW_Role__c IN :roleIds
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * The Active version of each waiver series.
     * @param series the series codes
     * @return the versions, with their names
     */
    public List<PW_Waiver_Template__c> selectActiveTemplates(Set<String> series) {
        return [
            SELECT Id, Name, PW_Series__c
            FROM PW_Waiver_Template__c
            WHERE PW_Status__c = :ACTIVE AND PW_Series__c IN :series
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * Every signature people hold in waiver series, newest first.
     * @param contactIds the people
     * @param series the series codes
     * @return the signatures, with each waiver's series
     */
    public List<PW_Waiver_Acceptance__c> selectSignaturesInSeries(Set<Id> contactIds, Set<String> series) {
        return [
            SELECT PW_Waiver_Template__r.PW_Series__c, PW_Contact__c, PW_Expires_On__c, PW_Status__c
            FROM PW_Waiver_Acceptance__c
            WHERE PW_Waiver_Template__r.PW_Series__c IN :series AND PW_Contact__c IN :contactIds
            WITH USER_MODE
            ORDER BY PW_Accepted_On__c DESC NULLS LAST
            LIMIT :MAX_ROWS
        ];
    }
}
