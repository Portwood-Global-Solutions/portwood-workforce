/**
 * One eligibility check, named by an Eligibility Check record (`PW_Eligibility_Check__mdt`,
 * Check Class). Portwood's own checks implement it, and so can an organization's own check: add
 * a class that implements this interface and has a public no-argument constructor, then an active
 * Eligibility Check record naming it. Checks run in the record's Order.
 *
 * A check reads only what `PW_EligibilityFacts` already loaded (it must not query or write, so a
 * check of 200 people against 50 shifts stays within its limits) and calls `facts.refuse` for each
 * person and shift (or role) it turns down. A check that throws stops the whole call with
 * PW_Error_Elg_Rule_Failed, and the error is logged with the class name.
 */
public interface PW_IEligibilityCheck {
    /**
     * Turns down the people and shifts (or roles) this check does not allow.
     * @param facts every person, shift, role, and record the call loaded, and the targets to judge
     */
    void apply(PW_EligibilityFacts facts);
}
