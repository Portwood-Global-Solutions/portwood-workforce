/**
 * Binds each new portal session to its Contact and that Contact's email address. Logic lives in
 * PW_PortalSessionTriggerHandler.
 */
trigger PW_PortalSessionTrigger on PW_Portal_Session__c(before insert) {
    new PW_PortalSessionTriggerHandler().run();
}
