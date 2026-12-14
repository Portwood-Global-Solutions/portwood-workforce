/**
 * What happens after applications are decided: approved people become Active (a Do Not Place
 * person stays as they are) and are enrolled in their program's oldest active screening plan
 * (Screening.enrollApprovedVolunteers, which runs in system mode so the same code works when
 * auto-approve runs as the Automated Process user, A39) and get PW_Application_Approved with a
 * sign-in link from PortalIdentity.issueWelcomeLinks (Intake writes no sign-in records itself);
 * waitlisted people get PW_Application_Waitlisted and declined people PW_Application_Declined with
 * the note as the reason. Merge values: program (the program's name, else the form's), loginLink,
 * and reason. loginLink is a secret merge value (RT-18): Messaging never stores it in the Message
 * and never holds the email for quiet hours. Where the reads and Contact writes run is up to the
 * caller's Store: a reviewer's decision runs as the user (UserStore), and an auto-approval runs
 * through the system.
 */
public inherited sharing class PW_IntakeApplicationsFollowUp {
    /** The Approved outcome. */
    public static final String APPROVED = 'Approved';
    /** The Waitlisted outcome. */
    public static final String WAITLISTED = 'Waitlisted';
    /** The Declined outcome. */
    public static final String DECLINED = 'Declined';
    private static final Map<String, String> TEMPLATE_BY_OUTCOME = new Map<String, String>{
        APPROVED => 'PW_Application_Approved',
        WAITLISTED => 'PW_Application_Waitlisted',
        DECLINED => 'PW_Application_Declined'
    };

    private static final String ACTIVE = 'Active';
    /** The secret merge value that carries the sign-in link (score/templates, RT-18). */
    public static final String LOGIN_LINK = 'loginLink';
    /** The Volunteer Status of someone who must not be approved or placed. */
    public static final String DO_NOT_PLACE = 'Do Not Place';
    // Approval does not change these: Active already, or never to be placed.
    private static final Set<String> STAYS = new Set<String>{ ACTIVE, DO_NOT_PLACE };

    private final String outcome;
    private final String note;
    private final Store store;

    /**
     * Builds the follow-up for one decision.
     * @param outcome Approved, Waitlisted, or Declined
     * @param note the Decision Note, or null
     * @param store where the reads and Contact writes run
     */
    public PW_IntakeApplicationsFollowUp(String outcome, String note, Store store) {
        this.outcome = outcome;
        this.note = note;
        this.store = store;
    }

    /**
     * True for an approval.
     * @return whether the outcome is Approved
     */
    public Boolean approves() {
        return outcome == APPROVED;
    }

    /**
     * The change that records the decision on an application.
     * @param application the application read for the decision
     * @return the fields to update
     */
    public PW_Application__c decided(PW_Application__c application) {
        return new PW_Application__c(
            Id = application.Id,
            PW_Contact__c = application.PW_Contact__c,
            PW_Status__c = outcome,
            PW_Reviewer__c = store.reviewerId(),
            PW_Reviewed_On__c = Datetime.now(),
            PW_Decision_Note__c = note
        );
    }

    /**
     * Activates and enrolls approved people and sends everyone their email.
     * @param decided the applications whose decision was saved
     */
    public void run(List<PW_Application__c> decided) {
        if (decided.isEmpty()) {
            return;
        }
        Map<Id, String> linkByContact = new Map<Id, String>();
        if (approves()) {
            activate(decided);
            enroll(decided);
            linkByContact = welcomeLinks(decided);
        }
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (PW_Application__c application : decided) {
            sends.add(send(application, linkByContact.get(application.PW_Contact__c)));
        }
        PW_MessagingServices.sends().sendTemplated(sends);
    }

    private void activate(List<PW_Application__c> decided) {
        Map<Id, Contact> changes = new Map<Id, Contact>();
        for (PW_Application__c application : decided) {
            String status = application.PW_Contact__r?.PW_Volunteer_Status__c;
            if (!STAYS.contains(status)) {
                changes.put(
                    application.PW_Contact__c,
                    new Contact(Id = application.PW_Contact__c, PW_Volunteer_Status__c = ACTIVE)
                );
            }
        }
        store.activate(changes.values());
    }

    private void enroll(List<PW_Application__c> decided) {
        Map<Id, Set<Id>> peopleByProgram = new Map<Id, Set<Id>>();
        for (PW_Application__c application : decided) {
            if (application.PW_Program__c != null) {
                if (!peopleByProgram.containsKey(application.PW_Program__c)) {
                    peopleByProgram.put(application.PW_Program__c, new Set<Id>());
                }
                peopleByProgram.get(application.PW_Program__c).add(application.PW_Contact__c);
            }
        }
        if (peopleByProgram.isEmpty()) {
            return;
        }
        Map<Id, Id> planByProgram = PW_IntakeApplicationsSelector.firstPlanByProgram(
            store.programPlans(peopleByProgram.keySet())
        );
        for (Id programId : planByProgram.keySet()) {
            PW_ScreeningServices.approval()
                .enrollApprovedVolunteers(planByProgram.get(programId), new List<Id>(peopleByProgram.get(programId)));
        }
    }

    private static Map<Id, String> welcomeLinks(List<PW_Application__c> decided) {
        Set<Id> contactIds = new Set<Id>();
        for (PW_Application__c application : decided) {
            contactIds.add(application.PW_Contact__c);
        }
        Map<Id, String> linkByContact = new Map<Id, String>();
        for (PW_WelcomeLinkDto link : PW_PortalIdentityServices.signIn().issueWelcomeLinks(new List<Id>(contactIds))) {
            linkByContact.put(link.contactId, link.loginLink);
        }
        return linkByContact;
    }

    private PW_TemplatedSendDto send(PW_Application__c application, String link) {
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.contactId = application.PW_Contact__c;
        send.templateKey = TEMPLATE_BY_OUTCOME.get(outcome);
        send.relatedRecordId = application.Id;
        String program = application.PW_Program__r?.Name;
        send.mergeValues = new Map<String, String>{
            'program' => program == null ? application.PW_Intake_Form__r?.Name : program
        };
        if (outcome == DECLINED) {
            send.mergeValues.put('reason', note);
        }
        if (link != null) {
            send.mergeValues.put(LOGIN_LINK, link);
        }
        return send;
    }

    /**
     * Where the follow-up reads screening plans and saves Contacts, and who is the reviewer.
     */
    public interface Store {
        /**
         * The active screening plans with no role for these programs, oldest first.
         * @param programIds the programs
         * @return the plans
         */
        List<PW_Screening_Plan__c> programPlans(Set<Id> programIds);

        /**
         * Saves the people made Active; a row that fails is left as it was.
         * @param people the Contacts with their new Volunteer Status
         */
        void activate(List<Contact> people);

        /**
         * The reviewer to record on each decided application, or null when no one reviewed it.
         * @return the reviewer's user Id, or null
         */
        Id reviewerId();
    }

    /**
     * A reviewer's decision: reads and writes run as the user, who is the reviewer.
     */
    public inherited sharing class UserStore implements Store {
        private final PW_IntakeApplicationsSelector selector;

        /**
         * Builds the store on the user's reads.
         * @param selector the reads
         */
        public UserStore(PW_IntakeApplicationsSelector selector) {
            this.selector = selector;
        }

        /**
         * The program plans, read as the user.
         * @param programIds the programs
         * @return the plans
         */
        public List<PW_Screening_Plan__c> programPlans(Set<Id> programIds) {
            return selector.programPlans(programIds);
        }

        /**
         * Saves the people as the user.
         * @param people the Contacts with their new Volunteer Status
         */
        public void activate(List<Contact> people) {
            Database.update(people, false, AccessLevel.USER_MODE);
        }

        /**
         * The user deciding.
         * @return the user's Id
         */
        public Id reviewerId() {
            return UserInfo.getUserId();
        }
    }
}
