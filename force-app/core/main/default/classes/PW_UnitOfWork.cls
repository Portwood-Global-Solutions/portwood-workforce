/**
 * Collects the records a service changes and saves them together inside a savepoint, with as few
 * DML statements as possible. If any step fails, the whole unit rolls back and the error is
 * rethrown.
 *
 * - Inserts run in up to three levels: records whose registered parents are saved go first, then
 *   their children, then grandchildren. A child registered against an unsaved parent gets the
 *   parent's new Id. Each level is one DML statement with records sorted in object order.
 * - Updates run as one statement in object order; deletes as one statement in reverse order.
 * - Platform events registered with `registerPublish` publish after the DML succeeds.
 *
 * DML runs in user mode. One statement can hold at most ten object types, a platform limit.
 */
public inherited sharing class PW_UnitOfWork {
    /** Parent-child levels of new records one unit can insert. */
    public static final Integer MAX_INSERT_LEVELS = 3;

    private final List<Schema.SObjectType> order;
    private final Map<Schema.SObjectType, List<SObject>> inserts = new Map<Schema.SObjectType, List<SObject>>();
    private final Map<Schema.SObjectType, Map<Id, SObject>> updates = new Map<Schema.SObjectType, Map<Id, SObject>>();
    private final Map<Schema.SObjectType, Map<Id, SObject>> deletes = new Map<Schema.SObjectType, Map<Id, SObject>>();
    private final List<Relationship> relationships = new List<Relationship>();
    private final List<SObject> events = new List<SObject>();

    /**
     * Builds a unit of work for objects saved in the given order (parents first).
     * @param objectOrder every object the unit will save, parents before children
     */
    public PW_UnitOfWork(List<Schema.SObjectType> objectOrder) {
        require(objectOrder != null && !objectOrder.isEmpty(), 'PW_UnitOfWork needs the object order');
        this.order = objectOrder.clone();
        for (Schema.SObjectType objectType : order) {
            inserts.put(objectType, new List<SObject>());
            updates.put(objectType, new Map<Id, SObject>());
            deletes.put(objectType, new Map<Id, SObject>());
        }
    }

    /**
     * Registers a new record to insert.
     * @param record the unsaved record
     */
    public void registerNew(SObject record) {
        require(record != null && record.Id == null, 'registerNew takes an unsaved record');
        inserts.get(known(record)).add(record);
    }

    /**
     * Registers a new record whose lookup points at a parent that may not be saved yet.
     * @param record the unsaved child record
     * @param lookupField the child field that holds the parent Id
     * @param parent the parent record, saved or registered in this unit
     */
    public void registerNew(SObject record, Schema.SObjectField lookupField, SObject parent) {
        registerNew(record);
        registerRelationship(record, lookupField, parent);
    }

    /**
     * Sets a lookup on a new record to a parent's Id when the parent is saved.
     * @param record a new record registered in this unit
     * @param lookupField the field that holds the parent Id
     * @param parent the parent record, saved or registered in this unit
     */
    public void registerRelationship(SObject record, Schema.SObjectField lookupField, SObject parent) {
        require(
            record != null && lookupField != null && parent != null,
            'registerRelationship needs a record, a field, and a parent'
        );
        relationships.add(new Relationship(record, lookupField, parent));
    }

    /**
     * Registers a saved record to update. Registering the same record twice keeps the last copy.
     * @param record the record, with its Id
     */
    public void registerDirty(SObject record) {
        require(record != null && record.Id != null, 'registerDirty takes a saved record');
        updates.get(known(record)).put(record.Id, record);
    }

    /**
     * Registers a saved record to delete.
     * @param record the record, with its Id
     */
    public void registerDeleted(SObject record) {
        require(record != null && record.Id != null, 'registerDeleted takes a saved record');
        deletes.get(known(record)).put(record.Id, record);
    }

    /**
     * Registers a platform event to publish after the DML succeeds.
     * @param event the event
     */
    public void registerPublish(SObject event) {
        require(event != null, 'registerPublish takes an event');
        events.add(event);
    }

    /**
     * Saves everything, then publishes events. Rolls back and rethrows on any failure.
     */
    public void commitWork() {
        System.Savepoint savepoint = Database.setSavepoint();
        try {
            insertLevel();
            insertLevel();
            insertLevel();
            require(pendingInserts().isEmpty(), 'New records are nested deeper than ' + MAX_INSERT_LEVELS + ' levels');
            List<SObject> dirty = inOrder(updates, false);
            if (!dirty.isEmpty()) {
                Database.update(dirty, AccessLevel.USER_MODE);
            }
            List<SObject> removed = inOrder(deletes, true);
            if (!removed.isEmpty()) {
                Database.delete(removed, AccessLevel.USER_MODE);
            }
            if (!events.isEmpty()) {
                EventBus.publish(events);
            }
        } catch (Exception error) {
            Database.rollback(savepoint);
            throw error;
        }
    }

    private void insertLevel() {
        List<SObject> ready = new List<SObject>();
        for (SObject record : pendingInserts()) {
            if (parentsSaved(record)) {
                ready.add(record);
            }
        }
        if (ready.isEmpty()) {
            return;
        }
        for (Relationship link : relationships) {
            link.resolveIfReady();
        }
        Database.insert(ready, AccessLevel.USER_MODE);
    }

    private List<SObject> pendingInserts() {
        List<SObject> pending = new List<SObject>();
        for (Schema.SObjectType objectType : order) {
            for (SObject record : inserts.get(objectType)) {
                if (record.Id == null) {
                    pending.add(record);
                }
            }
        }
        return pending;
    }

    private Boolean parentsSaved(SObject record) {
        for (Relationship link : relationships) {
            if (link.record === record && link.parent.Id == null) {
                return false;
            }
        }
        return true;
    }

    private List<SObject> inOrder(Map<Schema.SObjectType, Map<Id, SObject>> byType, Boolean reverse) {
        List<SObject> records = new List<SObject>();
        for (Integer i = 0; i < order.size(); i++) {
            Schema.SObjectType objectType = reverse ? order[order.size() - 1 - i] : order[i];
            records.addAll(byType.get(objectType).values());
        }
        return records;
    }

    private Schema.SObjectType known(SObject record) {
        Schema.SObjectType objectType = record.getSObjectType();
        require(inserts.containsKey(objectType), 'Object ' + objectType + ' is not in this unit of work');
        return objectType;
    }

    private static void require(Boolean condition, String message) {
        if (!condition) {
            throw new PW_Exception(message);
        }
    }

    private class Relationship {
        private final SObject record;
        private final Schema.SObjectField lookupField;
        private final SObject parent;

        private Relationship(SObject record, Schema.SObjectField lookupField, SObject parent) {
            this.record = record;
            this.lookupField = lookupField;
            this.parent = parent;
        }

        private void resolveIfReady() {
            if (record.Id == null && parent.Id != null) {
                record.put(lookupField, parent.Id);
            }
        }
    }
}
