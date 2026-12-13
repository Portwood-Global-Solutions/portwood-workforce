/**
 * Reads for the Core part of the Placements service (PLC-001): placements with the names a view
 * shows, the hours logged against them, placements that overlap a new one, and active placements
 * that end soon. Staff reads run in user mode. `PW_PlacementsCoreSystem` builds one in system mode
 * for the portal, and itself limits every read to the resolved person's own placements. The
 * queries are fixed text with binds for every value; only the access level changes.
 */
public inherited sharing class PW_PlacementsCoreSelector {
    /** The most placements one list answers. */
    public static final Integer MAX_ROWS = 2000;
    /** The most placements one reminder pass reads. */
    public static final Integer REMINDER_ROWS = 200;
    /** Statuses that close a placement for good. */
    public static final Set<String> CLOSED = new Set<String>{ 'Completed', 'Ended' };

    private static final String ACTIVE = 'Active';
    private static final String REJECTED = 'Rejected';
    private static final Date NO_END = Date.newInstance(4000, 12, 31);
    private static final String FIELDS =
        'SELECT Id, OwnerId, PW_Contact__c, PW_Contact__r.Name, PW_Role__c, PW_Role__r.Name, ' +
        'PW_Role__r.PW_Program__c, PW_Role__r.PW_Program__r.Name, PW_Role__r.PW_Program__r.PW_Chapter__c, ' +
        'PW_Supervisor_User__c, PW_Supervisor_User__r.Name, PW_Schedule__c, PW_Start_Date__c, PW_End_Date__c, ' +
        'PW_Status__c, PW_End_Reason__c, PW_Thanked_On__c, PW_Chapter__c FROM PW_Placement__c ';
    private static final String ORDER = ' ORDER BY PW_End_Date__c ASC NULLS LAST, PW_Start_Date__c ASC, Id ASC';
    private static final String BY_ID = FIELDS + 'WHERE Id = :placementId LIMIT 1';
    private static final String OF_CONTACT =
        FIELDS + 'WHERE PW_Contact__c = :contactId ORDER BY PW_Start_Date__c DESC, Id ASC LIMIT :rows';
    private static final String ENDING =
        FIELDS +
        'WHERE PW_Status__c = :active AND PW_End_Date__c >= :firstDay AND PW_End_Date__c <= :lastDay' +
        ORDER;
    private static final String OVERLAP =
        'SELECT Id FROM PW_Placement__c WHERE PW_Contact__c = :contactId AND PW_Role__c = :roleId ' +
        'AND Id != :exceptId AND PW_Status__c NOT IN :closed AND PW_Start_Date__c <= :lastDay ' +
        'AND (PW_End_Date__c = NULL OR PW_End_Date__c >= :firstDay) LIMIT 1';
    private static final String HOURS =
        'SELECT PW_Placement__c placementId, SUM(PW_Hours__c) total FROM PW_Time_Entry__c ' +
        'WHERE PW_Placement__c IN :placementIds AND PW_Status__c != :rejected GROUP BY PW_Placement__c';

    private final AccessLevel access;

    /**
     * Builds a selector that reads in the given mode.
     * @param access USER_MODE for staff, SYSTEM_MODE for the portal's own checked reads
     */
    public PW_PlacementsCoreSelector(AccessLevel access) {
        this.access = access;
    }

    /**
     * One placement with its names.
     * @param placementId the placement
     * @return the placement, or null when there is none to see
     */
    public PW_Placement__c byId(Id placementId) {
        List<PW_Placement__c> found = Database.queryWithBinds(
            BY_ID,
            new Map<String, Object>{ 'placementId' => placementId },
            access
        );
        return found.isEmpty() ? null : found[0];
    }

    /**
     * Placements for staff, by end date.
     * @param statuses the statuses to show; empty shows every status
     * @param roleIds the roles to show; empty shows every role
     * @param supervisorUserId the staff supervisor to show, or null for any
     * @return the placements, at most MAX_ROWS
     */
    public List<PW_Placement__c> filtered(Set<String> statuses, Set<Id> roleIds, Id supervisorUserId) {
        List<String> conditions = new List<String>();
        if (!statuses.isEmpty()) {
            conditions.add('PW_Status__c IN :statuses');
        }
        if (!roleIds.isEmpty()) {
            conditions.add('PW_Role__c IN :roleIds');
        }
        if (supervisorUserId != null) {
            conditions.add('PW_Supervisor_User__c = :supervisorUserId');
        }
        String query =
            FIELDS +
            (conditions.isEmpty() ? '' : 'WHERE ' + String.join(conditions, ' AND ')) +
            ORDER +
            ' LIMIT :rows';
        return Database.queryWithBinds(
            query,
            new Map<String, Object>{
                'statuses' => statuses,
                'roleIds' => roleIds,
                'supervisorUserId' => supervisorUserId,
                'rows' => MAX_ROWS
            },
            access
        );
    }

    /**
     * A person's own placements, newest first.
     * @param contactId the person
     * @return the placements, at most MAX_ROWS
     */
    public List<PW_Placement__c> ofContact(Id contactId) {
        return Database.queryWithBinds(
            OF_CONTACT,
            new Map<String, Object>{ 'contactId' => contactId, 'rows' => MAX_ROWS },
            access
        );
    }

    /**
     * Whether the draft's person already has an open placement in its role that shares a day with
     * its term. The placement being changed never overlaps itself.
     * @param draft the placement's person, role, term, and Id when it is a change
     * @return true when another placement overlaps
     */
    public Boolean overlaps(PW_PlacementDraftDto draft) {
        List<PW_Placement__c> found = Database.queryWithBinds(
            OVERLAP,
            new Map<String, Object>{
                'contactId' => draft.contactId,
                'roleId' => draft.roleId,
                'exceptId' => draft.placementId,
                'closed' => CLOSED,
                'firstDay' => draft.startDate,
                'lastDay' => draft.endDate ?? NO_END
            },
            access
        );
        return !found.isEmpty();
    }

    /**
     * Active placements that end between two days, by end date.
     * @param firstDay the first day, inclusive
     * @param lastDay the last day, inclusive
     * @return at most REMINDER_ROWS placements
     */
    public List<PW_Placement__c> endingBetween(Date firstDay, Date lastDay) {
        Map<String, Object> binds = endingBinds(firstDay, lastDay);
        binds.put('rows', REMINDER_ROWS);
        return Database.queryWithBinds(ENDING + ' LIMIT :rows', binds, access);
    }

    /**
     * Every active placement that ends between two days, for a batch.
     * @param firstDay the first day, inclusive
     * @param lastDay the last day, inclusive
     * @return the query locator
     */
    public Database.QueryLocator endingLocator(Date firstDay, Date lastDay) {
        return Database.getQueryLocatorWithBinds(ENDING, endingBinds(firstDay, lastDay), access);
    }

    /**
     * The hours logged against each placement, leaving out hours that were not approved.
     * @param placementIds the placements
     * @return hours by placement; a placement with none is left out
     */
    public Map<Id, Decimal> hoursByPlacement(Set<Id> placementIds) {
        Map<Id, Decimal> totals = new Map<Id, Decimal>();
        if (placementIds.isEmpty()) {
            return totals;
        }
        for (
            AggregateResult row : (List<AggregateResult>) Database.queryWithBinds(
                HOURS,
                new Map<String, Object>{ 'placementIds' => placementIds, 'rejected' => REJECTED },
                access
            )
        ) {
            totals.put((Id) row.get('placementId'), (Decimal) row.get('total'));
        }
        return totals;
    }

    /**
     * Placements as views, in the order given.
     * @param records the placements, read with this selector's fields
     * @param hours the hours by placement
     * @return one view per placement
     */
    public static List<PW_PlacementViewDto> views(List<PW_Placement__c> records, Map<Id, Decimal> hours) {
        List<PW_PlacementViewDto> result = new List<PW_PlacementViewDto>();
        for (PW_Placement__c record : records) {
            PW_PlacementViewDto view = new PW_PlacementViewDto();
            view.placementId = record.Id;
            view.contactId = record.PW_Contact__c;
            view.contactName = record.PW_Contact__r?.Name;
            view.roleName = record.PW_Role__r?.Name;
            view.supervisorName = record.PW_Supervisor_User__r?.Name;
            view.scheduleText = record.PW_Schedule__c;
            view.startDate = record.PW_Start_Date__c;
            view.endDate = record.PW_End_Date__c;
            view.status = record.PW_Status__c;
            view.endReason = record.PW_End_Reason__c;
            view.hoursThisTerm = hours.get(record.Id) ?? 0;
            result.add(view);
        }
        return result;
    }

    /**
     * The Ids of some placements.
     * @param records the placements
     * @return their Ids
     */
    public static Set<Id> idsOf(List<PW_Placement__c> records) {
        return new Map<Id, PW_Placement__c>(records).keySet();
    }

    private static Map<String, Object> endingBinds(Date firstDay, Date lastDay) {
        return new Map<String, Object>{ 'active' => ACTIVE, 'firstDay' => firstDay, 'lastDay' => lastDay };
    }
}
