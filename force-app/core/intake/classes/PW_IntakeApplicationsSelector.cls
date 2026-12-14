/**
 * Staff reads for Intake applications, in user mode: the form a paper application uses, Contacts
 * that may be the applicant, the review queue, one application with its answers, and the
 * applications and screening plans a decision needs. Every value goes in a bind.
 */
public inherited sharing class PW_IntakeApplicationsSelector {
    /** The most Contacts read as possible matches at once. */
    public static final Integer MAX_CANDIDATES = 1000;
    /** The most applications the review queue lists. */
    public static final Integer MAX_QUEUE = 1000;
    /** A form's fields and its questions in order, without the WHERE clause. */
    public static final String FORM_QUERY =
        'SELECT Id, Name, PW_Active__c, PW_Program__c, PW_Chapter__c,' +
        ' (SELECT Id, PW_Question_Text__c, PW_Answer_Type__c, PW_Required__c, PW_Options__c, PW_Maps_To_Field__c' +
        ' FROM PW_Questions__r ORDER BY PW_Order__c ASC, Id ASC)' +
        ' FROM PW_Intake_Form__c WHERE PW_Url_Slug__c = :slug LIMIT 1';
    /** Contacts with an email, phone, or last name in the binds, oldest first. */
    /** One application by this person on this form that waits for a decision (A41, RT-37). */
    public static final String WAITING_QUERY =
        'SELECT Id FROM PW_Application__c WHERE PW_Contact__c = :contactId AND PW_Intake_Form__c = :formId' +
        ' AND PW_Status__c IN (\'Submitted\', \'In Review\') LIMIT 1';
    /** The oldest Contact with exactly this email (A41, RT-33). */
    public static final String EMAIL_MATCH_QUERY =
        'SELECT Id, Name, FirstName, LastName, Email, Phone FROM Contact' +
        ' WHERE Email = :email ORDER BY CreatedDate ASC, Id ASC LIMIT 1';
    /** Contacts that share the email, phone, or last name, oldest first, bounded. */
    public static final String CANDIDATE_QUERY =
        'SELECT Id, Name, FirstName, LastName, Email, Phone FROM Contact' +
        ' WHERE Email IN :emails OR Phone IN :phones OR LastName IN :lastNames' +
        ' ORDER BY CreatedDate ASC, Id ASC LIMIT :maxRows';
    private static final String APPLICATION_FIELDS =
        'SELECT Id, PW_Contact__c, PW_Contact__r.Name, PW_Contact__r.FirstName, PW_Contact__r.LastName,' +
        ' PW_Contact__r.Email, PW_Contact__r.Phone, PW_Intake_Form__r.Name, PW_Status__c, PW_Submitted_On__c,' +
        ' PW_Matched_Existing__c, PW_Reviewer__r.Name';

    /**
     * A form by its web address, with its questions in order.
     * @param slug the web address
     * @return the form, or null when the user cannot see it or no form uses the address
     */
    public PW_Intake_Form__c formBySlug(String slug) {
        List<PW_Intake_Form__c> forms = Database.queryWithBinds(
            FORM_QUERY,
            new Map<String, Object>{ 'slug' => slug },
            AccessLevel.USER_MODE
        );
        return forms.isEmpty() ? null : forms[0];
    }

    /**
     * Contacts that may be one of the people described.
     * @param people the applicants' names, emails, and phones
     * @return the Contacts, oldest first
     */
    public List<Contact> candidatesFor(List<Contact> people) {
        return Database.queryWithBinds(CANDIDATE_QUERY, candidateBinds(people), AccessLevel.USER_MODE);
    }

    /**
     * The binds of CANDIDATE_QUERY for some people.
     * @param people the applicants' names, emails, and phones
     * @return the binds
     */
    public static Map<String, Object> candidateBinds(List<Contact> people) {
        Set<String> emails = new Set<String>();
        Set<String> phones = new Set<String>();
        Set<String> lastNames = new Set<String>();
        for (Contact person : people) {
            addIfSet(emails, person.Email);
            addIfSet(phones, person.Phone);
            addIfSet(lastNames, person.LastName);
        }
        return new Map<String, Object>{
            'emails' => emails,
            'phones' => phones,
            'lastNames' => lastNames,
            'maxRows' => MAX_CANDIDATES
        };
    }

    /**
     * Applications for the review queue, oldest first.
     * @param statuses the statuses to list
     * @param filter the optional form, program, and chapter
     * @return the applications
     */
    public List<PW_Application__c> queue(Set<String> statuses, PW_ReviewQueueFilterDto filter) {
        String soql = APPLICATION_FIELDS + ' FROM PW_Application__c WHERE PW_Status__c IN :statuses';
        Map<String, Object> binds = new Map<String, Object>{ 'statuses' => statuses, 'maxRows' => MAX_QUEUE };
        if (filter?.formId != null) {
            soql += ' AND PW_Intake_Form__c = :formId';
            binds.put('formId', filter.formId);
        }
        if (filter?.programId != null) {
            soql += ' AND PW_Program__c = :programId';
            binds.put('programId', filter.programId);
        }
        if (filter?.chapterId != null) {
            soql += ' AND PW_Chapter__c = :chapterId';
            binds.put('chapterId', filter.chapterId);
        }
        soql += ' ORDER BY PW_Submitted_On__c ASC NULLS LAST, Id ASC LIMIT :maxRows';
        return Database.queryWithBinds(soql, binds, AccessLevel.USER_MODE);
    }

    /**
     * One application with its answers.
     * @param applicationId the application
     * @return the application, or null when the user cannot see it or it does not exist
     */
    public PW_Application__c withAnswers(Id applicationId) {
        List<PW_Application__c> applications = Database.queryWithBinds(
            APPLICATION_FIELDS +
                ', (SELECT Id, PW_Question_Text__c, PW_Answer_Text__c, PW_File_Id__c, PW_Form_Question__r.PW_Order__c' +
                ' FROM PW_Answers__r ORDER BY Name ASC)' +
                ' FROM PW_Application__c WHERE Id = :applicationId LIMIT 1',
            new Map<String, Object>{ 'applicationId' => applicationId },
            AccessLevel.USER_MODE
        );
        return applications.isEmpty() ? null : applications[0];
    }

    /**
     * The newest version of uploaded files.
     * @param documentIds the ContentDocument Ids
     * @return the versions
     */
    public List<ContentVersion> latestFiles(Set<Id> documentIds) {
        return Database.queryWithBinds(
            'SELECT Id, Title, ContentDocumentId FROM ContentVersion' +
            ' WHERE ContentDocumentId IN :documentIds AND IsLatest = true',
            new Map<String, Object>{ 'documentIds' => documentIds },
            AccessLevel.USER_MODE
        );
    }

    /**
     * Applications to decide, locked until the decision commits.
     * @param applicationIds the applications
     * @return the ones the user can see
     */
    public List<PW_Application__c> forDecision(Set<Id> applicationIds) {
        return Database.queryWithBinds(
            'SELECT Id, PW_Status__c, PW_Contact__c, PW_Contact__r.PW_Volunteer_Status__c, PW_Program__c,' +
            ' PW_Program__r.Name, PW_Intake_Form__r.Name FROM PW_Application__c WHERE Id IN :applicationIds FOR UPDATE',
            new Map<String, Object>{ 'applicationIds' => applicationIds },
            AccessLevel.USER_MODE
        );
    }

    /**
     * A Contact an application may be moved to.
     * @param contactId the Contact
     * @return the Contact with its Volunteer Status, or null when the user cannot see it
     */
    public Contact contactById(Id contactId) {
        List<Contact> contacts = Database.queryWithBinds(
            'SELECT Id, PW_Volunteer_Status__c FROM Contact WHERE Id = :contactId LIMIT 1',
            new Map<String, Object>{ 'contactId' => contactId },
            AccessLevel.USER_MODE
        );
        return contacts.isEmpty() ? null : contacts[0];
    }

    /**
     * Active program screening plans (not role plans), oldest first.
     * @param programIds the programs
     * @return the plans
     */
    public List<PW_Screening_Plan__c> programPlans(Set<Id> programIds) {
        return Database.queryWithBinds(
            'SELECT Id, PW_Program__c FROM PW_Screening_Plan__c WHERE PW_Program__c IN :programIds' +
            ' AND PW_Role__c = null AND PW_Active__c = true ORDER BY CreatedDate ASC, Id ASC',
            new Map<String, Object>{ 'programIds' => programIds },
            AccessLevel.USER_MODE
        );
    }

    /**
     * The Contacts among these that the user can open.
     * @param contactIds the Contacts to check; nulls are ignored
     * @return the Ids the user can open
     */
    public Set<Id> visibleContactIds(Set<Id> contactIds) {
        Set<Id> asked = new Set<Id>(contactIds);
        asked.remove(null);
        Set<Id> visible = new Set<Id>();
        if (asked.isEmpty()) {
            return visible;
        }
        List<Contact> people = Database.queryWithBinds(
            'SELECT Id FROM Contact WHERE Id IN :asked',
            new Map<String, Object>{ 'asked' => asked },
            AccessLevel.USER_MODE
        );
        for (Contact person : people) {
            visible.add(person.Id);
        }
        return visible;
    }

    /**
     * The first plan for each program, from plans read oldest first.
     * @param plans the plans, oldest first
     * @return the plan Id by program Id
     */
    public static Map<Id, Id> firstPlanByProgram(List<PW_Screening_Plan__c> plans) {
        Map<Id, Id> planByProgram = new Map<Id, Id>();
        for (PW_Screening_Plan__c plan : plans) {
            if (!planByProgram.containsKey(plan.PW_Program__c)) {
                planByProgram.put(plan.PW_Program__c, plan.Id);
            }
        }
        return planByProgram;
    }

    private static void addIfSet(Set<String> values, String value) {
        if (String.isNotBlank(value)) {
            values.add(value.trim());
        }
    }
}
