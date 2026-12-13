/**
 * The kiosk records no single user can reach: unlocking a tablet, and the kiosk's Portal Sessions.
 *
 * Why system mode and without sharing: unlockKiosk is called by the portal guest user, who holds no
 * object permissions and no sharing by design (see the guest-safe endpoint standards). The tablet
 * proves itself only with its device key and one-time unlock code, which are matched as SHA-256
 * digests, so this class must read the Kiosk Device and write its Portal Session itself. Retiring a
 * kiosk revokes sessions the guest user made, which staff cannot see. Pairing has
 * PW_KioskDevicesService save the fields staff set in user mode first; only then does
 * stampPairing write, in system mode, just the fields staff may not: the two digests, Paired On,
 * Paired By, and Unlocked On. Kiosk Devices are never shared (A23), so retire saves a device
 * someone else made, but only after PW_KioskDevicesService.retireDevice checked the caller may edit
 * Kiosk Devices and read the device in user mode. Nothing here takes an Id from the client, and the
 * answer is an allow-listed DTO.
 */
public without sharing class PW_KioskDevicesSystem {
    /** Label key: a wrong, used, or unknown code, or kiosks are off. */
    public static final String LABEL_LOCKED = 'PW_Error_Ksk_Locked';
    /** Label key: the kiosk was turned off. */
    public static final String LABEL_RETIRED = 'PW_Error_Ksk_Retired';

    private static final String SETTINGS_RECORD = 'Default';
    private static final Integer DEFAULT_TRIES_PER_HOUR = 5;
    private static final Integer DEFAULT_SESSION_DAYS = 30;
    private static final Integer HOUR_SECONDS = 3600;
    private static final Integer MAX_ROWS = 2000;

    /**
     * Turns a tablet into a kiosk. Every try counts against Kiosk Unlock Tries per Hour, per device
     * key and per network, before anything is checked. A wrong, used, or unknown code, or kiosks
     * turned off, all answer Locked the same way; a turned-off kiosk with the right code answers
     * Retired. On success the code is used up (Unlocked On), Last Seen At is set, and a kiosk
     * Portal Session is saved, bound to the device, with no person, stored only as a digest.
     * @param request the device key and unlock code
     * @return the kiosk's session
     * @throws PW_Exception.RateLimitedException past the limit
     * @throws PW_Exception when the kiosk is locked or retired
     */
    public static PW_KioskSessionInfoDto unlock(PW_KioskUnlockRequestDto request) {
        String deviceDigest = PW_Digest.sha256Hex(String.isBlank(request?.deviceKey) ? '' : request.deviceKey);
        countTry(deviceDigest);
        PW_Kiosk_Device__c device = deviceByDigest(deviceDigest);
        refuseUnlessUnlockable(device, request.unlockCode);
        return openSession(device);
    }

    /**
     * Stamps a kiosk's pairing after staff saved it in user mode: the device key and unlock code
     * digests, Paired On now, Paired By the user, and Unlocked On cleared, so the new code works
     * once and older sessions stop working. Writes no other field.
     * @param deviceId the kiosk the user just saved
     * @param deviceDigest the SHA-256 digest of the new device key
     * @param unlockDigest the SHA-256 digest of the new unlock code
     */
    public static void stampPairing(Id deviceId, String deviceDigest, String unlockDigest) {
        Database.update(
            new PW_Kiosk_Device__c(
                Id = deviceId,
                PW_Device_Digest__c = deviceDigest,
                PW_Unlock_Digest__c = unlockDigest,
                PW_Paired_On__c = Datetime.now(),
                PW_Paired_By__c = UserInfo.getUserId(),
                PW_Unlocked_On__c = null
            ),
            AccessLevel.SYSTEM_MODE
        );
    }

    /**
     * Turns a kiosk off and revokes its open Portal Sessions. The caller has already checked the
     * user may edit Kiosk Devices and can read this one.
     * @param deviceId the kiosk the user read in user mode
     */
    public static void retire(Id deviceId) {
        Database.update(new PW_Kiosk_Device__c(Id = deviceId, PW_Active__c = false), AccessLevel.SYSTEM_MODE);
        revokeSessions(deviceId);
    }

    /**
     * Revokes every open Portal Session of a kiosk.
     * @param deviceId the kiosk
     * @return how many sessions were revoked
     */
    public static Integer revokeSessions(Id deviceId) {
        List<PW_Portal_Session__c> sessions = [
            SELECT Id
            FROM PW_Portal_Session__c
            WHERE PW_Kiosk_Device__c = :deviceId AND PW_Revoked__c = FALSE
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ];
        for (PW_Portal_Session__c session : sessions) {
            session.PW_Revoked__c = true;
        }
        Database.update(sessions, AccessLevel.SYSTEM_MODE);
        return sessions.size();
    }

    // A wrong code, an unknown device, or kiosks turned off answer Locked; only the right code
    // learns that a kiosk was retired. A used code answers Locked.
    private static void refuseUnlessUnlockable(PW_Kiosk_Device__c device, String unlockCode) {
        if (device == null || !PW_KioskIdentity.kioskOn() || !codeMatches(device, unlockCode)) {
            throw new PW_Exception('The kiosk could not be unlocked').withLabelKey(LABEL_LOCKED);
        }
        if (device.PW_Active__c != true) {
            throw new PW_Exception('The kiosk was turned off').withLabelKey(LABEL_RETIRED);
        }
        if (device.PW_Unlocked_On__c != null) {
            throw new PW_Exception('The unlock code was already used').withLabelKey(LABEL_LOCKED);
        }
    }

    private static void countTry(String deviceDigest) {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        Integer max = positiveOr(settings?.PW_Unlock_Tries_Per_Hour__c, DEFAULT_TRIES_PER_HOUR);
        Map<String, Boolean> allowed = PW_RateLimiter.tryAcquire(
            new List<String>{
                'kiosk-unlock:device:' + deviceDigest,
                'kiosk-unlock:ip:' + PW_SourceNetwork.subject(null)
            },
            max,
            HOUR_SECONDS
        );
        if (allowed.values().contains(false)) {
            throw PW_Exception.rateLimited('Too many kiosk unlock tries');
        }
    }

    // Locks the device row so two tablets cannot use one code at the same time.
    private static PW_Kiosk_Device__c deviceByDigest(String deviceDigest) {
        List<PW_Kiosk_Device__c> devices = [
            SELECT Id, Name, PW_Location__r.Name, PW_Kiosk_Mode__c, PW_Active__c, PW_Unlock_Digest__c, PW_Unlocked_On__c
            FROM PW_Kiosk_Device__c
            WHERE PW_Device_Digest__c = :deviceDigest
            WITH SYSTEM_MODE
            LIMIT 1
            FOR UPDATE
        ];
        return devices.isEmpty() ? null : devices[0];
    }

    private static Boolean codeMatches(PW_Kiosk_Device__c device, String unlockCode) {
        return String.isNotBlank(unlockCode) &&
            PW_Digest.constantTimeEquals(device.PW_Unlock_Digest__c, PW_Digest.sha256Hex(unlockCode));
    }

    private static PW_KioskSessionInfoDto openSession(PW_Kiosk_Device__c device) {
        PW_Settings__mdt settings = PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        String sessionKey = PW_Digest.randomUrlValue();
        Datetime now = Datetime.now();
        PW_Portal_Session__c session = new PW_Portal_Session__c(
            PW_Mode__c = PW_Identity.MODE_KIOSK,
            PW_Kiosk_Device__c = device.Id,
            PW_Session_Digest__c = PW_Digest.sha256Hex(sessionKey),
            PW_Device_Label__c = device.Name.left(80),
            PW_Expires_At__c = now.addDays(positiveOr(settings?.PW_Session_Days__c, DEFAULT_SESSION_DAYS))
        );
        Database.insert(session, AccessLevel.SYSTEM_MODE);
        Database.update(
            new PW_Kiosk_Device__c(Id = device.Id, PW_Unlocked_On__c = now, PW_Last_Seen_At__c = now),
            AccessLevel.SYSTEM_MODE
        );
        PW_KioskSessionInfoDto info = new PW_KioskSessionInfoDto();
        info.sessionKey = sessionKey;
        info.deviceName = device.Name;
        info.locationName = device.PW_Location__r?.Name;
        info.modes = String.isBlank(device.PW_Kiosk_Mode__c) ? new List<String>() : device.PW_Kiosk_Mode__c.split(';');
        info.expiresAt = session.PW_Expires_At__c;
        return info;
    }

    private static Integer positiveOr(Decimal configured, Integer fallback) {
        return configured == null || configured < 1 ? fallback : configured.intValue();
    }
}
