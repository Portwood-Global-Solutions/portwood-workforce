/**
 * The Households part of the People service (score/contracts/people.yaml, A15): a household
 * Account for every volunteer, so staff can be given access to them. A Contact with no Account is
 * private, and no share reaches it. The work runs in system mode in PW_PeopleHouseholdsSystem,
 * because portal sign-ups create Contacts as the site guest. The Contact trigger calls this part
 * after insert and when a Volunteer Status is set, and the nightly PW_HouseholdJob calls it for
 * every volunteer still without an Account.
 */
public with sharing class PW_PeopleHouseholdsService implements PW_IPeopleHouseholdsService {
    private static final Integer MAX_IDS = 200;

    /**
     * Give each given Contact that has a Volunteer Status and no Account a household Account of
     * its own, "{LastName} Household", owned by the Household Owner setting. Answers 0 when Make
     * Households is off or NPSP gives Contacts their Accounts.
     * @param contactIds up to 200 Contacts; others are left alone
     * @return how many Contacts were given an Account
     */
    public Integer assignHouseholds(List<Id> contactIds) {
        Set<Id> ids = contactIds == null ? new Set<Id>() : new Set<Id>(contactIds);
        ids.remove(null);
        if (ids.size() > MAX_IDS) {
            throw new PW_Exception('assignHouseholds takes at most 200 Contacts').withLabelKey('PW_Error_Too_Many');
        }
        return PW_PeopleHouseholdsSystem.assign(ids);
    }
}
