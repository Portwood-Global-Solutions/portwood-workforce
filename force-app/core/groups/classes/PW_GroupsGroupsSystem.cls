/**
 * Record access for the portal's group operations: the group a signed-in volunteer leads, the
 * Contacts that volunteer may add to it, and the Group Member and Contact records those operations
 * write.
 *
 * Why system mode and without sharing: portal requests run as the site guest user (small org mode)
 * or a portal user without object permissions for other people's records, by design (see the
 * guest-safe endpoint standards), yet a group leader must read and change their own group's list.
 * Only PW_GroupsGroupsService calls this class, after PW_IdentityResolver has resolved the
 * session. Every query is filtered by the resolved leader's Contact Id, or by Ids already checked
 * against that leader's group or household, and nothing here returns records to a client.
 */
public without sharing class PW_GroupsGroupsSystem {
    private static final String WAIVER_VALID = 'Valid';

    /**
     * Reads the active group the signed-in volunteer leads, newest first, with its members. Fails
     * closed: no identity or no self scope is refused before any query.
     * @param identity the resolved portal identity
     * @return the group
     */
    public static PW_Volunteer_Group__c groupLedBy(PW_Identity identity) {
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('No signed-in volunteer');
        }
        PW_Volunteer_Group__c ledGroup = groupLedBy(identity.contactId);
        if (ledGroup == null) {
            throw PW_Exception.validation('PW_Error_Grp_Not_Leader', 'The volunteer leads no active group');
        }
        return ledGroup;
    }

    /**
     * Finds a Group Member in the leader's group. One in another group answers exactly as one that
     * no longer exists, Not Found, with the same one query (red team RT-41).
     * @param groupId the leader's group
     * @param memberId the Group Member Id the browser sent
     * @return the Group Member
     */
    public static PW_Group_Member__c memberInGroup(Id groupId, Id memberId) {
        List<PW_Group_Member__c> found = [
            SELECT Id, PW_Contact__c, PW_Member_Type__c
            FROM PW_Group_Member__c
            WHERE Id = :memberId AND PW_Volunteer_Group__c = :groupId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (found.isEmpty()) {
            throw PW_GroupsGroupsRules.notFound('The Group Member is not in the leader\'s group');
        }
        return found[0];
    }

    /**
     * Reads a group's members other than its leader, by name, up to a count (A46: a group is never
     * read whole).
     * @param groupId the group
     * @param leaderContactId the leader, whose own rows come with the group
     * @param maxRows the most members to read
     * @return the members, by name
     */
    public static List<PW_Group_Member__c> otherMembers(Id groupId, Id leaderContactId, Integer maxRows) {
        return [
            SELECT
                Id,
                PW_Contact__c,
                PW_Member_Type__c,
                PW_Contact__r.Name,
                PW_Contact__r.Birthdate,
                PW_Contact__r.PW_Guardian__c,
                PW_Contact__r.PW_Hours_This_Year__c
            FROM PW_Group_Member__c
            WHERE PW_Volunteer_Group__c = :groupId AND PW_Contact__c != :leaderContactId
            WITH SYSTEM_MODE
            ORDER BY PW_Contact__r.Name ASC, Id ASC
            LIMIT :maxRows
        ];
    }

    /**
     * Reads a group's members for some Contacts only: the people a call names and their guardians.
     * @param groupId the group
     * @param contactIds the Contacts
     * @return their Group Members in the group
     */
    public static List<PW_Group_Member__c> membersFor(Id groupId, Set<Id> contactIds) {
        return [
            SELECT Id, PW_Contact__c, PW_Member_Type__c
            FROM PW_Group_Member__c
            WHERE PW_Volunteer_Group__c = :groupId AND PW_Contact__c IN :contactIds
            WITH SYSTEM_MODE
        ];
    }

    /**
     * Reads the active group a Contact leads, newest first, with its member count and only the
     * leader's own member rows; the other members are read apart, at most 200 (A46).
     * @param leaderContactId the signed-in volunteer's Contact
     * @return the group, or null when the Contact leads no active group
     */
    public static PW_Volunteer_Group__c groupLedBy(Id leaderContactId) {
        List<PW_Volunteer_Group__c> groups = [
            SELECT
                Id,
                Name,
                PW_Group_Type__c,
                PW_Leader__c,
                PW_Leader__r.Id,
                PW_Leader__r.Name,
                PW_Leader__r.AccountId,
                PW_Leader__r.Birthdate,
                PW_Leader__r.PW_Guardian__c,
                PW_Leader__r.PW_Manages_Household__c,
                PW_Account__c,
                PW_Active__c,
                PW_Member_Count__c,
                PW_Hours_This_Year__c,
                (
                    SELECT
                        Id,
                        PW_Contact__c,
                        PW_Member_Type__c,
                        PW_Contact__r.Name,
                        PW_Contact__r.Birthdate,
                        PW_Contact__r.PW_Guardian__c,
                        PW_Contact__r.PW_Hours_This_Year__c
                    FROM PW_Members__r
                    WHERE PW_Contact__c = :leaderContactId
                    ORDER BY CreatedDate ASC, Id ASC
                )
            FROM PW_Volunteer_Group__c
            WHERE PW_Leader__c = :leaderContactId AND PW_Active__c = TRUE
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT 1
        ];
        return groups.isEmpty() ? null : groups[0];
    }

    /**
     * Reads the Contacts a leader may add by Id: people they are guardian for, and, when they
     * manage their household, people in the same household Account.
     * @param contactIds the Contact Ids the browser sent
     * @param leaderContactId the signed-in leader's Contact
     * @param householdAccountId the leader's household Account, or null when they manage none
     * @return the Contacts among the Ids the leader may add, by Id
     */
    public static Map<Id, Contact> contactsInLeaderScope(
        Set<Id> contactIds,
        Id leaderContactId,
        Id householdAccountId
    ) {
        return new Map<Id, Contact>(
            [
                SELECT Id, Name, FirstName, LastName, Birthdate, PW_Guardian__c, PW_Hours_This_Year__c
                FROM Contact
                WHERE
                    Id IN :contactIds
                    AND (PW_Guardian__c = :leaderContactId
                    OR (AccountId != NULL
                    AND AccountId = :householdAccountId))
                WITH SYSTEM_MODE
            ]
        );
    }

    /**
     * Says whether any Contact uses one of these emails. Read in system mode, so a Contact the
     * leader cannot see still counts (red team RT-39).
     * @param normalizedEmails lowercase, trimmed emails
     * @return true when at least one Contact has one of them
     */
    public static Boolean anyContactUses(Set<String> normalizedEmails) {
        return ![SELECT Id FROM Contact WHERE Email IN :normalizedEmails WITH SYSTEM_MODE LIMIT 1].isEmpty();
    }

    /**
     * Reads Group Members by Id, with the group each belongs to.
     * @param memberIds the Group Member Ids
     * @return the members that exist
     */
    public static List<PW_Group_Member__c> membersById(Set<Id> memberIds) {
        return [
            SELECT Id, PW_Volunteer_Group__c, PW_Contact__c, PW_Member_Type__c
            FROM PW_Group_Member__c
            WHERE Id IN :memberIds
            WITH SYSTEM_MODE
        ];
    }

    /**
     * Finds the Contacts with a current waiver: a Valid Waiver Signature that has not expired.
     * @param contactIds the Contact Ids, all in the leader's group
     * @return the Contacts among them with a current waiver
     */
    public static Set<Id> contactsWithCurrentWaiver(Set<Id> contactIds) {
        Set<Id> current = new Set<Id>();
        if (contactIds.isEmpty()) {
            return current;
        }
        Date today = Date.today();
        for (PW_Waiver_Acceptance__c waiver : [
            SELECT PW_Contact__c
            FROM PW_Waiver_Acceptance__c
            WHERE
                PW_Contact__c IN :contactIds
                AND PW_Status__c = :WAIVER_VALID
                AND (PW_Expires_On__c = NULL
                OR PW_Expires_On__c >= :today)
            WITH SYSTEM_MODE
        ]) {
            current.add(waiver.PW_Contact__c);
        }
        return current;
    }

    /**
     * Saves the new Contacts a leader adds to their group.
     * @param contacts unsaved Contacts
     */
    public static void insertContacts(List<Contact> contacts) {
        if (!contacts.isEmpty()) {
            Database.insert(contacts, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * Saves new Group Members in the leader's group.
     * @param members unsaved Group Members
     */
    public static void insertMembers(List<PW_Group_Member__c> members) {
        if (!members.isEmpty()) {
            Database.insert(members, AccessLevel.SYSTEM_MODE);
        }
    }

    /**
     * Deletes a Group Member from the leader's group. The member's Contact stays.
     * @param member the Group Member, already checked to be in the leader's group
     */
    public static void deleteMember(PW_Group_Member__c member) {
        Database.delete(member, AccessLevel.SYSTEM_MODE);
    }
}
