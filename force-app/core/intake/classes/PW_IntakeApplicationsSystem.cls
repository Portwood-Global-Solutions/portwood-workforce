/**
 * Intake application reads and writes that cannot run as the user.
 *
 * Why system mode and without sharing: the public Apply page runs as the portal guest user, who
 * holds no object permissions by design, yet must read the published form, look for the Contact the
 * applicant already is, and save the application. And Matched an Existing Person and Possible
 * Duplicate are set only by Portwood code: no permission set may edit them, so even a staff paper
 * application saves its application row here. A paper application looks for the applicant here
 * too, so a staff member who cannot open that person does not make a second Contact for them; the
 * service then reads what it returns as the user and hides anyone the user cannot open. Only
 * PW_IntakeApplicationsService and PW_IntakeApplicationsSubmission call this class. The public
 * path reads only the active form at one web address and Contacts with the applicant's own email,
 * phone, or last name, and it answers with the same SubmitResult whatever it found, so nothing read
 * here reaches the caller.
 */
public without sharing class PW_IntakeApplicationsSystem {
    /**
     * The form at a web address, with its questions in order.
     * @param slug the web address
     * @return the form, or null when no form uses the address
     */
    public static PW_Intake_Form__c formBySlug(String slug) {
        List<PW_Intake_Form__c> forms = Database.queryWithBinds(
            PW_IntakeApplicationsSelector.FORM_QUERY,
            new Map<String, Object>{ 'slug' => slug },
            AccessLevel.SYSTEM_MODE
        );
        return forms.isEmpty() ? null : forms[0];
    }

    /**
     * Contacts that may be the applicant, whoever may see them.
     * @param person the applicant's name, email, and phone
     * @return the Contacts, oldest first
     */
    public static List<Contact> candidatesFor(Contact person) {
        // A41 (RT-33): the email match is its own query, so no crowd of namesakes can push it
        // past the candidates' limit; the bounded candidates only flag possible duplicates.
        List<Contact> found = Database.queryWithBinds(
            PW_IntakeApplicationsSelector.EMAIL_MATCH_QUERY,
            new Map<String, Object>{ 'email' => person.Email },
            AccessLevel.SYSTEM_MODE
        );
        Set<Id> seen = new Map<Id, Contact>(found).keySet();
        for (
            Contact candidate : (List<Contact>) Database.queryWithBinds(
                PW_IntakeApplicationsSelector.CANDIDATE_QUERY,
                PW_IntakeApplicationsSelector.candidateBinds(new List<Contact>{ person }),
                AccessLevel.SYSTEM_MODE
            )
        ) {
            if (!seen.contains(candidate.Id)) {
                found.add(candidate);
            }
        }
        return found;
    }

    /**
     * True when the person already has an application on this form that waits for a decision
     * (A41, RT-37), whoever may see it. It runs for a new person too, with no Contact, so a known and
     * an unknown email make the same queries.
     * @param contactId the person, or null for someone new
     * @param formId the form
     * @return whether one is Submitted or In Review
     */
    public static Boolean hasWaiting(Id contactId, Id formId) {
        return !Database.queryWithBinds(
                PW_IntakeApplicationsSelector.WAITING_QUERY,
                new Map<String, Object>{ 'contactId' => contactId, 'formId' => formId },
                AccessLevel.SYSTEM_MODE
            )
            .isEmpty();
    }

    /**
     * The oldest of the Contacts a Block duplicate rule matched (A41, RT-30).
     * @param contactIds the matched Contacts
     * @return the oldest one's Id, or null when none is left
     */
    public static Id oldestOf(List<Id> contactIds) {
        List<Contact> oldest = [
            SELECT Id
            FROM Contact
            WHERE Id IN :contactIds
            WITH SYSTEM_MODE
            ORDER BY CreatedDate ASC, Id ASC
            LIMIT 1
        ];
        return oldest.isEmpty() ? null : oldest[0].Id;
    }

    /**
     * Saves a public application and everything with it.
     * @param submission the checked and linked submission
     * @return the application's Id
     */
    public static Id savePublic(PW_IntakeApplicationsSubmission submission) {
        return submission.save(new SystemWriter(), 'Portal');
    }

    /**
     * Inserts one application with its system-set flags.
     * @param application the new application
     */
    public static void insertApplication(PW_Application__c application) {
        Database.insert(application, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Saves a public application's records in system mode: the guest has no object access.
     */
    private without sharing class SystemWriter implements PW_IntakeApplicationsSubmission.Writer {
        /**
         * Inserts records in system mode.
         * @param records the records
         */
        public void insertAll(List<SObject> records) {
            Database.insert(records, AccessLevel.SYSTEM_MODE);
        }

        /**
         * Inserts the new Contact in system mode, past Alert duplicate rules.
         * @param person the new Contact
         * @return what happened
         */
        public PW_IntakeApplicationsNewPerson.Result insertPerson(Contact person) {
            // A41 (RT-34): the public form's new Contact gets its household from the Application
            // Submitted follow-up, not in the guest's transaction.
            PW_ContactTriggerHandler.holdHouseholds();
            try {
                return PW_IntakeApplicationsNewPerson.save(person, AccessLevel.SYSTEM_MODE);
            } finally {
                PW_ContactTriggerHandler.releaseHouseholds();
            }
        }

        /**
         * Saves the name and phone an applicant matched by email typed as one As sent answer, in its
         * own insert (A41, RT-34); a new Contact already holds what they typed.
         * @param application the saved application
         * @param typed what the applicant sent
         */
        public void keepAsSent(PW_Application__c application, PW_ApplicationSubmissionDto typed) {
            if (application.PW_Matched_Existing__c != true) {
                return;
            }
            List<String> parts = new List<String>{ typed.firstName.trim() + ' ' + typed.lastName.trim() };
            if (String.isNotBlank(typed.phone)) {
                parts.add(typed.phone.trim());
            }
            Database.insert(
                new PW_Application_Answer__c(
                    PW_Application__c = application.Id,
                    PW_Question_Text__c = PW_IntakeApplicationsSubmission.AS_SENT,
                    PW_Answer_Text__c = String.join(parts, ', ')
                ),
                AccessLevel.SYSTEM_MODE
            );
        }

        /**
         * Finds an application's files in system mode, through its ContentDocumentLinks: the site
         * guest cannot read back a ContentVersion it inserted, even in system mode (INT-013 fix).
         * @param applicationId the application
         * @return each file's ContentDocument Id by its latest version's Id
         */
        public Map<Id, Id> documentsByVersion(Id applicationId) {
            return PW_IntakeApplicationsFiles.documentsByVersion(
                [
                    SELECT ContentDocumentId, ContentDocument.LatestPublishedVersionId
                    FROM ContentDocumentLink
                    WHERE LinkedEntityId = :applicationId
                    WITH SYSTEM_MODE
                ]
            );
        }
    }
}
