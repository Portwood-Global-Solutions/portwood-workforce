/**
 * Saves the new Contact an application brings past the org's duplicate rules (A41, RT-30). The
 * insert carries Database.DMLOptions with DuplicateRuleHeader.allowSave, so an Alert rule's near
 * match still saves, and the result says the rule matched so the application is flagged Possible
 * Duplicate. A Block rule still refuses: the result names the Contacts the rule matched, and the
 * caller links the application to the oldest of them and never changes it. Any other failure comes
 * back as its Salesforce status code only, never the record's values.
 */
public inherited sharing class PW_IntakeApplicationsNewPerson {
    // In tests only: what the org's duplicate rules or validation would answer, since a test cannot
    // add a duplicate rule. A result that saved still saves the Contact for real.
    @TestVisible
    private static Result simulated;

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
        Database.DMLOptions options = new Database.DMLOptions();
        options.DuplicateRuleHeader.allowSave = true;
        options.OptAllOrNone = false;
        Result result = read(Database.insert(person, options, mode));
        result.duplicate = result.duplicate || simulated?.duplicate == true;
        return result;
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
