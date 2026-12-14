/**
 * Portal reads for the signed-in person's own compliance summary.
 *
 * Why system mode and without sharing: the portal guest user holds no object permissions and no
 * sharing (by design, see the guest-safe endpoint standards), yet a signed-in volunteer must see
 * their own waivers, credentials, and checks. Only PW_EligibilityComplianceService calls this
 * class, and only with the Contact of an identity PW_IdentityResolver has already resolved. Every
 * per-person query is filtered to that one Contact, so nothing about anyone else is read, and the
 * service returns only the summary DTO, never the records.
 */
public without sharing class PW_EligibilityComplianceSystem {
    /**
     * Reads everything the summary needs for one person.
     * @param contactId the signed-in person's Contact, from the resolved identity
     * @return the records
     */
    public PW_EligibilityComplianceService.ComplianceRecords selectForPerson(Id contactId) {
        PW_EligibilityComplianceService.ComplianceRecords records = new PW_EligibilityComplianceService.ComplianceRecords();
        if (contactId == null) {
            return records;
        }
        Set<Id> onlyThisPerson = new Set<Id>{ contactId };
        records.contactIds = onlyThisPerson;
        records.requirements = (List<PW_Requirement__c>) query(
            PW_EligibilityComplianceSelector.REQUIREMENT_QUERY,
            PW_EligibilityComplianceSelector.requirementBinds()
        );
        if (records.requirements.isEmpty()) {
            return records;
        }
        Map<String, Object> binds = PW_EligibilityComplianceSelector.personBinds(onlyThisPerson);
        records.evidence.addAll(query(PW_EligibilityComplianceSelector.WAIVER_QUERY, binds));
        records.evidence.addAll(query(PW_EligibilityComplianceSelector.QUALIFICATION_QUERY, binds));
        records.evidence.addAll(query(PW_EligibilityComplianceSelector.CHECK_QUERY, binds));
        return records;
    }

    private static List<SObject> query(String soql, Map<String, Object> binds) {
        return Database.queryWithBinds(soql, binds, AccessLevel.SYSTEM_MODE);
    }
}
