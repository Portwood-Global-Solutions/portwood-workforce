/**
 * Spec data for the HRS-013 separately written tests of HRS-003: programs, past shifts in the org's Default
 * Time Zone, completed bookings and time entries waiting for approval, and portal sessions. Records come
 * from PW_TestDataFactory. Written from the score only, apart from the code.
 */
@IsTest(testFor='ApexClass:PW_HoursApprovalService')
public class PW_HoursApprovalSpecData {
    private static TimeZone zone;

    /**
     * Today in the org's Default Time Zone.
     * @return the date
     */
    public static Date today() {
        if (zone == null) {
            zone = TimeZone.getTimeZone([SELECT TimeZoneSidKey FROM Organization LIMIT 1].TimeZoneSidKey);
        }
        return Date.valueOf(Datetime.now().format('yyyy-MM-dd', zone.getID()));
    }

    /**
     * 9:00 on a day some days ago, in the org's Default Time Zone.
     * @param daysAgo how many days ago
     * @return the moment
     */
    public static Datetime nineAm(Integer daysAgo) {
        Datetime asGmt = Datetime.newInstanceGmt(today().addDays(-daysAgo), Time.newInstance(9, 0, 0, 0));
        return asGmt.addSeconds(-zone.getOffset(asGmt) / 1000);
    }

