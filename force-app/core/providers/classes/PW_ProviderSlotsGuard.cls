/**
 * Keeps the fields that only Portwood code may change (A32, RT-27 and RT-19). Portwood code turns
 * the guard on only around its own saves (`turnOn`, then `turnOff` in a finally block). A before insert and
 * before update trigger calls `check`: while the guard is off, a record whose guarded fields changed,
 * or one inserted with a status other than the first, gets PW_Error_Prv_Portwood_Only.
 *
 * It reads nothing (rule D16), so 200 records cost no query, and it never looks at
 * PW_Trigger_Setting__c, so no setting switches it off.
 */
public inherited sharing class PW_ProviderSlotsGuard {
    /** The error a change made outside Portwood code gets. */
    public static final String LABEL_PORTWOOD_ONLY = 'PW_Error_Prv_Portwood_Only';
    /** Background Checks: Status and Person change only through Portwood; a new check starts at Consent Needed. */
    public static final Rule BACKGROUND_CHECK = new Rule(
        new List<SObjectField>{ PW_Background_Check__c.PW_Status__c, PW_Background_Check__c.PW_Contact__c },
        PW_Background_Check__c.PW_Status__c,
        'Consent Needed'
    );

    // How many Portwood saves are under way; the guard is on while it is above zero.
    private static Integer openSaves = 0;

    /** Turns the guard on for a Portwood save. Pair each call with `turnOff` in a finally block. */
    public static void turnOn() {
        openSaves++;
    }

    /** Turns the guard off again after a Portwood save. */
    public static void turnOff() {
        openSaves = Math.max(openSaves - 1, 0);
    }

    /**
     * Whether a Portwood save is under way.
     * @return true while the guard is on
     */
    public static Boolean isOn() {
        return openSaves > 0;
    }

    /**
     * Refuses changes made outside Portwood code. Call it from a before insert and before update
     * trigger.
     * @param records Trigger.new
     * @param oldMap Trigger.oldMap, or null on insert
     * @param rule the fields to keep and the first status
     */
    public static void check(List<SObject> records, Map<Id, SObject> oldMap, Rule rule) {
        if (isOn()) {
            return;
        }
        String message;
        for (SObject record : records) {
            SObject old = oldMap?.get(record.Id);
            if (old == null ? rule.startsElsewhere(record) : rule.changed(record, old)) {
                message = message ?? PW_Exception.labelText(LABEL_PORTWOOD_ONLY);
                record.addError(message);
            }
        }
    }

    /** The fields only Portwood code may change on one object, and the status a new record starts at. */
    public class Rule {
        private final List<SObjectField> guarded;
        private final SObjectField statusField;
        private final String firstStatus;

        /**
         * Describes what to keep.
         * @param guarded the fields only Portwood code may change
         * @param statusField the status field
         * @param firstStatus the status a record saved outside Portwood code must start at
         */
        public Rule(List<SObjectField> guarded, SObjectField statusField, String firstStatus) {
            this.guarded = guarded;
            this.statusField = statusField;
            this.firstStatus = firstStatus;
        }

        private Boolean startsElsewhere(SObject record) {
            Object status = record.get(statusField);
            return status != null && status != firstStatus;
        }

        private Boolean changed(SObject record, SObject old) {
            for (SObjectField field : guarded) {
                if (record.get(field) != old.get(field)) {
                    return true;
                }
            }
            return false;
        }
    }
}
