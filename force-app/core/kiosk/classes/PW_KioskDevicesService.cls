/**
 * The Devices part of the Kiosk service: staff register, list, and retire kiosk tablets, and a
 * tablet unlocks itself with its device key and one-time unlock code. Staff operations run in user
 * mode; unlocking runs through PW_KioskDevicesSystem, because the tablet is the portal guest user.
 * Reached through PW_KioskServices.devices().
 */
public with sharing class PW_KioskDevicesService implements PW_IKioskDevicesService {
    /** Digits in an unlock code. */
    public static final Integer UNLOCK_DIGITS = 8;
    /** The portal page a kiosk opens; the device key follows the #. */
    public static final String KIOSK_PATH = '/kiosk#';

    private static final Integer NAME_LIMIT = 80;
    private static final String STATUS_ACTIVE = 'Active';
    private static final String STATUS_RETIRED = 'Retired';
    private static final Set<String> MODES = new Set<String>{ 'Check-In', 'Waivers', 'Walk-Ins', 'Tickets' };

    private final PW_KioskDevicesSelector selector = new PW_KioskDevicesSelector();

    /**
     * Registers a kiosk, or sets an existing one up again, and makes its link and one-time unlock
     * code. Only their SHA-256 digests are saved. Setting a kiosk up again stamps Paired On, so its
     * older sessions stop working.
     * @param draft the wizard's answers
     * @return the kiosk link (device key after the #) and the unlock code, shown once
     */
    public PW_KioskSetupResultDto registerDevice(PW_KioskDeviceDraftDto draft) {
        validate(draft);
        String deviceKey = PW_Digest.randomUrlValue();
        String unlockCode = PW_Digest.randomDigits(UNLOCK_DIGITS);
        PW_Kiosk_Device__c device = new PW_Kiosk_Device__c(
            Id = draft.deviceId,
            Name = draft.name.trim(),
            PW_Location__c = draft.locationId,
            PW_Event__c = draft.eventId,
            PW_Kiosk_Mode__c = String.join(draft.modes, ';'),
            PW_Active__c = true,
            PW_Device_Digest__c = PW_Digest.sha256Hex(deviceKey),
            PW_Unlock_Digest__c = PW_Digest.sha256Hex(unlockCode),
            PW_Paired_On__c = Datetime.now(),
            PW_Paired_By__c = UserInfo.getUserId(),
            PW_Unlocked_On__c = null
        );
        save(device);
        PW_KioskSetupResultDto result = new PW_KioskSetupResultDto();
        result.deviceId = device.Id;
        String base = PW_PortalAddress.baseUrl();
        result.kioskUrl = (base == null ? '' : base.removeEnd('/')) + KIOSK_PATH + deviceKey;
        result.unlockCode = unlockCode;
        return result;
    }

    /**
     * Every registered kiosk the user can see, by name. Never holds a key, code, or digest.
     * @return the kiosks
     */
    public List<PW_KioskDeviceViewDto> listDevices() {
        List<PW_KioskDeviceViewDto> views = new List<PW_KioskDeviceViewDto>();
        for (PW_Kiosk_Device__c device : selector.allDevices()) {
            views.add(view(device));
        }
        return views;
    }

    /**
     * Turns a kiosk off and revokes its Portal Sessions.
     * @param deviceId the kiosk
     * @return the kiosk, now Retired
     */
    public PW_KioskDeviceViewDto retireDevice(Id deviceId) {
        PW_Kiosk_Device__c device = deviceId == null ? null : selector.deviceById(deviceId);
        if (device == null) {
            throw new PW_Exception('No such kiosk, or no access to it').withLabelKey('PW_Error_Not_Found');
        }
        device.PW_Active__c = false;
        Database.update(new PW_Kiosk_Device__c(Id = device.Id, PW_Active__c = false), AccessLevel.USER_MODE);
        PW_KioskDevicesSystem.revokeSessions(device.Id);
        return view(device);
    }

    /**
     * Turns a tablet into a kiosk. See PW_KioskDevicesSystem.unlock.
     * @param request the device key and unlock code
     * @return the kiosk's session
     */
    public PW_KioskSessionInfoDto unlockKiosk(PW_KioskUnlockRequestDto request) {
        return PW_KioskDevicesSystem.unlock(request);
    }

    private static void validate(PW_KioskDeviceDraftDto draft) {
        Boolean placed =
            draft?.locationId?.getSObjectType() == PW_Location__c.SObjectType ||
            draft?.eventId?.getSObjectType() == PW_Event__c.SObjectType;
        Boolean valid =
            placed &&
            String.isNotBlank(draft.name) &&
            draft.name.trim().length() <= NAME_LIMIT &&
            draft.modes?.isEmpty() == false &&
            MODES.containsAll(draft.modes) &&
            (draft.deviceId == null ||
            draft.deviceId.getSObjectType() == PW_Kiosk_Device__c.SObjectType);
        if (!valid) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A kiosk needs a name, a place, and modes');
        }
    }

    // Staff may not see the digests or edit Paired On, Paired By, or Unlocked On, so the pairing is
    // saved in system mode, but only after checking, in user mode, that this user may create (or
    // edit) the kiosk and every field staff set. A bad location, event, or kiosk Id is refused by the save.
    private void save(PW_Kiosk_Device__c device) {
        PW_Kiosk_Device__c staffPart = new PW_Kiosk_Device__c(
            Name = device.Name,
            PW_Location__c = device.PW_Location__c,
            PW_Event__c = device.PW_Event__c,
            PW_Kiosk_Mode__c = device.PW_Kiosk_Mode__c,
            PW_Active__c = device.PW_Active__c
        );
        if (!mayWrite(device.Id, staffPart)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'No access to save this kiosk');
        }
        try {
            PW_KioskDevicesSystem.savePairing(device);
        } catch (DmlException error) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, error.getMessage());
        }
    }

    private Boolean mayWrite(Id deviceId, PW_Kiosk_Device__c staffPart) {
        Schema.DescribeSObjectResult describe = PW_Kiosk_Device__c.SObjectType.getDescribe(
            SObjectDescribeOptions.DEFERRED
        );
        Boolean objectAllowed = deviceId == null ? describe.isCreateable() : describe.isUpdateable();
        if (!objectAllowed) {
            return false;
        }
        AccessType access = deviceId == null ? AccessType.CREATABLE : AccessType.UPDATABLE;
        if (!Security.stripInaccessible(access, new List<SObject>{ staffPart }).getRemovedFields().isEmpty()) {
            return false;
        }
        return deviceId == null || selector.mayEdit(deviceId);
    }

    private static PW_KioskDeviceViewDto view(PW_Kiosk_Device__c device) {
        PW_KioskDeviceViewDto result = new PW_KioskDeviceViewDto();
        result.deviceId = device.Id;
        result.name = device.Name;
        result.locationName = device.PW_Location__r?.Name;
        result.eventName = device.PW_Event__r?.Name;
        result.modes = String.isBlank(device.PW_Kiosk_Mode__c)
            ? new List<String>()
            : device.PW_Kiosk_Mode__c.split(';');
        result.status = device.PW_Active__c == true ? STATUS_ACTIVE : STATUS_RETIRED;
        result.lastUsedAt = device.PW_Last_Seen_At__c;
        return result;
    }
}
