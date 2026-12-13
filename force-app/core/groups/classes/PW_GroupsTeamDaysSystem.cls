/**
 * Record access for the public team day form: whether the requester's email belongs to exactly one
 * Contact, and saving the Team Day Request.
 *
 * Why system mode and without sharing: `Groups.requestTeamDay` is a public form. It runs as the site
 * guest user, who by design holds no object permissions and no sharing (see the guest-safe endpoint
 * standards), yet the request must be saved for staff, and Requested By must point at the person's
 * Contact when their email matches exactly one. Only `PW_GroupsTeamDaysService.requestTeamDay` calls
 * this class, after it has checked every input and counted the rate limits. The Contact query reads
 * only Ids by the exact email the form sent, nothing it reads is returned to the caller, and the
 * only record it writes is the new request, built field by field from the checked input.
 */
public without sharing class PW_GroupsTeamDaysSystem {
    /**
     * Finds the Contact whose email is the given address, when exactly one has it.
     * @param normalizedEmail the email, trimmed and lowercase
     * @return the Contact Id, or null when no Contact or more than one has the email
     */
    public static Id onlyContactWithEmail(String normalizedEmail) {
        List<Contact> found = [
            SELECT Id
            FROM Contact
            WHERE Email = :normalizedEmail
            WITH SYSTEM_MODE
            LIMIT 2
        ];
        return found.size() == 1 ? found[0].Id : null;
    }

    /**
     * Saves a new Team Day Request from the public form.
     * @param request the request, built by the service from checked input
     * @return the saved request
     */
    public static PW_Team_Day_Request__c saveRequest(PW_Team_Day_Request__c request) {
        Database.insert(request, AccessLevel.SYSTEM_MODE);
        return request;
    }
}