    /**
     * A coordinator.
     * @return the user
     */
    public static User coordinator() {
        // Staff cannot read Organization, so learn the zone first, as the test runner.
        today();
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    /**
     * A Contact.
     * @param firstName first name
     * @param lastName last name
     * @return the Contact
     */
    public static Contact person(String firstName, String lastName) {
        return PW_TestDataFactory.contact()
            .put('FirstName', firstName)
            .put('LastName', lastName)
            .put('Email', (firstName + '.' + lastName + '@example.org').toLowerCase())
            .insertOne();
    }

    /**
     * A program.
     * @param name the name
     * @param approvalMode Who Approves Hours
     * @return the program
     */
    public static PW_Program__c program(String name, String approvalMode) {
        return PW_TestDataFactoryPrograms.program()
            .put('Name', name)
            .put('PW_Hours_Approval_Mode__c', approvalMode)
            .insertOne();
    }

    /**
     * A shift from 9:00 to 12:00 on a past day, in a program.
     * @param programId the program
     * @param daysAgo how many days ago
     * @param leadContactId the Lead Volunteer, or null
     * @return the shift
     */
    public static PW_Shift__c shift(Id programId, Integer daysAgo, Id leadContactId) {
        PW_Role__c role = PW_TestDataFactoryPrograms.role().put('PW_Program__c', programId).insertOne();
        Datetime starts = nineAm(daysAgo);
        return PW_TestDataFactoryScheduling.shift()
            .withRole(role.Id)
            .withStart(starts)
            .withEnd(starts.addHours(3))
            .withCapacity(250)
            .withStatus('Completed')
            .put('PW_Lead_Contact__c', leadContactId)
            .insertOne();
    }

    /**
     * A Completed booking whose hours wait for approval.
     * @param shift the shift
     * @param contactId the person
     * @param hours the hours
     * @return the Assignment
     */
    public static PW_Assignment__c worked(PW_Shift__c shift, Id contactId, Decimal hours) {
        return PW_TestDataFactoryScheduling.assignment()
            .withShift(shift.Id)
            .withContact(contactId)
            .withStatus('Completed')
            .put('PW_Check_In_Time__c', shift.PW_Start__c)
            .put('PW_Check_Out_Time__c', shift.PW_Start__c.addMinutes((Integer) (hours * 60)))
            .put('PW_Hours__c', hours)
            .put('PW_Hours_Status__c', 'Pending')
            .insertOne();
    }

    /**
     * A logged Time Entry from yesterday, ready to insert.
     * @param contactId the person
     * @param hours the hours
     * @param status the Status
     * @return the builder
     */
    public static PW_TestDataFactoryScheduling.TimeEntryBuilder entry(Id contactId, Decimal hours, String status) {
        return PW_TestDataFactoryScheduling.timeEntry()
            .withContact(contactId)
            .withDate(today().addDays(-1))
            .withHours(hours)
            .put('PW_Status__c', status);
    }

    /**
     * A logged Time Entry from yesterday, with no program.
     * @param contactId the person
     * @param hours the hours
     * @param status the Status
     * @return the Time Entry
     */
    public static PW_Time_Entry__c logged(Id contactId, Decimal hours, String status) {
        return entry(contactId, hours, status).insertOne();
    }

    /**
     * Pending Time Entries from yesterday, one each for new people.
     * @param count how many
     * @return the Time Entries
     */
    public static List<PW_Time_Entry__c> pendingEntries(Integer count) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : PW_TestDataFactory.createContacts(count)) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Time_Entry__c.PW_Contact__c => person.Id,
                    PW_Time_Entry__c.PW_Date__c => today().addDays(-1),
                    PW_Time_Entry__c.PW_Hours__c => 2,
                    PW_Time_Entry__c.PW_Status__c => 'Pending'
                }
            );
        }
        return PW_TestDataFactoryScheduling.timeEntry().insertRows(rows);
    }

    /**
     * A decision.
     * @param recordIds the lines
     * @param outcome Approved or Rejected
     * @param note Why Not Approved, or null
     * @return the decision
     */
    public static PW_HoursDecisionDto decision(List<Id> recordIds, String outcome, String note) {
        PW_HoursDecisionDto decision = new PW_HoursDecisionDto();
        decision.recordIds = recordIds;
        decision.outcome = outcome;
        decision.note = note;
        return decision;
    }

    /**
     * A well-formed 43-character session value, different for each seed.
     * @param seed a short word
     * @return the value
     */
    public static String sessionValue(String seed) {
        return (seed + 'x'.repeat(43)).left(43);
    }

    /**
     * A portal session for a person.
     * @param contactId the person
     * @param value the session value
     * @param mode Magic Link, Kiosk, or Lead
     * @return the session
     */
    public static PW_Portal_Session__c session(Id contactId, String value, String mode) {
        return PW_TestDataFactory.createPortalSessions(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{
                    PW_Portal_Session__c.PW_Contact__c => contactId,
                    PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(value),
                    PW_Portal_Session__c.PW_Mode__c => mode
                }
            }
        )[0];
    }

    /**
     * The Hours Status of a booking as saved.
     * @param assignmentId the booking
     * @return the Assignment
     */
    public static PW_Assignment__c reread(Id assignmentId) {
        return [
            SELECT
                PW_Hours__c,
                PW_Hours_Status__c,
                PW_Hours_Approved_By__c,
                PW_Hours_Approved_On__c,
                PW_Hours_Rejection_Reason__c
            FROM PW_Assignment__c
            WHERE Id = :assignmentId
        ];
    }

    /**
     * Records which people were sent for an awards check, in place of Recognition.evaluateAwards, which
     * another card builds.
     */
    public class AwardsDouble implements PW_IRecognitionAwardsService {
        /** The people sent for a check, in order. */
        public List<Id> checked = new List<Id>();

        /**
         * Records the people and awards nothing.
         * @param contactIds the people
         * @return no awards
         */
        public List<PW_AwardResultDto> evaluateAwards(List<Id> contactIds) {
            checked.addAll(contactIds);
            return new List<PW_AwardResultDto>();
        }

        /**
         * Not used by hours approval.
         * @param draft unused
         * @return nothing
         */
        public PW_MilestoneViewDto saveMilestone(PW_MilestoneDraftDto draft) {
            throw PW_ContractSupport.notImplemented('Recognition.saveMilestone');
        }

        /**
         * Not used by hours approval.
         * @return nothing
         */
        public List<PW_MilestoneViewDto> listMilestones() {
            throw PW_ContractSupport.notImplemented('Recognition.listMilestones');
        }

        /**
         * Not used by hours approval.
         * @param badgeId unused
         * @param contactIds unused
         * @return nothing
         */
        public List<PW_RecordResultDto> awardBadge(Id badgeId, List<Id> contactIds) {
            throw PW_ContractSupport.notImplemented('Recognition.awardBadge');
        }

        /**
         * Not used by hours approval.
         * @param volunteerMilestoneIds unused
         * @return nothing
         */
        public List<PW_FileLinkDto> issueCertificates(List<Id> volunteerMilestoneIds) {
            throw PW_ContractSupport.notImplemented('Recognition.issueCertificates');
        }
    }

    /**
     * Swaps in the awards double.
     * @return the double
     */
    public static AwardsDouble recordAwards() {
        AwardsDouble awards = new AwardsDouble();
        PW_ServiceRegistry.setOverride('PW_RecognitionAwardsService', awards);
        return awards;
    }
}
