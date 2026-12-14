/**
 * What happens after applications are decided: approved people become Active (a Do Not Place
 * person stays as they are) and are enrolled in their program's
 * oldest active screening plan (Screening.enrollVolunteers) and get PW_Application_Approved with a
 * sign-in link from PortalIdentity.issueWelcomeLinks (Intake writes no sign-in records itself);
 * waitlisted people get PW_Application_Waitlisted and declined people PW_Application_Declined with
 * the note as the reason. Merge values: program (the program's name, else the form's), link, and
 * reason.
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
    private static final String DO_NOT_PLACE = 'Do Not Place';

    private final String outcome;
    private final String note;

    /**
     * Builds the follow-up for one decision.
     * @param outcome Approved, Waitlisted, or Declined
     * @param note the Decision Note, or null
     */
    public PW_IntakeApplicationsFollowUp(String outcome, String note) {
        this.outcome = outcome;
        this.note = note;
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
            PW_Reviewer__c = UserInfo.getUserId(),
            PW_Reviewed_On__c = Datetime.now(),
            PW_Decision_Note__c = note
        );
    }

    /**
     * Activates and enrolls approved people and sends everyone their email.
     * @param decided the applications whose decision was saved
     * @param selector the reads
     */
    public void run(List<PW_Application__c> decided, PW_IntakeApplicationsSelector selector) {
        if (decided.isEmpty()) {
            return;
        }
        Map<Id, String> linkByContact = new Map<Id, String>();
        if (approves()) {
            activate(decided);
            enroll(decided, selector);
            linkByContact = welcomeLinks(decided);
        }
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (PW_Application__c application : decided) {
            sends.add(send(application, linkByContact.get(application.PW_Contact__c)));
        }
        PW_MessagingServices.sends().sendTemplated(sends);
    }

    private static void activate(List<PW_Application__c> decided) {
        Map<Id, Contact> changes = new Map<Id, Contact>();
        for (PW_Application__c application : decided) {
            String status = application.PW_Contact__r?.PW_Volunteer_Status__c;
            if (status != ACTIVE && status != DO_NOT_PLACE) {
                changes.put(
                    application.PW_Contact__c,
                    new Contact(Id = application.PW_Contact__c, PW_Volunteer_Status__c = ACTIVE)
                );
            }
        }
        Database.update(changes.values(), false, AccessLevel.USER_MODE);
    }

    private static void enroll(List<PW_Application__c> decided, PW_IntakeApplicationsSelector selector) {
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
        Map<Id, Id> planByProgram = new Map<Id, Id>();
        for (PW_Screening_Plan__c plan : selector.programPlans(peopleByProgram.keySet())) {
            if (!planByProgram.containsKey(plan.PW_Program__c)) {
                planByProgram.put(plan.PW_Program__c, plan.Id);
            }
        }
        for (Id programId : planByProgram.keySet()) {
            PW_ScreeningServices.pipeline()
                .enrollVolunteers(planByProgram.get(programId), new List<Id>(peopleByProgram.get(programId)));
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
            send.mergeValues.put('link', link);
        }
        return send;
    }
}
