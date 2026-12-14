/**
 * Anonymizing for the Requests part of the DataRequests service (DataRequests.anonymizeContacts,
 * and approved Delete My Data requests). Each person's Contact gets placeholder names and loses
 * their contact details, home address, birthdate, emergency contact, photo, calendar feed, and
 * self-reported demographics, and Anonymized On is set. Their Application Answers lose the answer
 * text, their Messages lose the subject, body, and address, and their Portal Sessions are
 * revoked. Hours and their totals stay for reporting. Waiver Signatures that ended less than Keep
 * Signed Waivers (Years) ago, or have no end, are kept as they are; older ones lose the typed name,
 * address, and browser.
 *
 * Why without sharing and system mode: no one has edit access to Portal Sessions, Anonymized On,
 * or a signed waiver's typed name, and staff may not own the records a person made in the portal.
 * Callers check first: PW_DataRequestsRequestsService lets only someone who may edit Data
 * Requests (a describe check: coordinators and admins) anonymize, and only people that caller can
 * see; PW_DataRequestsDecisions anonymizes only the person a Delete My Data request it read in
 * user mode is about. Every query here is filtered to the Contacts given.
 *
 * The person's records are read with their Contact, before it changes: clearing the email address
 * makes the Contact trigger end their sign-ins, and the count of revoked sessions must include
 * those.
 */
