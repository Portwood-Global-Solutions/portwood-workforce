/**
 * Turns a kiosk's Portal Session into its identity, for `PW_IdentityResolver`. A kiosk session
 * (Sign-In Type Kiosk) acts for its Kiosk Device and no person (`PW_Identity.forKiosk`). It works
 * only while Kiosk On is checked in Portwood Settings, it names no person, and its device still
 * exists, is Active, and was last paired no later than the session was made, so a tablet set up
 * again leaves its older sessions behind. Anything else fails closed as not authorized, with the
 * same answer whatever the reason. It reads no records: the resolver reads the session and its
 * device through `PW_IdentitySystem`.
 */
public inherited sharing class PW_KioskIdentity {
    private static final String SETTINGS_RECORD = 'Default';

    @TestVisible
    private static Boolean kioskOnOverride;

    /**
     * Whether kiosks may sign in: Kiosk On in Portwood Settings. Off when there are no settings.
     * @return true when Kiosk On is checked
     */
    public static Boolean kioskOn() {
        if (kioskOnOverride != null) {
            return kioskOnOverride;
        }
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        return settings != null && settings.PW_Kiosk_Enabled__c == true;
    }

    /**
     * The identity of a kiosk session, failing closed.
     * @param session an active kiosk session, read with its device's Active and Paired On fields
     * @return the kiosk's identity
     * @throws PW_Exception.NotAuthorizedException when kiosks are off or the session no longer
     *   belongs to an Active device
     */
    public static PW_Identity forSession(PW_Portal_Session__c session) {
        if (!kioskOn()) {
            throw PW_Exception.notAuthorized('Kiosks are off in Portwood Settings');
        }
        if (!isBound(session)) {
            throw PW_Exception.notAuthorized('The kiosk session no longer matches an active kiosk');
        }
        return PW_Identity.forKiosk(session.PW_Kiosk_Device__c, session.Id);
    }

    // The session names no person, and its device exists, is Active, and was last paired no later
    // than the session was made. Compared to the second, as the platform stores both times.
    private static Boolean isBound(PW_Portal_Session__c session) {
        PW_Kiosk_Device__c device = session.PW_Kiosk_Device__r;
        if (session.PW_Contact__c != null || session.PW_Kiosk_Device__c == null || device == null) {
            return false;
        }
        if (device.PW_Active__c != true || device.PW_Paired_On__c == null || session.CreatedDate == null) {
            return false;
        }
        return session.CreatedDate.getTime() / 1000 >= device.PW_Paired_On__c.getTime() / 1000;
    }
}
