/**
 * Subscribes to PW_Application_Submitted__e and approves the applications on Auto-Approve forms.
 */
trigger PW_ApplicationSubmittedTrigger on PW_Application_Submitted__e(after insert) {
    new PW_ApplicationSubmittedHandler().run();
}
