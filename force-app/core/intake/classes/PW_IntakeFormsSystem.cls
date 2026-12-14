/**
 * Intake Form reads that cannot run as the user.
 *
 * Why system mode and without sharing: the public Apply page runs as the portal guest user, who
 * holds no object permissions by design, yet must read a published form by its web address. And a
 * web address is unique across the org, so the Form Builder must know when a form the user cannot
 * see already uses one. Only PW_IntakeFormsService calls this class.
 * Reads are filtered by the web address alone; only active forms reach the public, and the service
 * turns them into a DTO with an allow-list of fields, never a record.
 */
public without sharing class PW_IntakeFormsSystem {
    /**
     * The form with a web address, with its questions in order.
     * @param slug the web address
     * @return the form, or null when no form uses the address
     */
    public static PW_Intake_Form__c formBySlug(String slug) {
        List<PW_Intake_Form__c> forms = Database.queryWithBinds(
            PW_IntakeFormsSelector.FORM_QUERY + ' WHERE PW_Url_Slug__c = :slug LIMIT 1',
            new Map<String, Object>{ 'slug' => slug },
            AccessLevel.SYSTEM_MODE
        );
        return forms.isEmpty() ? null : forms[0];
    }

    /**
     * Counts forms, other than one, that use a web address.
     * @param slug the web address
     * @param exceptFormId the form to leave out, or null
     * @return the count
     */
    public static Integer countOtherFormsWithSlug(String slug, Id exceptFormId) {
        return [
            SELECT COUNT()
            FROM PW_Intake_Form__c
            WHERE PW_Url_Slug__c = :slug AND Id != :exceptFormId
            WITH SYSTEM_MODE
        ];
    }
}
