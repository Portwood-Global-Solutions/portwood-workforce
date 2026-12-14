/**
 * Saves the new Contact an application brings past the org's duplicate rules (A41, RT-30). The
 * insert carries Database.DMLOptions with DuplicateRuleHeader.allowSave, so an Alert rule's near
 * match still saves. A save let through that way reports no match, so the rules are asked first
 * with Datacloud.FindDuplicates (no query and no DML), and a match flags the application Possible
 * Duplicate. The rules see what the running user may see, unless a rule bypasses sharing. A Block rule still refuses: the result names the Contacts the rule matched, and the
 * caller links the application to the oldest of them and never changes it. Any other failure comes
 * back as its Salesforce status code only, never the record's values.
 */
public inherited sharing class PW_IntakeApplicationsNewPerson {
    // In tests only: what the org's duplicate rules or validation would answer, since a test cannot
    // add a duplicate rule. A result that saved still saves the Contact for real.
    @TestVisible
    private static Result simulated;
    // In tests only: false makes an Alert rule refuse the save as a Block rule does, so a test can
    // see a real refusal from the org's own rules.
    @TestVisible
    private static Boolean allowAlerts = true;

    /**
     * Inserts the Contact in the given mode, past Alert duplicate rules.
     * @param person the new Contact; its Id is set when it saves
     * @param mode USER_MODE for staff, SYSTEM_MODE for the public form
     * @return what happened
     */
    public static Result save(Contact person, AccessLevel mode) {
        if (simulated != null && simulated.saved != true) {
            return simulated;
        }
        Boolean matched = rulesMatch(person);
        Database.DMLOptions options = new Database.DMLOptions();
        options.DuplicateRuleHeader.allowSave = allowAlerts;
        options.OptAllOrNone = false;
        Result result = read(Database.insert(person, options, mode));
        result.duplicate = result.duplicate || matched || simulated?.duplicate == true;
        return result;
    }

    /**
     * True when one of the org's active duplicate rules finds a Contact like this one.
     * @param person the new Contact, not yet saved
     * @return whether a rule matched; false when the org has no active rule on Contact
     */
    public static Boolean rulesMatch(Contact person) {
        List<Datacloud.FindDuplicatesResult> found;
        try {
            found = Datacloud.FindDuplicates.findDuplicates(new List<SObject>{ person });
        } catch (Exception noActiveRule) {
            return false;
        }
        for (Datacloud.DuplicateResult rule : found[0].getDuplicateResults()) {
            if (matchCount(rule) > 0) {
                return true;
            }
        }
        return false;
    }

    private static Integer matchCount(Datacloud.DuplicateResult rule) {
        Integer count = 0;
        for (Datacloud.MatchResult match : rule.getMatchResults()) {
            count += match.getSize();
        }
        return count;
    }

    /**
     * What one insert answered.
     * @param saved the insert's result
     * @return whether it saved, whether a duplicate rule matched, the Contacts it matched, and the
     *     status code of any other error
     */
    public static Result read(Database.SaveResult saved) {
        Result result = new Result();
        result.saved = saved.isSuccess();
        for (Database.Error error : saved.getErrors()) {
            if (error instanceof Database.DuplicateError) {
                result.duplicate = true;
                result.matchedIds.addAll(matchedContacts((Database.DuplicateError) error));
            } else if (result.statusCode == null) {
                result.statusCode = String.valueOf(error.getStatusCode());
            }
        }
        return result;
    }

    /**
     * The Contact a Block rule's refusal sends the application to: the oldest it matched.
     * @param refused a save that did not go through
     * @return the oldest matched Contact's Id
     * @throws SaveFailedException with the status code when no rule matched a Contact
     */
    public static Id blockedMatch(Result refused) {
        Id matched = refused.matchedIds.isEmpty() ? null : PW_IntakeApplicationsSystem.oldestOf(refused.matchedIds);
        if (matched == null) {
            throw new SaveFailedException(refused.statusCode ?? 'DUPLICATES_DETECTED');
        }
        return matched;
    }

    /**
     * A failure's type and status code for the log, with nothing the applicant typed.
     * @param failure the failure
     * @return the type, then the status code when it adds one
     */
    public static String describe(Exception failure) {
        String status = statusOf(failure);
        return status == failure.getTypeName() ? status : failure.getTypeName() + ' ' + status;
    }

    /**
     * A failure's Salesforce status code, never its message, which can carry what was typed.
     * @param failure what was thrown
     * @return the status code, or the exception's type
     */
    public static String statusOf(Exception failure) {
        if (failure instanceof DmlException) {
            return String.valueOf(((DmlException) failure).getDmlType(0));
        }
        return failure instanceof SaveFailedException ? failure.getMessage() : failure.getTypeName();
    }

    private static List<Id> matchedContacts(Database.DuplicateError error) {
        List<Id> ids = new List<Id>();
        for (Datacloud.MatchResult match : error.getDuplicateResult().getMatchResults()) {
            for (Datacloud.MatchRecord record : match.getMatchRecords()) {
                Id recordId = record.getRecord().Id;
                if (recordId?.getSObjectType() == Contact.SObjectType) {
                    ids.add(recordId);
                }
            }
        }
        return ids;
    }

    /** What saving a new Contact answered. */
    public class Result {
        /** True when the Contact saved. */
        public Boolean saved = false;
        /** True when a duplicate rule matched, whether or not it let the save through. */
        public Boolean duplicate = false;
        /** The Contacts a Block rule matched. */
        public List<Id> matchedIds = new List<Id>();
        /** The status code of a failure that was not a duplicate rule. */
        public String statusCode;
    }

    /** A save that failed for a reason other than a duplicate rule; the message is its status code. */
    public class SaveFailedException extends Exception {
    }
}
