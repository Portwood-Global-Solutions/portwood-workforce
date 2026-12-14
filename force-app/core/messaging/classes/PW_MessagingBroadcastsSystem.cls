/**
 * Saves a Bulk Send with the fields Portwood keeps for it: Audience Rules (PW_Audience_Json__c,
 * Apex only) and Recipients (PW_Recipient_Count__c, managed by Portwood). Staff cannot edit those
 * fields by design, yet the Message volunteers wizard must record them. It also stops a held Bulk
 * Send and its Messages.
 *
 * Why system mode and without sharing: the save checks the running coordinator first. They must
 * be able to create Bulk Sends, and every field they chose (subject, message, audience words,
 * kind, send time, shift or event) must be creatable for them, or the save is refused, so this is
 * the same as a user-mode save apart from the two Portwood fields. Bulk Sends and Messages are
 * never shared (A23), so a coordinator cannot save another coordinator's held send in user mode:
 * stopping one checks the user may edit Bulk Sends, and the caller has already read it in user
 * mode. Only `PW_MessagingBroadcastsService` calls this class, with a record it built or read.
 */
public without sharing class PW_MessagingBroadcastsSystem {
    private static final String STOPPED = 'Stopped';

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

    /**
     * Stops a held Bulk Send and its Messages that have not gone out.
     * @param bulkSendId a held Bulk Send the running user can see
     * @return how many Messages were stopped
     * @throws PW_Exception PW_Error_Not_Authorized when the user may not edit Bulk Sends
     */
    public static Integer stopHeld(Id bulkSendId) {
        if (!PW_Broadcast__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).isUpdateable()) {
            throw PW_Exception.notAuthorized('The user may not edit Bulk Sends');
        }
        List<PW_Message__c> held = [
            SELECT Id
            FROM PW_Message__c
            WHERE PW_Broadcast__c = :bulkSendId AND PW_Status__c = :PW_MessagingBroadcastsSelector.MESSAGE_QUEUED
            WITH SYSTEM_MODE
            LIMIT :PW_MessagingBroadcastsService.MAX_AUDIENCE
        ];
        for (PW_Message__c message : held) {
            message.PW_Status__c = STOPPED;
        }
        Database.update(new PW_Broadcast__c(Id = bulkSendId, PW_Status__c = STOPPED), AccessLevel.SYSTEM_MODE);
        Database.update(held, AccessLevel.SYSTEM_MODE);
        return held.size();
    }
}
