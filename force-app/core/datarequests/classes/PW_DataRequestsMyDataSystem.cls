/**
 * The portal download of everything Portwood holds about the signed-in volunteer
 * (DataRequests.downloadMyData): their Contact details, Applications with their answers,
 * Assignments, Time Entries, Registrations, Waiver Signatures, Messages, and Data Requests, as one
 * JSON document built in memory and returned in the answer. No file is stored and there is no
 * link to share. An open Copy of My Data request is marked Completed.
 *
 * Why without sharing and system mode: the portal calls it as the site guest user, who has no
 * object or field access by design. PW_GuestDataRequestsResource resolves the session and
 * PW_DataRequestsRequestsService checks its self scope before calling here with only that
 * session's Contact. Every query is filtered to that Contact and names its fields one by one: an
 * allow-list that leaves out every digest, session field, and staff-only field (for example Staff
 * Rating, staff notes, reviewers, approvers, and payment references). Record Ids are left out of
 * the document. Portal Sessions are never read.
 *
 * The download is limited per person and address: Public Forms per Hour (One Address) tries an
 * hour, counted by PW_RateLimiter under the key myData:{Contact Id}:{network}.
 */
public without sharing class PW_DataRequestsMyDataSystem {
    /** The rate limit key's prefix; the Contact Id and the network follow it. */
    public static final String LIMIT_PREFIX = 'myData:';
    /** The answer's type. */
    public static final String MIME_TYPE = 'application/json';
    private static final Integer HOUR_SECONDS = 3600;
    private static final Integer DEFAULT_PER_HOUR = 30;
    private static final Integer MAX_ROWS = 2000;
    // Messages can be long, so the newest ones are kept within the heap the answer may use.
    private static final Integer MAX_MESSAGES = 500;
    private static final String COPY = 'Copy of My Data';
    private static final String COMPLETED = 'Completed';

    private final Id contactId;
    private final Map<String, Object> document = new Map<String, Object>();
    private final List<PW_Data_Request__c> finished = new List<PW_Data_Request__c>();

    private PW_DataRequestsMyDataSystem(Id contactId) {
        this.contactId = contactId;
    }

    /**
     * Builds the signed-in person's data file, after counting the try against the limit.
     * @param contactId the signed-in person, from the resolved identity
     * @return the file: a JSON document, its name, and its type
     */
    public static PW_MyDataFileDto fileFor(Id contactId) {
        PW_RateLimiter.check(
            LIMIT_PREFIX + contactId + ':' + PW_SourceNetwork.subject(null),
            triesPerHour(),
            HOUR_SECONDS
        );
        PW_DataRequestsMyDataSystem build = new PW_DataRequestsMyDataSystem(contactId);
        build.readPerson();
        build.readApplications();
        build.readShiftsAndHours();
        build.readEventsAndWaivers();
        build.readMessagesAndRequests();
        PW_MyDataFileDto file = new PW_MyDataFileDto();
        file.fileName = 'my-data-' + String.valueOf(Date.today()) + '.json';
        file.mimeType = MIME_TYPE;
        file.content = JSON.serialize(build.document);
        if (!build.finished.isEmpty()) {
            Database.update(build.finished, AccessLevel.SYSTEM_MODE);
        }
        return file;
    }

    private static Integer triesPerHour() {
        Decimal configured = PW_Settings__mdt.getInstance('Default')?.PW_Forms_Per_Hour__c;
        return configured == null || configured <= 0 ? DEFAULT_PER_HOUR : configured.intValue();
    }

    private void readPerson() {
        List<Contact> people = [
            SELECT
                FirstName,
                LastName,
                Email,
                Phone,
                MobilePhone,
                Birthdate,
                MailingStreet,
                MailingCity,
                MailingState,
                MailingPostalCode,
                MailingCountry,
                PW_Volunteer_Status__c,
                PW_Volunteer_Since__c,
                PW_First_Service_Date__c,
                PW_Last_Shift_Date__c,
                PW_Lifetime_Hours__c,
                PW_Hours_This_Year__c,
                PW_Shifts_Completed__c,
                PW_Is_Lead__c,
                PW_Manages_Household__c,
                PW_Guardian__r.Name,
                PW_Chapter__r.Name,
                PW_Emergency_Contact_Name__c,
                PW_Emergency_Contact_Phone__c,
                PW_Emergency_Contact_Relation__c,
                PW_Email_Opt_In__c,
                PW_Reminders_Enabled__c,
                PW_Preferred_Channel__c,
                PW_Quiet_Start_Hour__c,
                PW_Quiet_End_Hour__c,
                PW_Reminder_Lead_Hours__c,
                PW_Max_Distance_Km__c,
                PW_Preferred_Language__c,
                PW_Leaderboard_Opt_In__c,
                PW_Age_Range__c,
                PW_Gender__c,
                PW_Race_Ethnicity__c,
                PW_Veteran_Status__c,
                PW_Disability_Status__c
            FROM Contact
            WHERE Id = :contactId
            WITH SYSTEM_MODE
        ];
        if (people.isEmpty()) {
            throw PW_Exception.notAuthorized('The signed-in person is gone');
        }
        document.put('exportedAt', Datetime.now());
        document.put('contact', row(people[0]));
    }

    private void readApplications() {
        List<Map<String, Object>> applications = new List<Map<String, Object>>();
        for (PW_Application__c application : [
            SELECT
                PW_Status__c,
                PW_Submitted_On__c,
                PW_Source__c,
                PW_Program__r.Name,
                PW_Intake_Form__r.Name,
                (SELECT PW_Question_Text__c, PW_Answer_Text__c FROM PW_Answers__r ORDER BY CreatedDate, Id)
            FROM PW_Application__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC
            LIMIT :MAX_ROWS
        ]) {
            Map<String, Object> values = row(application);
            values.put('answers', rows(application.PW_Answers__r));
            applications.add(values);
        }
        document.put('applications', applications);
    }

    private void readShiftsAndHours() {
        document.put(
            'assignments',
            rows(
                [
                    SELECT
                        PW_Shift__r.Name,
                        PW_Shift__r.PW_Start__c,
                        PW_Shift__r.PW_End__c,
                        PW_Worker_Type__c,
                        PW_Status__c,
                        PW_Source__c,
                        PW_Check_In_Time__c,
                        PW_Check_Out_Time__c,
                        PW_Left_Early__c,
                        PW_Hours__c,
                        PW_Hours_Status__c,
                        PW_Hours_Rejection_Reason__c,
                        PW_Cancelled_On__c,
                        PW_Cancel_Reason__c
                    FROM PW_Assignment__c
                    WHERE PW_Contact__c = :contactId
                    WITH SYSTEM_MODE
                    ORDER BY CreatedDate DESC
                    LIMIT :MAX_ROWS
                ]
            )
        );
        document.put(
            'timeEntries',
            rows(
                [
                    SELECT
                        PW_Date__c,
                        PW_Hours__c,
                        PW_Program__r.Name,
                        PW_Worker_Type__c,
                        PW_Description__c,
                        PW_Is_Remote__c,
                        PW_Status__c,
                        PW_Rejection_Reason__c
                    FROM PW_Time_Entry__c
                    WHERE PW_Contact__c = :contactId
                    WITH SYSTEM_MODE
                    ORDER BY PW_Date__c DESC
                    LIMIT :MAX_ROWS
                ]
            )
        );
    }

    private void readEventsAndWaivers() {
        document.put(
            'registrations',
            rows(
                [
                    SELECT
                        PW_Event__r.Name,
                        PW_Event__r.PW_Start__c,
                        PW_Ticket_Type__r.Name,
                        PW_Status__c,
                        PW_Party_Size__c,
                        PW_Registered_On__c,
                        PW_Source__c,
                        PW_Amount_Due__c,
                        PW_Payment_Status__c
                    FROM PW_Registration__c
                    WHERE PW_Registrant__c = :contactId
                    WITH SYSTEM_MODE
                    ORDER BY CreatedDate DESC
                    LIMIT :MAX_ROWS
                ]
            )
        );
        document.put(
            'waiverSignatures',
            rows(
                [
                    SELECT
                        PW_Waiver_Template__r.Name,
                        PW_Template_Version__c,
                        PW_Status__c,
                        PW_Accepted_By__c,
                        PW_Guardian__r.Name,
                        PW_Accepted_On__c,
                        PW_Expires_On__c,
                        PW_Electronic_Consent__c,
                        PW_Typed_Name__c,
                        PW_IP_Address__c,
                        PW_User_Agent__c,
                        PW_Channel__c
                    FROM PW_Waiver_Acceptance__c
                    WHERE PW_Contact__c = :contactId
                    WITH SYSTEM_MODE
                    ORDER BY PW_Accepted_On__c DESC
                    LIMIT :MAX_ROWS
                ]
            )
        );
    }

    private void readMessagesAndRequests() {
        document.put(
            'messages',
            rows(
                [
                    SELECT
                        PW_Direction__c,
                        PW_Channel__c,
                        PW_Status__c,
                        PW_Subject__c,
                        PW_Body__c,
                        PW_Email_Address__c,
                        PW_Sent_At__c,
                        PW_Read_At__c
                    FROM PW_Message__c
                    WHERE PW_Contact__c = :contactId
                    WITH SYSTEM_MODE
                    ORDER BY CreatedDate DESC
                    LIMIT :MAX_MESSAGES
                ]
            )
        );
        List<PW_Data_Request__c> requests = [
            SELECT
                Id,
                PW_Request_Type__c,
                PW_Status__c,
                PW_Requester_Email__c,
                PW_Received_On__c,
                PW_Due_On__c,
                PW_Completed_On__c
            FROM PW_Data_Request__c
            WHERE PW_Contact__c = :contactId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate DESC
            LIMIT :MAX_ROWS
        ];
        for (PW_Data_Request__c request : requests) {
            if (request.PW_Request_Type__c == COPY && isOpen(request.PW_Status__c)) {
                request.PW_Status__c = COMPLETED;
                request.PW_Completed_On__c = Date.today();
                finished.add(
                    new PW_Data_Request__c(Id = request.Id, PW_Status__c = COMPLETED, PW_Completed_On__c = Date.today())
                );
            }
        }
        document.put('dataRequests', rows(requests));
    }

    private static Boolean isOpen(String status) {
        return !PW_DataRequestsRequestsService.CLOSED_STATUSES.contains(status);
    }

    private static List<Map<String, Object>> rows(List<SObject> records) {
        List<Map<String, Object>> values = new List<Map<String, Object>>();
        for (SObject record : records) {
            values.add(row(record));
        }
        return values;
    }

    // The record's queried fields by API name, with a related record's fields nested under its
    // relationship name. Ids are left out; child lists are added by the caller. A child list
    // also passes "instanceof SObject", so lists are checked first.
    private static Map<String, Object> row(SObject record) {
        Map<String, Object> values = new Map<String, Object>();
        Map<String, Object> populated = record.getPopulatedFieldsAsMap();
        for (String field : populated.keySet()) {
            Object value = populated.get(field);
            if (value instanceof List<Object> || value instanceof Id) {
                continue;
            }
            if (value instanceof SObject) {
                values.put(field, row((SObject) value));
            } else {
                values.put(field, value);
            }
        }
        return values;
    }
}
