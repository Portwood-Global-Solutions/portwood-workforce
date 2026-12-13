/**
 * Base class for every Portwood trigger handler. A trigger holds one line,
 * `new PW_<Object>TriggerHandler().run();`, and the handler overrides only the events it needs.
 *
 * A handler is skipped when the `PW_Trigger_Setting__c` hierarchy setting for the running user
 * has Bypass All checked or lists the object in Bypassed Objects, or when code calls
 * `PW_TriggerHandler.bypass(objectApiName)` for the rest of the transaction.
 */
public virtual inherited sharing class PW_TriggerHandler {
    private static final Set<String> TRANSACTION_BYPASSES = new Set<String>();

    private System.TriggerOperation operation;
    private List<SObject> newRecords;
    private List<SObject> oldRecords;
    private Map<Id, SObject> oldRecordMap;
    private Schema.SObjectType sObjectType;
    private Boolean contextSet = false;

    /** Events that reached the base class because the handler did not override them. */
    @TestVisible
    private List<System.TriggerOperation> unhandled = new List<System.TriggerOperation>();

    /**
     * Runs the handler method for the current trigger event, unless the object is bypassed.
     */
    public void run() {
        loadContext();
        if (isBypassed(sObjectType)) {
            return;
        }
        dispatch();
    }

    /**
     * Sets the trigger context by hand, for tests of handlers outside a trigger.
     * @param op the trigger event to simulate
     * @param newList Trigger.new for the event, or null
     * @param oldList Trigger.old for the event, or null
     * @return this handler
     */
    @TestVisible
    private PW_TriggerHandler withContext(System.TriggerOperation op, List<SObject> newList, List<SObject> oldList) {
        this.operation = op;
        this.newRecords = newList == null ? new List<SObject>() : newList;
        this.oldRecords = oldList == null ? new List<SObject>() : oldList;
        this.oldRecordMap = mapById(this.oldRecords);
        this.sObjectType = typeOf(this.newRecords, this.oldRecords);
        this.contextSet = true;
        return this;
    }

    /**
     * Skips handlers for an object for the rest of this transaction.
     * @param objectApiName API name, for example `PW_Shift__c`
     */
    public static void bypass(String objectApiName) {
        if (String.isNotBlank(objectApiName)) {
            TRANSACTION_BYPASSES.add(objectApiName.trim().toLowerCase());
        }
    }

    /**
     * Ends a transaction bypass set with `bypass`.
     * @param objectApiName API name, for example `PW_Shift__c`
     */
    public static void clearBypass(String objectApiName) {
        if (String.isNotBlank(objectApiName)) {
            TRANSACTION_BYPASSES.remove(objectApiName.trim().toLowerCase());
        }
    }

    /**
     * Says whether handlers for an object are skipped for the running user right now.
     * @param objectType the object
     * @return true when bypassed by the setting or by `bypass`
     */
    public static Boolean isBypassed(Schema.SObjectType objectType) {
        if (objectType == null) {
            return false;
        }
        String apiName = objectType.getDescribe(SObjectDescribeOptions.DEFERRED).getName().toLowerCase();
        if (TRANSACTION_BYPASSES.contains(apiName)) {
            return true;
        }
        PW_Trigger_Setting__c setting = PW_Trigger_Setting__c.getInstance();
        if (setting == null) {
            return false;
        }
        if (setting.PW_Bypass_All__c == true) {
            return true;
        }
        return settingObjects(setting.PW_Bypassed_Objects__c).contains(apiName);
    }

    /**
     * Before insert. Override to handle.
     * @param records Trigger.new
     */
    protected virtual void beforeInsert(List<SObject> records) {
        unhandled.add(System.TriggerOperation.BEFORE_INSERT);
    }

    /**
     * Before update. Override to handle.
     * @param records Trigger.new
     * @param oldMap Trigger.oldMap
     */
    protected virtual void beforeUpdate(List<SObject> records, Map<Id, SObject> oldMap) {
        unhandled.add(System.TriggerOperation.BEFORE_UPDATE);
    }

    /**
     * Before delete. Override to handle.
     * @param oldMap Trigger.oldMap
     */
    protected virtual void beforeDelete(Map<Id, SObject> oldMap) {
        unhandled.add(System.TriggerOperation.BEFORE_DELETE);
    }

    /**
     * After insert. Override to handle.
     * @param records Trigger.new
     */
    protected virtual void afterInsert(List<SObject> records) {
        unhandled.add(System.TriggerOperation.AFTER_INSERT);
    }

    /**
     * After update. Override to handle.
     * @param records Trigger.new
     * @param oldMap Trigger.oldMap
     */
    protected virtual void afterUpdate(List<SObject> records, Map<Id, SObject> oldMap) {
        unhandled.add(System.TriggerOperation.AFTER_UPDATE);
    }

    /**
     * After delete. Override to handle.
     * @param oldMap Trigger.oldMap
     */
    protected virtual void afterDelete(Map<Id, SObject> oldMap) {
        unhandled.add(System.TriggerOperation.AFTER_DELETE);
    }

    /**
     * After undelete. Override to handle.
     * @param records Trigger.new
     */
    protected virtual void afterUndelete(List<SObject> records) {
        unhandled.add(System.TriggerOperation.AFTER_UNDELETE);
    }

    private void loadContext() {
        if (contextSet) {
            return;
        }
        if (!Trigger.isExecuting) {
            throw new PW_Exception('PW_TriggerHandler.run() was called outside a trigger');
        }
        operation = Trigger.operationType;
        newRecords = Trigger.new == null ? new List<SObject>() : Trigger.new;
        oldRecords = Trigger.old == null ? new List<SObject>() : Trigger.old;
        oldRecordMap = mapById(oldRecords);
        sObjectType = typeOf(newRecords, oldRecords);
    }

    private void dispatch() {
        switch on operation {
            when BEFORE_INSERT {
                beforeInsert(newRecords);
            }
            when BEFORE_UPDATE {
                beforeUpdate(newRecords, oldRecordMap);
            }
            when BEFORE_DELETE {
                beforeDelete(oldRecordMap);
            }
            when AFTER_INSERT {
                afterInsert(newRecords);
            }
            when AFTER_UPDATE {
                afterUpdate(newRecords, oldRecordMap);
            }
            when AFTER_DELETE {
                afterDelete(oldRecordMap);
            }
            when AFTER_UNDELETE {
                afterUndelete(newRecords);
            }
        }
    }

    private static Schema.SObjectType typeOf(List<SObject> newList, List<SObject> oldList) {
        List<SObject> sample = newList.isEmpty() ? oldList : newList;
        return sample.isEmpty() ? null : sample[0].getSObjectType();
    }

    private static Map<Id, SObject> mapById(List<SObject> records) {
        Map<Id, SObject> byId = new Map<Id, SObject>();
        for (SObject record : records) {
            if (record.Id != null) {
                byId.put(record.Id, record);
            }
        }
        return byId;
    }

    private static Set<String> settingObjects(String commaSeparated) {
        Set<String> names = new Set<String>();
        if (String.isBlank(commaSeparated)) {
            return names;
        }
        for (String name : commaSeparated.split(',')) {
            if (String.isNotBlank(name)) {
                names.add(name.trim().toLowerCase());
            }
        }
        return names;
    }
}
