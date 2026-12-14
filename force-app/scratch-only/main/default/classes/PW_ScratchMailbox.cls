/**
 * The scratch-org mailbox (MSG-014, A40). It lives in force-app/scratch-only, a package directory
 * with no package (A34), so no customer org ever holds it; a regression script checks that
 * force-app/core and force-app/portal never name it.
 *
 * `PW_EmailOutlet` hands Portwood email here instead of sending it only in a scratch org (its own
 * check of the Organization row) and only while the Portwood Scratch Mailbox setting has On
 * checked, which is off by default. Each message becomes one Scratch Mail record (To, Subject, plain
 * text Body), so regression scripts can read the sign-in email and never use the scratch org's few
 * emails a day.
 *
 * Why system mode: the sign-in email job runs as the portal's site guest user, who has no object
 * access and must not be given any. No permission set grants Scratch Mail or the setting; this class
 * is the only way in. Saving a new record needs no sharing, so the class keeps `with sharing`: the
 * guest only ever adds mail, and only the admin (Modify All Data, which sees every record) reads it.
 *
 * Why a REST resource: a regression script reads mail and flips the switch here, as the admin. Only a
 * user with Modify All Data, who could already read and change any record, gets past the 403.
 * - POST   /services/apexrest/portwood/scratch/mailbox  body {"on": true|false}: sets the switch.
 * - DELETE /services/apexrest/portwood/scratch/mailbox?to=<address>: answers {"body": "..."} for the
 *   newest mail to that address and deletes it, or 404 when there is none yet.
 */
@RestResource(urlMapping='/portwood/scratch/mailbox')
global with sharing class PW_ScratchMailbox implements PW_EmailOutlet.Mailbox {
    private static final Integer TEXT_MAX = 255;
    private static final Integer BODY_MAX = 32768;

    /**
     * Whether the mailbox keeps email now: the setting's On box, for the running user.
     * @return true when On is checked
     */
    public Boolean isOn() {
        PW_Scratch_Mailbox__c setting = PW_Scratch_Mailbox__c.getInstance();
        return setting != null && setting.PW_On__c == true;
    }

    /**
     * Saves each message as one Scratch Mail record, in one save.
     * @param messages the email Portwood would have sent
     */
    public void keep(List<Messaging.SingleEmailMessage> messages) {
        Map<Id, String> addresses = targetAddresses(messages);
        List<PW_Scratch_Mail__c> mail = new List<PW_Scratch_Mail__c>();
        for (Messaging.SingleEmailMessage message : messages) {
            List<String> toAddresses = message.getToAddresses();
            String address = toAddresses == null || toAddresses.isEmpty()
                ? addresses.get(message.getTargetObjectId())
                : toAddresses[0];
            mail.add(
                new PW_Scratch_Mail__c(
                    PW_To__c = clip(address == null ? null : address.toLowerCase(), TEXT_MAX),
                    PW_Subject__c = clip(message.getSubject(), TEXT_MAX),
                    PW_Body__c = clip(message.getPlainTextBody() ?? message.getHtmlBody(), BODY_MAX)
                )
            );
        }
        Database.insert(mail, true, AccessLevel.SYSTEM_MODE);
    }

    /** Sets the switch for the whole org. Body: {"on": true} or {"on": false}. */
    @HttpPost
    global static void setSwitch() {
        if (!allowed()) {
            return;
        }
        Object wanted;
        try {
            wanted = ((Map<String, Object>) JSON.deserializeUntyped(RestContext.request.requestBody.toString()))
                .get('on');
        } catch (Exception badBody) {
            wanted = null;
        }
        if (!(wanted instanceof Boolean)) {
            answer(400, new Map<String, Object>{ 'message' => 'Send {"on": true} or {"on": false}.' });
            return;
        }
        PW_Scratch_Mailbox__c setting = PW_Scratch_Mailbox__c.getOrgDefaults();
        setting.PW_On__c = (Boolean) wanted;
        Database.upsert(setting, true, AccessLevel.SYSTEM_MODE);
        answer(200, new Map<String, Object>{ 'on' => setting.PW_On__c });
    }

    /** Takes the newest mail to ?to=<address>: answers its body and deletes it. */
    @HttpDelete
    global static void take() {
        if (!allowed()) {
            return;
        }
        String address = RestContext.request.params.get('to');
        if (String.isBlank(address) || address.length() > TEXT_MAX) {
            answer(400, new Map<String, Object>{ 'message' => 'Name the address with ?to=.' });
            return;
        }
        String wanted = address.trim().toLowerCase();
        List<PW_Scratch_Mail__c> newest = Database.queryWithBinds(
            'SELECT Id, PW_Subject__c, PW_Body__c FROM PW_Scratch_Mail__c WHERE PW_To__c = :wanted ' +
            'ORDER BY CreatedDate DESC, Name DESC LIMIT 1',
            new Map<String, Object>{ 'wanted' => wanted },
            AccessLevel.SYSTEM_MODE
        );
        if (newest.isEmpty()) {
            answer(404, new Map<String, Object>{ 'message' => 'No mail for that address yet.' });
            return;
        }
        Database.delete(newest, true, AccessLevel.SYSTEM_MODE);
        answer(200, new Map<String, Object>{ 'subject' => newest[0].PW_Subject__c, 'body' => newest[0].PW_Body__c });
    }

    // The Contact addresses of messages sent to a record rather than to an address.
    private static Map<Id, String> targetAddresses(List<Messaging.SingleEmailMessage> messages) {
        Set<Id> targets = new Set<Id>();
        for (Messaging.SingleEmailMessage message : messages) {
            if (message.getTargetObjectId() != null) {
                targets.add(message.getTargetObjectId());
            }
        }
        Map<Id, String> addresses = new Map<Id, String>();
        if (targets.isEmpty()) {
            return addresses;
        }
        for (Contact person : [SELECT Id, Email FROM Contact WHERE Id IN :targets WITH SYSTEM_MODE]) {
            addresses.put(person.Id, person.Email);
        }
        return addresses;
    }

    private static String clip(String text, Integer max) {
        return text == null ? null : text.abbreviate(max);
    }

    private static Boolean allowed() {
        List<UserPermissionAccess> access = [
            SELECT PermissionsModifyAllData
            FROM UserPermissionAccess
            WITH USER_MODE
            LIMIT 1
        ];
        if (!access.isEmpty() && access[0].PermissionsModifyAllData == true) {
            return true;
        }
        answer(
            403,
            new Map<String, Object>{ 'message' => 'Only a user with Modify All Data may use the scratch mailbox.' }
        );
        return false;
    }

    private static void answer(Integer status, Map<String, Object> body) {
        RestResponse response = RestContext.response;
        response.statusCode = status;
        response.addHeader('Content-Type', 'application/json');
        response.responseBody = Blob.valueOf(JSON.serialize(body));
    }
}
