/**
 * Shared setup for the Safety part's tests (card INC-001): staff users, a shift happening now, a
 * complete report, incidents, and a Messaging double that records each templated send. Every
 * record comes from the PW_TestDataFactory family.
 */
@IsTest(testFor='ApexClass:PW_IncidentsSafetyService')
public class PW_IncidentsSafetyTestSupport {
    /** The coordinator permission set group. */
    public static final String COORDINATOR = 'PW_Coordinator';
    /** The safety officer permission set group. */
    public static final String SAFETY_OFFICER = 'PW_Safety_Officer';
    /** The sends of the current test. */
    public static Sends sends = new Sends();

    /**
     * The Safety service, with Messaging swapped for the double.
     * @return the service
     */
    public static PW_IIncidentsSafetyService service() {
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', sends);
        return PW_IncidentsServices.safety();
    }

    /**
     * A staff user with one permission set group, or none.
     * @param accessName the group, or null for no Portwood access
     * @return the saved user
     */
    public static User staff(String accessName) {
        List<String> access = accessName == null ? new List<String>() : new List<String>{ accessName };
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', access);
    }

    /**
     * The user running the test.
     * @return the user
     */
    public static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    /**
     * A shift that started 2 hours ago and ends in 1 hour, owned through its program by the
     * running user.
     * @return the saved shift
     */
    public static PW_Shift__c shift() {
        return PW_TestDataFactoryScheduling.shift()
            .withStart(Datetime.now().addHours(-2))
            .withEnd(Datetime.now().addHours(1))
            .insertOne();
    }

    /**
     * A complete report of an injury 30 minutes ago.
     * @param shiftId the shift, or null
     * @return the report
     */
    public static PW_IncidentDraftDto draft(Id shiftId) {
        PW_IncidentDraftDto dto = new PW_IncidentDraftDto();
        dto.shiftId = shiftId;
        dto.occurredAt = Datetime.now().addMinutes(-30);
        dto.kind = 'Injury';
        dto.severity = 'High';
        dto.anyoneHurt = 'Yes';
        dto.description = 'A volunteer cut a hand on a box cutter.';
        dto.whatWasDone = 'Cleaned the cut and put on a bandage.';
        return dto;
    }

    /**
     * Incidents with these statuses.
     * @param statuses one status per incident
     * @return the saved incidents
     */
    public static List<PW_Incident__c> incidents(List<String> statuses) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (String status : statuses) {
            rows.add(new Map<SObjectField, Object>{ PW_Incident__c.PW_Status__c => status });
        }
        return PW_TestDataFactoryOperations.incident().insertRows(rows);
    }

    /**
     * Every incident as saved, read in system mode.
     * @return the incidents
     */
    public static List<PW_Incident__c> saved() {
        return [
            SELECT
                PW_Incident_Type__c,
                PW_Severity__c,
                PW_Status__c,
                PW_Anyone_Hurt__c,
                PW_Shift__c,
                PW_Event__c,
                PW_Location__c,
                PW_Reported_By__c,
                PW_Contact__c,
                PW_Description__c,
                PW_Action_Taken__c,
                PW_Follow_Up_On__c,
                PW_Follow_Up_Notes__c,
                PW_Outcome__c
            FROM PW_Incident__c
            WITH SYSTEM_MODE
            LIMIT 500
        ];
    }

    /**
     * A follow-up with a status and a note.
     * @param incidentId the incident
     * @param status the new status
     * @param note the note, or null
     * @return the follow-up
     */
    public static PW_IncidentUpdateDto followUp(Id incidentId, String status, String note) {
        PW_IncidentUpdateDto dto = new PW_IncidentUpdateDto();
        dto.incidentId = incidentId;
        dto.status = status;
        dto.followUpNote = note;
        return dto;
    }

    /**
     * The label key of a refusal, or the message of an unexpected error.
     * @param error the error
     * @return the key
     */
    public static String labelKeyOf(Exception error) {
        return error instanceof PW_Exception ? ((PW_Exception) error).getLabelKey() : error.getMessage();
    }

    /**
     * Removes the org's own safety officers for this test, so only the test's users get alerts.
     */
    public static void removeRealSafetyOfficers() {
        System.runAs(admin()) {
            delete [
                SELECT Id
                FROM PermissionSetAssignment
                WHERE PermissionSetGroup.DeveloperName = :SAFETY_OFFICER
                WITH SYSTEM_MODE
            ];
        }
    }

    /** Records each templated send and answers success. */
    public class Sends implements PW_IMessagingSendsService {
        /** Every send so far. */
        public final List<PW_TemplatedSendDto> all = new List<PW_TemplatedSendDto>();

        /**
         * Records the sends.
         * @param batch the sends, at most 200
         * @return a success for each
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> batch) {
            Assert.isTrue(batch.size() <= 200, 'At most 200 sends a call');
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : batch) {
                all.add(send);
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.success = true;
                results.add(result);
            }
            return results;
        }

        /**
         * Not used by the Safety part.
         * @param asOf ignored
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }

        /**
         * The sends to one staff user.
         * @param userId the user
         * @return the sends
         */
        public List<PW_TemplatedSendDto> toUser(Id userId) {
            List<PW_TemplatedSendDto> found = new List<PW_TemplatedSendDto>();
            for (PW_TemplatedSendDto send : all) {
                if (send.userId == userId) {
                    found.add(send);
                }
            }
            return found;
        }

        /**
         * The sends to one email address.
         * @param address the address
         * @return the sends
         */
        public List<PW_TemplatedSendDto> toAddress(String address) {
            List<PW_TemplatedSendDto> found = new List<PW_TemplatedSendDto>();
            for (PW_TemplatedSendDto send : all) {
                if (send.emailAddress == address) {
                    found.add(send);
                }
            }
            return found;
        }
    }
}
