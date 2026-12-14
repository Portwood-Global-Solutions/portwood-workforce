/**
 * Handles `Contact` for portal sign-in (red team RT-02) and households (A15).
 *
 * A portal session proves who a volunteer is through the Contact and its email address, so:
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
 *
 * A Contact with no Account is private, so staff cannot be given access to it. After insert, and
 * after an update that sets a Volunteer Status or clears the Account, a volunteer with no Account
 * is given a household Account of their own through `People.assignHouseholds`. The nightly
 * `PW_HouseholdJob` catches any the trigger missed.
 *
 * A41 (RT-34): the public form holds the household step for the Contact it inserts (holdHouseholds,
 * then releaseHouseholds, in one transaction), so a known and an unknown email cost the guest the
 * same work. The Application Submitted follow-up, run by the Automated Process user, gives that
 * Contact its household instead.
 */
public inherited sharing class PW_ContactTriggerHandler extends PW_TriggerHandler {
    // True while the public form inserts its applicant; lasts one transaction at most.
    private static Boolean householdsHeld = false;

    /**
     * Holds the after-insert household step until releaseHouseholds, for Contacts whose household
     * is given later (the public form's applicant, A41).
     */
    public static void holdHouseholds() {
        householdsHeld = true;
    }

    /** Ends holdHouseholds, so Contacts inserted after this get their household at once again. */
    public static void releaseHouseholds() {
        householdsHeld = false;
    }
    /**
     * Ends sign-ins for Contacts about to be deleted or merged away.
     * @param oldMap Trigger.oldMap
     */
    protected override void beforeDelete(Map<Id, SObject> oldMap) {
        PW_IdentitySystem.endSignInsForContacts(oldMap.keySet());
    }

    /**
     * Gives new volunteers with no Account a household.
     * @param records Trigger.new
     */
    protected override void afterInsert(List<SObject> records) {
        if (!householdsHeld) {
            giveHouseholds(records, new Map<Id, SObject>());
        }
    }

    /**
     * Ends sign-ins for Contacts whose email address changed, and gives a household to volunteers
     * whose Volunteer Status was just set or whose Account was cleared.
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
        giveHouseholds(records, oldMap);
    }

    // A volunteer (a Contact with a Volunteer Status) with no Account needs a household: every one
    // after insert, and after update those whose status or Account just changed.
    private static void giveHouseholds(List<SObject> records, Map<Id, SObject> oldMap) {
        List<Id> volunteers = new List<Id>();
        for (SObject record : records) {
            Contact person = (Contact) record;
            Contact before = (Contact) oldMap.get(person.Id);
            Boolean justChanged =
                before == null ||
                before.PW_Volunteer_Status__c != person.PW_Volunteer_Status__c ||
                before.AccountId != null;
            if (String.isNotBlank(person.PW_Volunteer_Status__c) && person.AccountId == null && justChanged) {
                volunteers.add(person.Id);
            }
        }
        if (!volunteers.isEmpty()) {
            PW_PeopleServices.households().assignHouseholds(volunteers);
        }
    }
}
