/**
 * Staff queries of the Kiosk Devices part. Each runs in user mode with bind variables, so the
 * running user's object, field, and sharing access decide what comes back. Never reads the device
 * or unlock digests.
 */
public inherited sharing class PW_KioskDevicesSelector {
    private static final Integer MAX_ROWS = 2000;

    /**
     * Every kiosk the user can see, by name.
     * @return the devices with their location and event names
     */
    public List<PW_Kiosk_Device__c> allDevices() {
        return [
            SELECT Id, Name, PW_Location__r.Name, PW_Event__r.Name, PW_Kiosk_Mode__c, PW_Active__c, PW_Last_Seen_At__c
            FROM PW_Kiosk_Device__c
            WITH USER_MODE
            ORDER BY Name ASC, Id ASC
            LIMIT :MAX_ROWS
        ];
    }

    /**
     * One kiosk, when the user can see it.
     * @param deviceId the kiosk
     * @return the device, or null
     */
    public PW_Kiosk_Device__c deviceById(Id deviceId) {
        List<PW_Kiosk_Device__c> devices = [
            SELECT Id, Name, PW_Location__r.Name, PW_Event__r.Name, PW_Kiosk_Mode__c, PW_Active__c, PW_Last_Seen_At__c
            FROM PW_Kiosk_Device__c
            WHERE Id = :deviceId
            WITH USER_MODE
            LIMIT 1
        ];
        return devices.isEmpty() ? null : devices[0];
    }

    /**
     * Says whether the user may edit one kiosk, by sharing.
     * @param deviceId the kiosk
     * @return true when the user has edit access
     */
    public Boolean mayEdit(Id deviceId) {
        List<UserRecordAccess> access = [
            SELECT RecordId, HasEditAccess
            FROM UserRecordAccess
            WHERE UserId = :UserInfo.getUserId() AND RecordId = :deviceId
            WITH USER_MODE
            LIMIT 1
        ];
        return !access.isEmpty() && access[0].HasEditAccess;
    }
}
