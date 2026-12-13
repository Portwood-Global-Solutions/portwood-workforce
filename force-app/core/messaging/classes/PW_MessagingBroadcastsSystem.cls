/**
 * Saves a Bulk Send with the fields Portwood keeps for it: Audience Rules (PW_Audience_Json__c,
 * Apex only) and Recipients (PW_Recipient_Count__c, managed by Portwood). Staff cannot edit those
 * fields by design, yet the Message volunteers wizard must record them.
 *
 * Why system mode and without sharing: the save checks the running coordinator first. They must
 * be able to create Bulk Sends, and every field they chose (subject, message, audience words,
 * kind, send time, shift or event) must be creatable for them, or the save is refused, so this is
 * the same as a user-mode save apart from the two Portwood fields. Only
 * `PW_MessagingBroadcastsService` calls this class, with a record it built itself.
 */
public without sharing class PW_MessagingBroadcastsSystem {
    /**
     * Saves a new Bulk Send once the running user may create it with the fields they chose.
     * @param bulkSend the Bulk Send, with the user's fields only
     * @param audienceJson the saved audience rules
     * @param recipients how many people it goes to
     * @throws PW_Exception PW_Error_Not_Authorized when the user may not create it so
     */
    public static void insertBulkSend(PW_Broadcast__c bulkSend, String audienceJson, Integer recipients) {
        if (!PW_Broadcast__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isCreateable()) {
            throw PW_Exception.notAuthorized('The user may not create Bulk Sends');
        }
        SObjectAccessDecision allowed = Security.stripInaccessible(
            AccessType.CREATABLE,
            new List<PW_Broadcast__c>{ bulkSend }
        );
        if (!allowed.getRemovedFields().isEmpty()) {
            throw PW_Exception.notAuthorized('The user may not set every field of this Bulk Send');
        }
        bulkSend.PW_Audience_Json__c = audienceJson;
        bulkSend.PW_Recipient_Count__c = recipients;
        Database.insert(bulkSend, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Saves how many people a Bulk Send went to, after Messaging refused some.
     * @param bulkSendId the Bulk Send the running user just created
     * @param recipients how many Messages were queued
     */
    public static void saveRecipientCount(Id bulkSendId, Integer recipients) {
        Database.update(
            new PW_Broadcast__c(Id = bulkSendId, PW_Recipient_Count__c = recipients),
            AccessLevel.SYSTEM_MODE
        );
    }
}