public without sharing class PW_DataRequestsAnonymizeSystem {
    /** The placeholder first name. */
    public static final String PLACEHOLDER_FIRST = 'Anonymized';
    /** The placeholder last name, and the placeholder for a typed signature. */
    public static final String PLACEHOLDER_LAST = 'Person';
    private static final Integer DEFAULT_WAIVER_YEARS = 7;
    private static final Integer MAX_ROWS = 10000;

    private final Map<Id, PW_AnonymizeResultDto> resultOf = new Map<Id, PW_AnonymizeResultDto>();
    private final Map<Id, List<SObject>> changesOf = new Map<Id, List<SObject>>();
    private final Date keepWaiversFrom = Date.today().addYears(-waiverYears());

    /**
     * Anonymizes people. One person's failure never stops the rest.
     * @param contactIds the people
     * @return what was done for each person found, by Contact Id
     */
    public static Map<Id, PW_AnonymizeResultDto> anonymize(Set<Id> contactIds) {
        PW_DataRequestsAnonymizeSystem run = new PW_DataRequestsAnonymizeSystem();
        if (contactIds == null || contactIds.isEmpty()) {
            return run.resultOf;
        }
        List<Contact> placeholders = run.read(contactIds);
        if (!placeholders.isEmpty()) {
            run.save(placeholders);
        }
        return run.resultOf;
    }

    // Reads each person with their sessions, messages, waivers, and answers, and lists the
    // changes for each person.
    private List<Contact> read(Set<Id> contactIds) {
        List<Contact> placeholders = new List<Contact>();
        for (Contact person : [
            SELECT
                Id,
                PW_Lifetime_Hours__c,
                (SELECT Id FROM PW_Portal_Sessions__r WHERE PW_Revoked__c = FALSE),
                (SELECT Id FROM PW_Messages__r),
                (SELECT Id, PW_Expires_On__c FROM PW_Waiver_Acceptances__r)
            FROM Contact
            WHERE Id IN :contactIds
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ]) {
            PW_AnonymizeResultDto result = startResult(person);
            List<SObject> changes = new List<SObject>();
            for (PW_Portal_Session__c session : person.PW_Portal_Sessions__r) {
                changes.add(new PW_Portal_Session__c(Id = session.Id, PW_Revoked__c = true));
                result.sessionsRevoked++;
            }
            for (PW_Message__c message : person.PW_Messages__r) {
                changes.add(
                    new PW_Message__c(
                        Id = message.Id,
                        PW_Subject__c = null,
                        PW_Body__c = null,
                        PW_Email_Address__c = null
                    )
                );
            }
            for (PW_Waiver_Acceptance__c waiver : person.PW_Waiver_Acceptances__r) {
                addWaiver(waiver, result, changes);
            }
            changesOf.put(person.Id, changes);
            placeholders.add(placeholdersFor(person.Id));
        }
        if (!placeholders.isEmpty()) {
            addAnswers();
        }
        return placeholders;
    }

    private void addAnswers() {
        for (PW_Application_Answer__c answer : [
            SELECT Id, PW_Application__r.PW_Contact__c
            FROM PW_Application_Answer__c
            WHERE PW_Application__r.PW_Contact__c IN :resultOf.keySet()
            WITH SYSTEM_MODE
            LIMIT :MAX_ROWS
        ]) {
            changesOf.get(answer.PW_Application__r.PW_Contact__c)
                .add(new PW_Application_Answer__c(Id = answer.Id, PW_Answer_Text__c = null));
        }
    }

    private PW_AnonymizeResultDto startResult(Contact person) {
        PW_AnonymizeResultDto result = new PW_AnonymizeResultDto();
        result.contactId = person.Id;
        result.anonymized = false;
        result.hoursKept = person.PW_Lifetime_Hours__c;
        if (result.hoursKept == null) {
            result.hoursKept = 0;
        }
        result.sessionsRevoked = 0;
        result.waiversKept = 0;
        resultOf.put(person.Id, result);
        return result;
    }

    // A waiver that has not ended, or ended within the retention years, is kept as it is.
    private void addWaiver(PW_Waiver_Acceptance__c waiver, PW_AnonymizeResultDto result, List<SObject> changes) {
        if (waiver.PW_Expires_On__c == null || waiver.PW_Expires_On__c >= keepWaiversFrom) {
            result.waiversKept++;
            result.errorKey = PW_DataRequestsRequestsService.LABEL_WAIVER_HOLD;
            return;
        }
        changes.add(
            new PW_Waiver_Acceptance__c(
                Id = waiver.Id,
                PW_Typed_Name__c = PLACEHOLDER_LAST,
                PW_IP_Address__c = null,
                PW_User_Agent__c = null
            )
        );
    }

    // Saves the Contacts one by one; only people whose Contact was saved lose the rest.
    private void save(List<Contact> placeholders) {
        List<Database.SaveResult> saved = Database.update(placeholders, false, AccessLevel.SYSTEM_MODE);
        List<SObject> rest = new List<SObject>();
        for (Integer i = 0; i < saved.size(); i++) {
            PW_AnonymizeResultDto result = resultOf.get(placeholders[i].Id);
            result.anonymized = saved[i].isSuccess();
            if (saved[i].isSuccess()) {
                rest.addAll(changesOf.get(placeholders[i].Id));
            } else {
                result.errorKey = PW_Exception.LABEL_VALIDATION;
                result.sessionsRevoked = 0;
                result.waiversKept = 0;
            }
        }
        if (!rest.isEmpty()) {
            Database.update(byKind(rest), AccessLevel.SYSTEM_MODE);
        }
    }

    // One update takes several kinds of record when each kind is together.
    private static List<SObject> byKind(List<SObject> records) {
        Map<SObjectType, List<SObject>> kinds = new Map<SObjectType, List<SObject>>();
        for (SObject record : records) {
            SObjectType kind = record.getSObjectType();
            if (!kinds.containsKey(kind)) {
                kinds.put(kind, new List<SObject>());
            }
            kinds.get(kind).add(record);
        }
        List<SObject> ordered = new List<SObject>();
        for (List<SObject> sameKind : kinds.values()) {
            ordered.addAll(sameKind);
        }
        return ordered;
    }

    private static Contact placeholdersFor(Id contactId) {
        return new Contact(
            Id = contactId,
            FirstName = PLACEHOLDER_FIRST,
            LastName = PLACEHOLDER_LAST,
            Email = null,
            Phone = null,
            MobilePhone = null,
            HomePhone = null,
            OtherPhone = null,
            Birthdate = null,
            Title = null,
            Department = null,
            Description = null,
            MailingStreet = null,
            MailingCity = null,
            MailingPostalCode = null,
            OtherStreet = null,
            OtherCity = null,
            OtherPostalCode = null,
            PW_Guardian__c = null,
            PW_Emergency_Contact_Name__c = null,
            PW_Emergency_Contact_Phone__c = null,
            PW_Emergency_Contact_Relation__c = null,
            PW_Photo_File_Id__c = null,
            PW_Calendar_Feed_Digest__c = null,
            PW_Email_Opt_In__c = false,
            PW_Leaderboard_Opt_In__c = false,
            PW_Age_Range__c = null,
            PW_Gender__c = null,
            PW_Race_Ethnicity__c = null,
            PW_Veteran_Status__c = null,
            PW_Disability_Status__c = null,
            PW_Anonymized_On__c = Datetime.now()
        );
    }

    private static Integer waiverYears() {
        Decimal configured = PW_Settings__mdt.getInstance('Default')?.PW_Waiver_Retention_Years__c;
        return configured == null || configured < 0 ? DEFAULT_WAIVER_YEARS : configured.intValue();
    }
}
