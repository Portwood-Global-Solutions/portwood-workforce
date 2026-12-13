/**
 * The records a step's rules make besides the plan's own (household Accounts, card SET-009), and the
 * lookups that wait for a record's Id: a person's household Account, or a minor's guardian made in
 * the same step. PW_SampleDataJob inserts the new parents before the step's records and saves the
 * waiting lookups after them.
 */
public with sharing class PW_SampleDataLinks {
    private List<SObject> parents = new List<SObject>();
    private List<Link> waiting = new List<Link>();

    private class Link {
        private SObject child;
        private String field;
        private SObject parent;
    }

    /**
     * Adds a record for the job to insert before the step's records.
     * @param parent the new record
     */
    public void addParent(SObject parent) {
        parents.add(parent);
    }

    /**
     * Points a lookup at a record that has no Id yet; the job fills it once the record is inserted.
     * @param child the record with the lookup
     * @param field the lookup field
     * @param parent the record it points at
     */
    public void link(SObject child, String field, SObject parent) {
        Link waiter = new Link();
        waiter.child = child;
        waiter.field = field;
        waiter.parent = parent;
        waiting.add(waiter);
    }

    /**
     * Inserts the new parents in system mode, with the business record type on an Account in an org
     * with more than one, keeps their Ids for later parent rules, and fills the lookups that point
     * at them.
     * @param state the job's state, which keeps the Ids made so far by object
     */
    public void insertParents(PW_SampleDataRules.State state) {
        useBusinessType(parents);
        if (!parents.isEmpty()) {
            Database.insert(parents, true, AccessLevel.SYSTEM_MODE);
        }
        for (SObject parent : parents) {
            String objectName = parent.getSObjectType().getDescribe(SObjectDescribeOptions.DEFERRED).getName();
            if (!state.ids.containsKey(objectName)) {
                state.ids.put(objectName, new List<Id>());
            }
            state.ids.get(objectName).add(parent.Id);
        }
        parents = new List<SObject>();
        fillWaiting();
    }

    /**
     * Sets the business record type on each Account, when the org has more than one Account record
     * type (PW_SampleDataJob.businessAccountType).
     * @param records the records about to be inserted, of any object
     */
    public static void useBusinessType(List<SObject> records) {
        Id accountType = PW_SampleDataJob.businessAccountType();
        for (SObject record : accountType == null ? new List<SObject>() : records) {
            if (record.getSObjectType() == Account.SObjectType) {
                record.put('RecordTypeId', accountType);
            }
        }
    }

    /**
     * After the step's records are inserted: fills the lookups that pointed at one of them and saves
     * those changes in one update.
     */
    public void saveWaiting() {
        Map<Id, SObject> changes = new Map<Id, SObject>();
        for (Link waiter : waiting) {
            Id childId = waiter.child.Id;
            if (childId == null) {
                continue;
            }
            if (!changes.containsKey(childId)) {
                changes.put(childId, childId.getSObjectType().newSObject(childId));
            }
            changes.get(childId).put(waiter.field, waiter.parent.Id);
        }
        waiting = new List<Link>();
        if (!changes.isEmpty()) {
            Database.update(changes.values(), true, AccessLevel.SYSTEM_MODE);
        }
    }

    // Fills the lookups whose record now has an Id on children not yet inserted.
    private void fillWaiting() {
        List<Link> still = new List<Link>();
        for (Link waiter : waiting) {
            if (waiter.parent.Id == null) {
                still.add(waiter);
            } else {
                waiter.child.put(waiter.field, waiter.parent.Id);
            }
        }
        waiting = still;
    }
}
