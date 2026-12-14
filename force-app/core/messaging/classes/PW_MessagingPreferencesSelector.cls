/**
 * Staff reads of volunteers' message preferences, in user mode, so a coordinator sees only the
 * Contacts and fields their permission sets and sharing allow. The portal and one-click reads go
 * through PW_MessagingPreferencesSystem instead, filtered to the resolved identity.
 */
public inherited sharing class PW_MessagingPreferencesSelector extends PW_Selector {
    /**
     * The Contact object.
     * @return Contact
     */
    protected override Schema.SObjectType getSObjectType() {
        return Contact.SObjectType;
    }

    /**
     * The preference fields.
     * @return the fields
     */
    protected override List<Schema.SObjectField> getFields() {
        return new List<Schema.SObjectField>{
            Contact.PW_Email_Opt_In__c,
            Contact.PW_Reminders_Enabled__c,
            Contact.PW_Preferred_Channel__c,
            Contact.PW_Preferred_Language__c,
            Contact.PW_Quiet_Start_Hour__c,
            Contact.PW_Quiet_End_Hour__c,
            Contact.PW_Reminder_Lead_Hours__c
        };
    }

    /**
     * Reads the preferences of the volunteers the user can see.
     * @param contactIds the volunteers
     * @return their Contacts with the preference fields
     */
    public List<Contact> selectPreferences(Set<Id> contactIds) {
        return (List<Contact>) selectById(contactIds);
    }
}
