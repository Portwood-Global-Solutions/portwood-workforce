/**
 * The reads and writes of the Stipends part that no signed-in person may do in user mode: a
 * volunteer's own expense claim from the portal, and the Payout fields only Portwood sets.
 *
 * Why without sharing and system mode: a volunteer signed in by magic link is the site guest user,
 * which has no object access at all, so the claim, its receipt file, and the mileage rate are read
 * and written here. Every claim is saved for the Contact of the resolved identity, which the
 * service passes in; no Id from the client is used. Payout Request ID and Over Yearly Limit are
 * read-only for every permission set (systemManaged in the score), so staff cannot forge a
 * Correlation ID or clear the yearly limit flag; the service inserts Payouts here only under a
 * batch the coordinator just saved in user mode.
 */
public without sharing class PW_ProviderSlotsStipendsSystem {
    private static final String PER_MILE = 'Per Mile';

    /**
     * What a claim is worth: miles times the mileage rate for a mileage claim when a rule pays by
     * the mile, and otherwise the amount the volunteer gave.
     * @param claim the claim
     * @return the amount, or null when there is none
     */
    public static Decimal claimAmount(PW_ExpenseClaimInputDto claim) {
        Decimal rate = claim.kind == 'Mileage' ? mileageRate(claim.claimDate) : null;
        return rate == null ? claim.amount : (rate * claim.miles).setScale(2);
    }

    /**
     * The mileage rate on a day: the newest active Per Mile Stipend Rule in effect then.
     * @param onDay the day the miles were driven
     * @return the rate, or null when no rule pays by the mile
     */
    private static Decimal mileageRate(Date onDay) {
        List<PW_Stipend_Rule__c> rules = [
            SELECT PW_Rate__c
            FROM PW_Stipend_Rule__c
            WHERE
                PW_Active__c = TRUE
                AND PW_Rate_Type__c = :PER_MILE
                AND (PW_Effective_From__c = NULL
                OR PW_Effective_From__c <= :onDay)
                AND (PW_Effective_To__c = NULL
                OR PW_Effective_To__c >= :onDay)
            WITH SYSTEM_MODE
            ORDER BY PW_Effective_From__c DESC NULLS LAST
            LIMIT 1
        ];
        return rules.isEmpty() ? null : rules[0].PW_Rate__c;
    }

    /**
     * Saves a volunteer's claim and its receipt photo, linked to the claim.
     * @param claim the claim, already set to the resolved identity's Contact
     * @param receipt the receipt photo, or null
     * @return the saved claim
     */
    public static PW_Expense_Claim__c saveClaim(PW_Expense_Claim__c claim, PW_FileInputDto receipt) {
        Database.insert(claim, AccessLevel.SYSTEM_MODE);
        if (receipt == null) {
            return claim;
        }
        ContentVersion file = new ContentVersion(
            Title = receipt.fileName,
            PathOnClient = receipt.fileName,
            VersionData = EncodingUtil.base64Decode(receipt.fileBase64),
            FirstPublishLocationId = claim.Id
        );
        Database.insert(file, AccessLevel.SYSTEM_MODE);
        claim.PW_Receipt_File_Id__c = [
            SELECT ContentDocumentId
            FROM ContentVersion
            WHERE Id = :file.Id
            WITH SYSTEM_MODE
        ]
        .ContentDocumentId;
        Database.update(
            new PW_Expense_Claim__c(Id = claim.Id, PW_Receipt_File_Id__c = claim.PW_Receipt_File_Id__c),
            AccessLevel.SYSTEM_MODE
        );
        return claim;
    }

    /**
     * Saves new Payouts with their Request IDs and Over Yearly Limit flags.
     * @param payouts the payouts
     */
    public static void insertPayouts(List<PW_Payout__c> payouts) {
        if (!payouts.isEmpty()) {
            Database.insert(payouts, AccessLevel.SYSTEM_MODE);
        }
    }
}
