/**
 * Reads and saves for ProviderSlots.recordCheckConsent (A38): the one read of the checks waiting on
 * consent, and the one guarded save of Authorization Form and Authorized On.
 *
 * Why system mode and without sharing: Authorization Form and Authorized On are system-managed, so
 * no permission set may edit them, and the person who signs the form (or their guardian) never has
 * access to Background Checks. Waiver.signWaiver calls this, through PW_ProviderSlotsConsentService,
 * only for checks it has already scoped to the signer and their minors, and the service writes a
 * form only on a check that is still at Consent Needed and belongs to the given person. Nothing
 * else on the check changes, and the save runs with PW_ProviderSlotsGuard on.
 */
public without sharing class PW_ProviderSlotsConsentSystem {
    private static final String WAITING = 'Consent Needed';

    /**
     * The given checks that still wait on consent, by Id.
     * @param checkIds the checks
     * @return each check still at Consent Needed, with its person
     */
    public static Map<Id, PW_Background_Check__c> waitingChecks(Set<Id> checkIds) {
        return new Map<Id, PW_Background_Check__c>(
            [
                SELECT Id, PW_Contact__c
                FROM PW_Background_Check__c
                WHERE Id IN :checkIds AND PW_Status__c = :WAITING
                WITH SYSTEM_MODE
            ]
        );
    }

    /**
     * Saves Authorization Form and Authorized On on the checks, with the guard on. One failed row
     * never stops the rest.
     * @param rows each check's Id, Authorization Form, and Authorized On only
     * @return one save result per row, in order
     */
    public static List<Database.SaveResult> save(List<PW_Background_Check__c> rows) {
        if (rows.isEmpty()) {
            return new List<Database.SaveResult>();
        }
        PW_ProviderSlotsGuard.turnOn();
        try {
            return Database.update(rows, false, AccessLevel.SYSTEM_MODE);
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
    }
}
