/**
 * Staff queries for the group directory: active Volunteer Groups in one of three orders, a page at a
 * time, and one group with its members. Every query runs in user mode with bind variables, so object,
 * field, and sharing access are those of the running user.
 *
 * A page continues after an anchor group: the anchor's sort value and Id are bound into the WHERE
 * clause (keyset paging). The first page has no anchor: it binds firstPage, a set holding true, so
 * every active group passes; later pages bind an empty set.
 */
public inherited sharing class PW_GroupsDirectorySelector {
    /** The most groups one page holds. */
    public static final Integer MAX_GROUPS_PER_PAGE = 2000;
    private static final String STAND_IN_ID_SUFFIX = '000000000000';
    private static final String STAND_IN_NAME = 'A';

    /**
     * Reads the group a page continues after, with the values the three orders sort on.
     * @param groupId the anchor group
     * @return the group, or null when it is gone or hidden from the user
     */
    public PW_Volunteer_Group__c anchorOf(Id groupId) {
        List<PW_Volunteer_Group__c> anchors = [
            SELECT Id, Name, CreatedDate, PW_Member_Count__c
            FROM PW_Volunteer_Group__c
            WHERE Id = :groupId
            WITH USER_MODE
            LIMIT 1
        ];
        return anchors.isEmpty() ? null : anchors[0];
    }

    /**
     * Active groups A to Z by name, after an anchor. Each group brings the members whose Contact has
     * hours this year, so the hours add up without another query.
     * @param anchor the group the page continues after, or null for the first page
     * @return at most 2000 groups
     */
    public List<PW_Volunteer_Group__c> byName(PW_Volunteer_Group__c anchor) {
        Set<Boolean> firstPage = firstPageOf(anchor);
        PW_Volunteer_Group__c after = anchorOrStandIn(anchor);
        String afterName = after.Name;
        Id afterId = after.Id;
        return [
            SELECT
                Id,
                Name,
                PW_Group_Type__c,
                PW_Leader__r.Name,
                PW_Account__c,
                PW_Member_Count__c,
                (
                    SELECT PW_Contact__r.PW_Hours_This_Year__c
                    FROM PW_Members__r
                    WHERE PW_Contact__r.PW_Hours_This_Year__c > 0
                )
            FROM PW_Volunteer_Group__c
            WHERE
                PW_Active__c = TRUE
                AND (PW_Active__c IN :firstPage
                OR Name > :afterName
                OR (Name = :afterName
                AND Id > :afterId))
            WITH USER_MODE
            ORDER BY Name ASC, Id ASC
            LIMIT :MAX_GROUPS_PER_PAGE
        ];
    }

    /**
     * Active groups, newest first, after an anchor.
     * @param anchor the group the page continues after, or null for the first page
     * @return at most 2000 groups
     */
    public List<PW_Volunteer_Group__c> byNewest(PW_Volunteer_Group__c anchor) {
        Set<Boolean> firstPage = firstPageOf(anchor);
        Datetime afterCreated = anchor == null ? Datetime.now() : anchor.CreatedDate;
        Id afterId = anchorOrStandIn(anchor).Id;
        return [
            SELECT
                Id,
                Name,
                PW_Group_Type__c,
                PW_Leader__r.Name,
                PW_Account__c,
                PW_Member_Count__c,
                (
                    SELECT PW_Contact__r.PW_Hours_This_Year__c
                    FROM PW_Members__r
                    WHERE PW_Contact__r.PW_Hours_This_Year__c > 0
                )
            FROM PW_Volunteer_Group__c
            WHERE
                PW_Active__c = TRUE
                AND (PW_Active__c IN :firstPage
                OR CreatedDate < :afterCreated
                OR (CreatedDate = :afterCreated
                AND Id < :afterId))
            WITH USER_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT :MAX_GROUPS_PER_PAGE
        ];
    }

    /**
     * Active groups, most members first, after an anchor.
     * @param anchor the group the page continues after, or null for the first page
     * @return at most 2000 groups
     */
    public List<PW_Volunteer_Group__c> byLargest(PW_Volunteer_Group__c anchor) {
        Set<Boolean> firstPage = firstPageOf(anchor);
        Decimal afterCount = anchor == null ? 0 : anchor.PW_Member_Count__c;
        Id afterId = anchorOrStandIn(anchor).Id;
        return [
            SELECT
                Id,
                Name,
                PW_Group_Type__c,
                PW_Leader__r.Name,
                PW_Account__c,
                PW_Member_Count__c,
                (
                    SELECT PW_Contact__r.PW_Hours_This_Year__c
                    FROM PW_Members__r
                    WHERE PW_Contact__r.PW_Hours_This_Year__c > 0
                )
            FROM PW_Volunteer_Group__c
            WHERE
                PW_Active__c = TRUE
                AND (PW_Active__c IN :firstPage
                OR PW_Member_Count__c < :afterCount
                OR (PW_Member_Count__c = :afterCount
                AND Id > :afterId))
            WITH USER_MODE
            ORDER BY PW_Member_Count__c DESC, Id ASC
            LIMIT :MAX_GROUPS_PER_PAGE
        ];
    }

    // A set every active group's Active value is in on the first page, and an empty set after it.
    private static Set<Boolean> firstPageOf(PW_Volunteer_Group__c anchor) {
        return anchor == null ? new Set<Boolean>{ true } : new Set<Boolean>();
    }

    // The anchor, or on the first page a stand-in with a non-null Id and name; the first-page bind
    // makes their values irrelevant.
    private static PW_Volunteer_Group__c anchorOrStandIn(PW_Volunteer_Group__c anchor) {
        if (anchor != null) {
            return anchor;
        }
        return new PW_Volunteer_Group__c(
            Id = PW_Volunteer_Group__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix() +
                STAND_IN_ID_SUFFIX,
            Name = STAND_IN_NAME
        );
    }

    /**
     * Reads one group with all its members and their Contacts, as the running user sees it.
     * @param groupId the group
     * @return the group, or null when it is gone or hidden from the user
     */
    public PW_Volunteer_Group__c groupWithMembers(Id groupId) {
        List<PW_Volunteer_Group__c> found = [
            SELECT
                Id,
                Name,
                PW_Group_Type__c,
                PW_Leader__r.Name,
                PW_Account__c,
                PW_Member_Count__c,
                (
                    SELECT
                        Id,
                        PW_Member_Type__c,
                        PW_Contact__c,
                        PW_Contact__r.Name,
                        PW_Contact__r.FirstName,
                        PW_Contact__r.LastName,
                        PW_Contact__r.Birthdate,
                        PW_Contact__r.PW_Hours_This_Year__c
                    FROM PW_Members__r
                    ORDER BY CreatedDate ASC, Id ASC
                )
            FROM PW_Volunteer_Group__c
            WHERE Id = :groupId
            WITH USER_MODE
            LIMIT 1
        ];
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Finds the Contacts with a current waiver, through the Groups part's selector so the rule lives
     * in one place.
     * @param contactIds the Contact Ids
     * @return the Contacts among them with a current waiver
     */
    public Set<Id> contactsWithCurrentWaiver(Set<Id> contactIds) {
        return new PW_GroupsGroupsSelector().contactsWithCurrentWaiver(contactIds);
    }
}
