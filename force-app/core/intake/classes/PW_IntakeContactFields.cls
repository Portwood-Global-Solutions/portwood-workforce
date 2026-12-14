/**
 * The Contact fields a form question may fill: the contract's ContactField list
 * (score/contracts/intake.yaml). The one copy of the list for Intake. Every place that saves a
 * question's mapping or copies an answer onto a Contact checks it, because Maps To Contact Field
 * is free text that staff can edit outside the Form Builder.
 */
public inherited sharing class PW_IntakeContactFields {
    /** The API names of the fields an answer may fill, spelled exactly. */
    public static final Set<String> ALLOWED = new Set<String>{
        'Email',
        'Phone',
        'MobilePhone',
        'Birthdate',
        'MailingStreet',
        'MailingCity',
        'MailingState',
        'MailingPostalCode',
        'MailingCountry',
        'PW_Emergency_Contact_Name__c',
        'PW_Emergency_Contact_Phone__c',
        'PW_Emergency_Contact_Relation__c',
        'PW_Preferred_Language__c',
        'PW_Email_Opt_In__c',
        'PW_Age_Range__c',
        'PW_Gender__c',
        'PW_Race_Ethnicity__c',
        'PW_Veteran_Status__c',
        'PW_Disability_Status__c'
    };

    /**
     * True when an answer may fill the field.
     * @param fieldName the API name a question maps to
     * @return whether it is on the list, spelled exactly
     */
    public static Boolean allows(String fieldName) {
        return fieldName != null && ALLOWED.contains(fieldName);
    }
}
