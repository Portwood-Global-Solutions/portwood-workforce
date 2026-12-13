/**
 * Staff reads of Portal Sessions, in user mode. Guest sign-in reads go through
 * `PW_IdentitySystem` instead.
 */
public inherited sharing class PW_PortalSessionSelector extends PW_Selector {
    /**
     * The Portal Session object.
     * @return PW_Portal_Session__c
     */
    protected override Schema.SObjectType getSObjectType() {
        return PW_Portal_Session__c.SObjectType;
    }

    /**
     * Fields staff screens need. The session digest is left out on purpose.
     * @return the fields
     */
    protected override List<Schema.SObjectField> getFields() {
        return new List<Schema.SObjectField>{
            PW_Portal_Session__c.PW_Contact__c,
            PW_Portal_Session__c.PW_Mode__c,
            PW_Portal_Session__c.PW_Device_Label__c,
            PW_Portal_Session__c.PW_Expires_At__c,
            PW_Portal_Session__c.PW_Last_Used_At__c,
            PW_Portal_Session__c.PW_Revoked__c
        };
    }

    /**
     * Newest sessions first.
     * @return the order
     */
    protected override String getOrderBy() {
        return 'CreatedDate DESC, Id DESC';
    }

    /**
     * Active (not revoked) sessions by Id.
     * @param sessionIds the sessions
     * @return the sessions the running user can see
     */
    public List<PW_Portal_Session__c> selectActiveById(Set<Id> sessionIds) {
        return (List<PW_Portal_Session__c>) queryWhere(
            'Id IN :ids AND PW_Revoked__c = FALSE',
            new Map<String, Object>{ 'ids' => sessionIds == null ? new Set<Id>() : sessionIds }
        );
    }

    /**
     * Active (not revoked) sessions for some Contacts.
     * @param contactIds the volunteers' Contacts
     * @return the sessions the running user can see
     */
    public List<PW_Portal_Session__c> selectActiveByContactId(Set<Id> contactIds) {
        return (List<PW_Portal_Session__c>) queryWhere(
            'PW_Contact__c IN :ids AND PW_Revoked__c = FALSE',
            new Map<String, Object>{ 'ids' => contactIds == null ? new Set<Id>() : contactIds }
        );
    }
}
