/**
 * Ends a volunteer's portal sign-ins when their Contact is deleted, merged away, or given a new
 * email address. Logic lives in PW_ContactTriggerHandler.
 */
trigger PW_ContactTrigger on Contact(before delete, after update) {
    new PW_ContactTriggerHandler().run();
}
