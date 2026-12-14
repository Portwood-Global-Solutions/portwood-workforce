/**
 * The Consent part of the ProviderSlots service (A38): record a signed Background Check Form on its
 * own check. Waiver.signWaiver calls it as the system, in the same transaction as the signature.
 *
 * Each row sets Authorization Form and Authorized On on its check and nothing else, so the check
 * stays at Consent Needed until it is requested again. A row whose check is missing, belongs to
 * another person, is past Consent Needed, or is named twice fails alone with PW_Error_Not_Found.
 * Budget: 1 SOQL and 1 DML for up to 200 rows.
 */
public with sharing class PW_ProviderSlotsConsentService implements PW_IProviderSlotsConsentService {
    /** The most rows one call takes. */
    public static final Integer MAX_CONSENTS = 200;
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';

    /**
     * Records each signed form on its check.
     * @param consents the check, the person checked, the Waiver Signature, and when it was signed
     * @return one entry per row, in order
     */
    public List<PW_RecordResultDto> recordCheckConsent(List<PW_CheckConsentDto> consents) {
        List<PW_CheckConsentDto> given = consents == null ? new List<PW_CheckConsentDto>() : consents;
        if (given.size() > MAX_CONSENTS) {
            throw PW_Exception.validation(LABEL_TOO_MANY, 'At most ' + MAX_CONSENTS + ' consents a call');
        }
        Set<Id> checkIds = new Set<Id>();
        for (PW_CheckConsentDto consent : given) {
            checkIds.add(consent?.checkId);
        }
        Map<Id, PW_Background_Check__c> waiting = PW_ProviderSlotsConsentSystem.waitingChecks(checkIds);
        List<PW_Background_Check__c> rows = new List<PW_Background_Check__c>();
        List<Integer> rowOf = rowsFor(given, waiting, rows);
        List<Database.SaveResult> saved = PW_ProviderSlotsConsentSystem.save(rows);

        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        for (Integer index = 0; index < given.size(); index++) {
            Integer row = rowOf[index];
            results.add(result(given[index]?.checkId, row != null && saved[row].isSuccess()));
        }
        return results;
    }

    // Adds a row to save for each consent that fits (each check once); answers, per consent, its
    // row's place in rows, or null when it does not fit.
    private static List<Integer> rowsFor(
        List<PW_CheckConsentDto> given,
        Map<Id, PW_Background_Check__c> waiting,
        List<PW_Background_Check__c> rows
    ) {
        List<Integer> rowOf = new List<Integer>();
        Set<Id> taken = new Set<Id>();
        for (PW_CheckConsentDto consent : given) {
            Boolean fits = fits(consent, waiting) && taken.add(consent.checkId);
            rowOf.add(fits ? rows.size() : null);
            if (fits) {
                rows.add(
                    new PW_Background_Check__c(
                        Id = consent.checkId,
                        PW_Consent_Waiver__c = consent.acceptanceId,
                        PW_Consent_Given_On__c = consent.signedOn == null ? Datetime.now() : consent.signedOn
                    )
                );
            }
        }
        return rowOf;
    }

    // A row fits when its check still waits on consent, is the given person's, and names a form.
    private static Boolean fits(PW_CheckConsentDto consent, Map<Id, PW_Background_Check__c> waiting) {
        PW_Background_Check__c check = consent == null ? null : waiting.get(consent.checkId);
        return check != null &&
            consent.contactId != null &&
            check.PW_Contact__c == consent.contactId &&
            consent.acceptanceId != null;
    }

    private static PW_RecordResultDto result(Id checkId, Boolean success) {
        PW_RecordResultDto result = new PW_RecordResultDto();
        result.recordId = checkId;
        result.success = success;
        result.errorKey = success ? null : LABEL_NOT_FOUND;
        return result;
    }
}
