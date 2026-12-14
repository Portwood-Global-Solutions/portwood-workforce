/**
 * Who must sign which waiver: for each person, the Active version of every waiver series a
 * Waiver requirement puts on a role they are booked on, and their best signature of it. Fed by
 * the portal queries above or the staff selector; touches no data itself.
 */
public inherited sharing class PW_WaiverSigningNeeds {
    private final Map<Id, Contact> people = new Map<Id, Contact>();
    private final Map<Id, Set<Id>> rolesOf = new Map<Id, Set<Id>>();
    private final Map<Id, Datetime> nextStartOf = new Map<Id, Datetime>();
    private final Map<Id, Set<String>> seriesOfRole = new Map<Id, Set<String>>();
    private final Map<String, PW_Waiver_Template__c> activeOf = new Map<String, PW_Waiver_Template__c>();
    private final Map<String, PW_Waiver_Acceptance__c> bestOf = new Map<String, PW_Waiver_Acceptance__c>();
    private final List<Contact> checkPeople = new List<Contact>();
    /** The Series Code of the Background Check Form when its setting is blank (A38). */
    public static final String DEFAULT_CHECK_FORM = 'background-check-authorization';
    /** Portwood Settings, which a test may set in memory (custom metadata cannot be inserted). */
    @TestVisible
    private static PW_Settings__mdt settingsInUse;
    private String checkFormSeries;

    /**
     * Starts from bookings, soonest first.
     * @param bookings the bookings, with each person and each shift's role and start
     */
    public PW_WaiverSigningNeeds(List<PW_Assignment__c> bookings) {
        for (PW_Assignment__c booking : bookings) {
            Id personId = booking.PW_Contact__c;
            people.put(personId, personOf(booking));
            if (!rolesOf.containsKey(personId)) {
                rolesOf.put(personId, new Set<Id>());
                nextStartOf.put(personId, booking.PW_Shift__r?.PW_Start__c);
            }
            rolesOf.get(personId).add(booking.PW_Shift__r?.PW_Role__c);
        }
    }

    /**
     * The person on a booking, with their Id, Name, and Birthdate.
     * @param booking the booking, with the person's Name and Birthdate
     * @return the person
     */
    public Contact personOf(PW_Assignment__c booking) {
        return new Contact(
            Id = booking.PW_Contact__c,
            LastName = booking.PW_Contact__r?.Name,
            Birthdate = booking.PW_Contact__r?.Birthdate
        );
    }

    /**
     * The roles people are booked on.
     * @return the role Ids
     */
    public Set<Id> roleIds() {
        Set<Id> roleIds = new Set<Id>();
        for (Set<Id> roles : rolesOf.values()) {
            roleIds.addAll(roles);
        }
        roleIds.remove(null);
        return roleIds;
    }

    /**
     * The people booked.
     * @return the Contact Ids
     */
    public Set<Id> contactIds() {
        return people.keySet().clone();
    }

    /**
     * Adds the Waiver requirements on the roles.
     * @param requirements the role requirements, with each waiver's series
     * @param onlySeries keep only this series, or null for every series
     * @return the series the roles need
     */
    public Set<String> addRequirements(List<PW_Role_Requirement__c> requirements, String onlySeries) {
        Set<String> series = new Set<String>();
        for (PW_Role_Requirement__c requirement : requirements) {
            String code = requirement.PW_Requirement__r?.PW_Waiver_Template__r?.PW_Series__c;
            if (code != null && (onlySeries == null || onlySeries == code)) {
                if (!seriesOfRole.containsKey(requirement.PW_Role__c)) {
                    seriesOfRole.put(requirement.PW_Role__c, new Set<String>());
                }
                seriesOfRole.get(requirement.PW_Role__c).add(code);
                series.add(code);
            }
        }
        return series;
    }

    /**
     * The Series Code of the Background Check Form: the setting, else the default.
     * @return the series
     */
    public static String checkFormSeries() {
        PW_Settings__mdt settings = settingsInUse ?? PW_Settings__mdt.getInstance('Default');
        String configured = settings?.PW_Check_Form_Series__c;
        return String.isBlank(configured) ? DEFAULT_CHECK_FORM : configured.trim();
    }

    /**
     * Adds the Background Checks that wait for their own signed form (A38): each needs the Active
     * version of the Background Check Form series.
     * @param people the people listed, each with their waiting checks
     * @param formSeries the Background Check Form setting's Series Code
     * @return the form's series when any check waits, else an empty set
     */
    public Set<String> addChecks(List<Contact> people, String formSeries) {
        checkFormSeries = formSeries;
        for (Contact person : people) {
            if (person.PW_Background_Checks__r?.isEmpty() == false) {
                checkPeople.add(person);
            }
        }
        return checkPeople.isEmpty() ? new Set<String>() : new Set<String>{ formSeries };
    }

    /**
     * Adds the Active version of each series.
     * @param templates the versions
     */
    public void addTemplates(List<PW_Waiver_Template__c> templates) {
        for (PW_Waiver_Template__c template : templates) {
            activeOf.put(template.PW_Series__c, template);
        }
    }

    /**
     * Adds signatures, newest first; a signature that counts today wins over any other.
     * @param signatures the signatures, with each waiver's series
     */
    public void addSignatures(List<PW_Waiver_Acceptance__c> signatures) {
        for (PW_Waiver_Acceptance__c signature : signatures) {
            String key = signature.PW_Contact__c + '|' + signature.PW_Waiver_Template__r?.PW_Series__c;
            PW_Waiver_Acceptance__c best = bestOf.get(key);
            if (
                best == null || (!PW_WaiverSigningViews.isCurrent(best) && PW_WaiverSigningViews.isCurrent(signature))
            ) {
                bestOf.put(key, signature);
            }
        }
    }

    /**
     * Each person and the Active version of each waiver they need, in booking order.
     * @return one entry per person and waiver
     */
    public List<Need> each() {
        List<Need> needs = new List<Need>();
        for (Id personId : rolesOf.keySet()) {
            Set<String> series = new Set<String>();
            for (Id roleId : rolesOf.get(personId)) {
                series.addAll(seriesOfRole.get(roleId) ?? new Set<String>());
            }
            for (String code : series) {
                PW_Waiver_Template__c template = activeOf.get(code);
                if (template != null) {
                    Need need = new Need(people.get(personId), template, nextStartOf.get(personId));
                    need.signature = bestOf.get(personId + '|' + code);
                    needs.add(need);
                }
            }
        }
        needs.addAll(checkNeeds());
        return needs;
    }

    /**
     * One need per waiting check, for the Active form; none when the form has no Active version.
     * @return the needs
     */
    private List<Need> checkNeeds() {
        List<Need> needs = new List<Need>();
        PW_Waiver_Template__c form = checkFormSeries == null ? null : activeOf.get(checkFormSeries);
        for (Contact listed : form == null ? new List<Contact>() : checkPeople) {
            Contact person = new Contact(Id = listed.Id, LastName = listed.Name, Birthdate = listed.Birthdate);
            for (PW_Background_Check__c check : listed.PW_Background_Checks__r) {
                Need need = new Need(person, form, null);
                need.check = check;
                needs.add(need);
            }
        }
        return needs;
    }

    /** One person and one waiver their roles need, with their best signature of it. */
    public inherited sharing class Need {
        /** The person, with Id, Name (in LastName), and Birthdate. */
        public final Contact person;
        /** The Active version of the waiver. */
        public final PW_Waiver_Template__c template;
        /** Their best signature of the waiver's series, or null. */
        public PW_Waiver_Acceptance__c signature;
        /** The Background Check this form is for (A38), or null for a role's waiver. */
        public PW_Background_Check__c check;
        /** The start of their next booked shift. */
        public final Datetime nextStart;

        /**
         * Builds a need with no signature yet.
         * @param person the person
         * @param template the Active version
         * @param nextStart the next shift start
         */
        public Need(Contact person, PW_Waiver_Template__c template, Datetime nextStart) {
            this.person = person;
            this.template = template;
            this.nextStart = nextStart;
        }

        /**
         * Says whether the person holds a signature that counts today.
         * @return true when signed
         */
        public Boolean isSigned() {
            return signature != null && PW_WaiverSigningViews.isCurrent(signature);
        }
    }
}
