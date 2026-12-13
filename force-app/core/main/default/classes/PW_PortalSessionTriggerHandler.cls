/**
 * Handles `PW_Portal_Session__c`: before insert, binds each session to the Contact it is for and
 * the digest of that Contact's email address at that moment, whoever saves the session. The
 * resolver refuses a session whose Contact or address no longer matches (red team RT-02), so a
 * session moved to another Contact by a merge, or kept after an email change, never signs in.
 */
public inherited sharing class PW_PortalSessionTriggerHandler extends PW_TriggerHandler {
    /**
     * Sets Person ID at Sign-In and Email Digest from the session's Contact.
     * @param records Trigger.new
     */
    protected override void beforeInsert(List<SObject> records) {
        List<PW_Portal_Session__c> sessions = (List<PW_Portal_Session__c>) records;
        Set<Id> contactIds = new Set<Id>();
        for (PW_Portal_Session__c session : sessions) {
            if (session.PW_Contact__c != null) {
                contactIds.add(session.PW_Contact__c);
            }
        }
        Map<Id, Contact> contacts = contactIds.isEmpty()
            ? new Map<Id, Contact>()
            : PW_IdentitySystem.contactsById(contactIds);
        for (PW_Portal_Session__c session : sessions) {
            Contact person = contacts.get(session.PW_Contact__c);
            session.PW_Issued_Contact_Id__c = person == null ? null : String.valueOf(person.Id);
            session.PW_Email_Digest__c = person == null
                ? null
                : PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));
        }
    }
}
