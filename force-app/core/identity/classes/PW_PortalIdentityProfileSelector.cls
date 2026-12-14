/**
 * Every user-mode query the Profile part of the PortalIdentity service makes for staff. Each runs
 * WITH USER_MODE with bind variables only, so a staff user reads only the Contacts their
 * permission sets and sharing let them see.
 */
public with sharing class PW_PortalIdentityProfileSelector {
    /** The most Contacts one call reads (the operation's item limit). */
    public static final Integer MAX_ROWS = 200;

    /**
     * Contacts with what a portal user is made from.
     * @param contactIds the Contacts
     * @return the Contacts the running user can see; none when the user may not read Contacts
     */
    public List<Contact> selectForPortalUsers(Set<Id> contactIds) {
        if (
            contactIds == null ||
            contactIds.isEmpty() ||
            !Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isAccessible()
        ) {
            return new List<Contact>();
        }
        return [
            SELECT Id, FirstName, LastName, Email, AccountId, PW_Volunteer_Status__c, PW_Preferred_Language__c
            FROM Contact
            WHERE Id IN :contactIds
            WITH USER_MODE
            ORDER BY Id
            LIMIT :MAX_ROWS
        ];
    }
}
