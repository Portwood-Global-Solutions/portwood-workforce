/**
 * The rules of the public team day form: what a good form looks like, the rate limits per email and
 * per internet address (settings Team Day Requests per Day and Public Forms per Hour), and the two
 * emails a request sends. `PW_GroupsTeamDaysService.requestTeamDay` uses it before and after it saves.
 */
public inherited sharing class PW_GroupsTeamDaysForm {
    /** The Console route of the Team days screen, linked from the staff email. */
    public static final String TEAM_DAYS_PATH = '/app/c__PW_Console#/team-days';
    /** The most people a team day may bring or reserve. */
    public static final Integer MAX_PEOPLE = 500;

    private static final String SETTINGS_RECORD = 'Default';
    private static final Integer MAX_TEXT = 120;
    private static final Integer MAX_EMAIL = 80;
    private static final Integer MAX_INTERESTS = 2000;
    private static final Integer MAX_DAYS_OUT = 365;
    private static final Integer DAY_SECONDS = 86400;
    private static final Integer HOUR_SECONDS = 3600;
    private static final Integer DEFAULT_REQUESTS_PER_DAY = 3;
    private static final Integer DEFAULT_FORMS_PER_HOUR = 30;
    private static final Pattern EMAIL = Pattern.compile('^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$');

    /** Overrides the settings in tests. */
    @TestVisible
    private static PW_Settings__mdt settingsOverride;

    /**
     * Checks the form and gives back its email, trimmed and lowercase.
     * @param request the form
     * @return the email
     * @throws PW_Exception PW_Error_Validation for anything missing, too long, or out of range
     */
    public static String check(PW_TeamDayRequestInputDto request) {
        require(request != null, 'Missing form');
        require(isText(request.companyName, MAX_TEXT), 'Company name');
        require(isText(request.contactName, MAX_TEXT), 'Contact name');
        require(isText(request.contactEmail, MAX_EMAIL), 'Email');
        String address = request.contactEmail.trim().toLowerCase();
        require(EMAIL.matcher(address).matches(), 'Email');
        require(isCount(request.headcount), 'Headcount');
        Date today = Date.today();
        require(request.earliestDate != null && request.earliestDate > today, 'Earliest date');
        require(request.latestDate != null && request.latestDate >= request.earliestDate, 'Latest date');
        require(request.latestDate <= today.addDays(MAX_DAYS_OUT), 'Latest date');
        require(request.interests == null || request.interests.length() <= MAX_INTERESTS, 'Interests');
        return address;
    }

    /**
     * Counts one request against the limits for its email and for the address it came from.
     * @param requester the form's email, trimmed and lowercase
     * @throws PW_Exception.RateLimitedException past either limit
     */
    public static void count(String requester) {
        PW_Settings__mdt settings = settings();
        List<PW_RateLimiter.Rule> rules = new List<PW_RateLimiter.Rule>{
            new PW_RateLimiter.Rule(
                'grp:teamday:email:' + requester,
                positiveOr(settings?.PW_Team_Day_Requests_Per_Day__c, DEFAULT_REQUESTS_PER_DAY),
                DAY_SECONDS
            ),
            new PW_RateLimiter.Rule(
                'grp:teamday:ip:' + PW_SourceNetwork.subject(null),
                positiveOr(settings?.PW_Forms_Per_Hour__c, DEFAULT_FORMS_PER_HOUR),
                HOUR_SECONDS
            )
        };
        if (PW_RateLimiter.tryAcquire(rules).values().contains(false)) {
            throw PW_Exception.rateLimited('Too many team day requests from this email or address');
        }
    }

    /**
     * The thank-you email to the requester and, when the org has a Help Email, the note to staff.
     * @param saved the saved request
     * @return the sends for Messaging.sendTemplated
     */
    public static List<PW_TemplatedSendDto> emails(PW_Team_Day_Request__c saved) {
        Map<String, String> values = new Map<String, String>{
            'companyName' => saved.PW_Company_Name__c,
            'headcount' => String.valueOf(saved.PW_Headcount__c),
            'earliestDate' => saved.PW_Earliest_Date__c.format(),
            'latestDate' => saved.PW_Latest_Date__c.format()
        };
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>{
            send(saved.PW_Requester_Email__c, 'PW_Team_Day_Received', values)
        };
        String helpEmail = settings()?.PW_Support_Email__c;
        if (String.isNotBlank(helpEmail)) {
            Map<String, String> staffValues = values.clone();
            staffValues.put('teamDaysLink', URL.getOrgDomainUrl().toExternalForm() + TEAM_DAYS_PATH);
            sends.add(send(helpEmail, 'PW_Team_Day_New', staffValues));
        }
        for (PW_TemplatedSendDto each : sends) {
            each.relatedRecordId = saved.Id;
        }
        return sends;
    }

    /**
     * Whether a number of people is from 1 to 500.
     * @param people the number
     * @return true when it is
     */
    public static Boolean isCount(Integer people) {
        return people != null && people >= 1 && people <= MAX_PEOPLE;
    }

    /**
     * Whether a text is filled in and, trimmed, no longer than a limit.
     * @param value the text
     * @param maxLength the limit
     * @return true when it is
     */
    public static Boolean isText(String value, Integer maxLength) {
        return String.isNotBlank(value) && value.trim().length() <= maxLength;
    }

    // Throws PW_Error_Validation unless a check passed; the detail is for the log only.
    private static void require(Boolean valid, String detail) {
        if (!valid) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
        }
    }

    private static PW_TemplatedSendDto send(String address, String templateKey, Map<String, String> values) {
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.emailAddress = address;
        send.templateKey = templateKey;
        send.mergeValues = values;
        return send;
    }

    private static Integer positiveOr(Decimal configured, Integer fallback) {
        return configured == null || configured < 1 ? fallback : configured.intValue();
    }

    private static PW_Settings__mdt settings() {
        return settingsOverride != null ? settingsOverride : PW_Settings__mdt.getInstance(SETTINGS_RECORD);
    }
}
