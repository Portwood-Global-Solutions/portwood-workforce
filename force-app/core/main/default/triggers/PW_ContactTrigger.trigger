/**
 * Ends a volunteer's portal sign-ins when their Contact is deleted, merged away, or given a new
 * email address, and gives a volunteer with no Account a household Account of their own (A15).
 * Logic lives in PW_ContactTriggerHandler.
 */
trigger PW_ContactTrigger on Contact(before delete, after insert, after update) {
    new PW_ContactTriggerHandler().run();
}
