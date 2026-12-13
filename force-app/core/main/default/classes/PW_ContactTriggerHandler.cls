/**
 * Handles `Contact` for portal sign-in (red team RT-02). A portal session proves who a volunteer
 * is through the Contact and its email address, so:
 *
 * - Before delete (which also runs for the records a merge removes): revokes the Contact's
 *   sessions and closes its open sign-in challenges, before a merge moves them to the surviving
 *   Contact.
 * - After update: when the email address really changes (not only its case or spaces), revokes the
 *   Contact's sessions and closes its open challenges, because the old address may now belong to
 *   someone else.
 *
 * `PW_IdentityResolver` also refuses a session whose Contact or address no longer matches, so a
 * bypassed trigger still fails closed.
 */
public inherited sharing class PW_ContactTriggerHandler extends PW_TriggerHandler {
    /**
     * Ends sign-ins for Contacts about to be deleted or merged away.
     * @param oldMap Trigger.oldMap
     */
    protected override void beforeDelete(Map<Id, SObject> oldMap) {
        PW_IdentitySystem.endSignInsForContacts(oldMap.keySet());
    }

    /**
     * Ends sign-ins for Contacts whose email address changed.
     * @param records Trigger.new
     * @param oldMap Trigger.oldMap
     */
    protected override void afterUpdate(List<SObject> records, Map<Id, SObject> oldMap) {
        Set<Id> changed = new Set<Id>();
        for (SObject record : records) {
            Contact person = (Contact) record;
            Contact before = (Contact) oldMap.get(person.Id);
            if (!PW_Digest.normalizeEmail(person.Email).equals(PW_Digest.normalizeEmail(before.Email))) {
                changed.add(person.Id);
            }
        }
        if (!changed.isEmpty()) {
            PW_IdentitySystem.endSignInsForContacts(changed);
        }
    }
}
