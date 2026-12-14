/**
 * Staff reads for the SignIn part of the PortalIdentity service, in user mode. Guest reads before
 * and right after sign-in, and the Contacts issueWelcomeLinks reads for its system callers (A39),
 * go through `PW_PortalIdentitySignInSystem` instead.
 */
public inherited sharing class PW_PortalIdentitySignInSelector extends PW_Selector {
    /** Volunteer Status of people who may get a welcome link. */
    public static final String STATUS_ACTIVE = 'Active';

    /**
     * The Contact object.
     * @return Contact
     */
    protected override Schema.SObjectType getSObjectType() {
        return Contact.SObjectType;
    }

    /**
     * Fields a welcome link needs.
     * @return the fields
     */
    protected override List<Schema.SObjectField> getFields() {
        return new List<Schema.SObjectField>{ Contact.Email, Contact.PW_Volunteer_Status__c };
    }

    /**
     * Active volunteers with an email address, from these Contacts.
     * @param contactIds the Contacts
     * @return the Contacts the running user can see that are Active and have an email address
     */
    public List<Contact> selectActiveWithEmail(Set<Id> contactIds) {
        return (List<Contact>) queryWhere(
            'Id IN :ids AND Email != NULL AND PW_Volunteer_Status__c = :active',
            new Map<String, Object>{
                'ids' => contactIds == null ? new Set<Id>() : contactIds,
                'active' => STATUS_ACTIVE
            }
        );
    }
}
