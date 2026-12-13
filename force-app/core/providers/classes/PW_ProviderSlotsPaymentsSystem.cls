/**
 * Reads the registrations a checkout is for and saves the Pending Payments, for
 * `PW_ProviderSlotsPaymentsService.requestCheckout`.
 *
 * Why system mode: checkout is asked for by other Portwood services (event registration), most
 * often while a volunteer or a member of the public registers in the portal. Those people have no
 * object access at all, and no permission set may create Payments. A Payment's Request ID is also
 * read-only for every permission set (systemManaged in the score), so no person can forge a
 * Correlation ID. The calling service has already limited the registration Ids to the person it
 * resolved; this class reads only those registrations, and writes only new Pending Payments for
 * them. It runs without sharing because the person registering may not share the event's records.
 */
public without sharing class PW_ProviderSlotsPaymentsSystem {
    private static final String STATUS_PENDING = 'Pending';

    /**
     * The registrations to take payment for.
     * @param registrationIds the registrations
     * @return each registration with its registrant, amount due, and payment status
     */
    public static List<PW_Registration__c> selectRegistrations(Set<Id> registrationIds) {
        return [
            SELECT Id, PW_Registrant__c, PW_Amount_Due__c, PW_Payment_Status__c
            FROM PW_Registration__c
            WHERE Id IN :registrationIds
            WITH SYSTEM_MODE
            LIMIT 200
        ];
    }

    /**
     * Checkouts already asked for and still waiting on the provider, so a registration never gets
     * two at once.
     * @param registrationIds the registrations
     * @return the Pending Payments that carry a Request ID
     */
    public static List<PW_Payment__c> selectPendingPayments(Set<Id> registrationIds) {
        return [
            SELECT Id, PW_Registration__c, PW_Request_Id__c
            FROM PW_Payment__c
            WHERE PW_Registration__c IN :registrationIds AND PW_Status__c = :STATUS_PENDING AND PW_Request_Id__c != NULL
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC
            LIMIT 2000
        ];
    }

    /**
     * Saves new Pending Payments, each with the Request ID its checkout request carries.
     * @param payments the payments
     */
    public static void insertPayments(List<PW_Payment__c> payments) {
        if (!payments.isEmpty()) {
            Database.insert(payments, AccessLevel.SYSTEM_MODE);
        }
    }
}
