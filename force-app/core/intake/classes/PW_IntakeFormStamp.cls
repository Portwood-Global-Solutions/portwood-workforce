/**
 * The formStamp the public Apply page gets from getPublicForm and sends back with submitApplication
 * (A41, RT-38). Fastest Human Form is timed from it, never from the startedAt a page sends, which a
 * script can set to any time. A stamp is the form's Id and the server's time, in milliseconds, with
 * an HMAC-SHA256 of both under the form stamp key: 32 random bytes Portwood makes on first use, the
 * way the sign-in pepper is made, and keeps in the protected PW_Intake_Setting__c, which no
 * permission set grants. The key is read and saved only here, in system mode, and never answered or
 * logged.
 */
public inherited sharing class PW_IntakeFormStamp {
    private static final String SEPARATOR = '.';
    private static final Integer MAX_AGE_SECONDS = 24 * 60 * 60;
    private static final Integer MAX_TIME_DIGITS = 15;
    private static String keyValue;

    /**
     * A stamp for a form served now.
     * @param formId the form served
     * @return the stamp
     */
    public static String issue(Id formId) {
        return stampFor(formId, Datetime.now());
    }

    /**
     * When the stamp was issued, if it is one Portwood made for this form within the last day.
     * @param stamp the stamp sent back, as sent
     * @param formId the form the submission is for
     * @return the time it was issued, or null for a missing, altered, other-form, or stale stamp
     */
    public static Datetime issuedAt(String stamp, Id formId) {
        List<String> parts = String.isBlank(stamp) || formId == null ? new List<String>() : stamp.split('\\.');
        if (!wellFormed(parts, formId)) {
            return null;
        }
        String expected = PW_Digest.hmacSha256Hex(parts[0] + SEPARATOR + parts[1], key());
        if (!PW_Digest.constantTimeEquals(parts[2], expected)) {
            return null;
        }
        Datetime issued = Datetime.newInstance(Long.valueOf(parts[1]));
        Datetime now = Datetime.now();
        return issued <= now && issued.addSeconds(MAX_AGE_SECONDS) >= now ? issued : null;
    }

    @TestVisible
    private static String stampFor(Id formId, Datetime issued) {
        String body = String.valueOf(formId) + SEPARATOR + issued.getTime();
        return body + SEPARATOR + PW_Digest.hmacSha256Hex(body, key());
    }

    private static Boolean wellFormed(List<String> parts, Id formId) {
        return parts.size() == 3 &&
            parts[0] == String.valueOf(formId) &&
            parts[1].isNumeric() &&
            parts[1].length() <= MAX_TIME_DIGITS;
    }

    private static String key() {
        if (keyValue == null) {
            // getOrgDefaults never returns null: with no saved value it returns an empty setting.
            PW_Intake_Setting__c setting = PW_Intake_Setting__c.getOrgDefaults();
            keyValue = String.isNotBlank(setting.PW_Form_Stamp_Key__c)
                ? setting.PW_Form_Stamp_Key__c
                : makeKey(setting.Id);
        }
        return keyValue;
    }

    // Made on first use, as PW_IdentitySystem makes the sign-in pepper. When two first uses race,
    // the one saved first wins and the other reads it back.
    @TestVisible
    private static String makeKey(Id settingId) {
        PW_Intake_Setting__c setting = new PW_Intake_Setting__c(PW_Form_Stamp_Key__c = PW_Digest.randomHex());
        Database.SaveResult result;
        if (settingId == null) {
            setting.SetupOwnerId = UserInfo.getOrganizationId();
            result = Database.insert(setting, false, AccessLevel.SYSTEM_MODE);
        } else {
            setting.Id = settingId;
            result = Database.update(setting, false, AccessLevel.SYSTEM_MODE);
        }
        if (result.isSuccess()) {
            return setting.PW_Form_Stamp_Key__c;
        }
        Id orgId = UserInfo.getOrganizationId();
        List<PW_Intake_Setting__c> saved = [
            SELECT PW_Form_Stamp_Key__c
            FROM PW_Intake_Setting__c
            WHERE SetupOwnerId = :orgId
            WITH SYSTEM_MODE
            LIMIT 1
        ];
        if (saved.isEmpty() || String.isBlank(saved[0].PW_Form_Stamp_Key__c)) {
            throw new PW_Exception('The form stamp key could not be saved: ' + result.getErrors()[0].getStatusCode());
        }
        return saved[0].PW_Form_Stamp_Key__c;
    }
}
