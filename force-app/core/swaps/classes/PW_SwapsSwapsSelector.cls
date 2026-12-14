/**
 * Every query the staff side of shift swaps runs. Each one runs in user mode with bind variables,
 * so object, field, and sharing access are enforced for the signed-in staff user: a user without
 * access to Shift Swaps sees none and changes none. The field list is a constant written here,
 * never built from input.
 */
public inherited sharing class PW_SwapsSwapsSelector {
    /** The Shift Swap fields a SwapOffer, an email, or an approval needs. */
    public static final String SWAP_FIELDS =
        'Id, PW_Status__c, PW_Note__c, PW_Claimant__c, PW_Claimant__r.Name, PW_Offered_Booking__c, ' +
        'PW_Offered_Booking__r.PW_Contact__c, PW_Offered_Booking__r.PW_Contact__r.Name, ' +
        'PW_Offered_Booking__r.PW_Status__c, PW_Offered_Booking__r.PW_Worker_Type__c, ' +
        'PW_Offered_Booking__r.PW_Shift__c, PW_Offered_Booking__r.PW_Shift__r.Name, ' +
        'PW_Offered_Booking__r.PW_Shift__r.PW_Start__c, PW_Offered_Booking__r.PW_Shift__r.PW_End__c, ' +
        'PW_Offered_Booking__r.PW_Shift__r.PW_Visibility__c, PW_Offered_Booking__r.PW_Shift__r.PW_Role__c, ' +
        'PW_Offered_Booking__r.PW_Shift__r.PW_Role__r.PW_Visibility__c, ' +
        'PW_Offered_Booking__r.PW_Shift__r.PW_Role__r.PW_Program__c, ' +
        'PW_Offered_Booking__r.PW_Shift__r.PW_Role__r.PW_Program__r.PW_Visibility__c';
    private static final Integer MAX_ROWS = 2000;

    /**
     * Reads claimed swaps waiting for a coordinator, soonest shift first.
     * @return the swaps the user can see
     */
    public List<PW_Shift_Swap__c> claimed() {
        return query('PW_Status__c = \'Claimed\'', new Map<String, Object>());
    }

    /**
     * Reads swaps by Id.
     * @param swapIds the swaps
     * @return the swaps the user can see
     */
    public List<PW_Shift_Swap__c> byId(Set<Id> swapIds) {
        return query('Id IN :swapIds', new Map<String, Object>{ 'swapIds' => swapIds });
    }

    private static List<PW_Shift_Swap__c> query(String condition, Map<String, Object> binds) {
        return (List<PW_Shift_Swap__c>) Database.queryWithBinds(
            'SELECT ' +
                SWAP_FIELDS +
                ' FROM PW_Shift_Swap__c WHERE ' +
                condition +
                ' ORDER BY PW_Offered_Booking__r.PW_Shift__r.PW_Start__c ASC, Id ASC LIMIT ' +
                MAX_ROWS,
            binds,
            AccessLevel.USER_MODE
        );
    }
}
