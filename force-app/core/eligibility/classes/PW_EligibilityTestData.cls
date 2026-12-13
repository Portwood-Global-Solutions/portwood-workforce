/**
 * Records and helpers the eligibility tests share. Every record comes from the PW_TestDataFactory
 * builders; this class saves nothing itself.
 */
@IsTest(testFor='ApexClass:PW_EligibilityChecksService')
public class PW_EligibilityTestData {
    /**
     * Who owns the people made from here on. Contacts without an Account are private to their
     * owner, so a test that runs as a staff user sets it to that user. Null keeps the running user.
     */
    public static Id peopleOwnerId;

    /** An expiry date that is still ahead for every shift the tests use. */
    public static final Date NEXT_YEAR = Date.today().addYears(1);

    /**
     * The running test user.
     * @return the user
     */
    public static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    /**
     * A staff user with the PW_Coordinator permission set group.
     * @return the user
     */
    public static User coordinator() {
        return PW_TestDataFactory.createUser('Standard User', new List<String>{ 'PW_Coordinator' });
    }

    /**
     * Tomorrow at an hour, in the running user's time zone.
     * @param hour the hour, 0 to 23
     * @return the time
     */
    public static Datetime tomorrowAt(Integer hour) {
        return Datetime.newInstance(Date.today().addDays(1), Time.newInstance(hour, 0, 0, 0));
    }

    /**
     * An active, blocking Eligibility Check record for every worker type, in memory.
     * @param name the record's name
     * @param className the check class
     * @param order where it runs
     * @return the record
     */
    public static PW_Eligibility_Check__mdt check(String name, String className, Integer order) {
        return new PW_Eligibility_Check__mdt(
            DeveloperName = name,
            PW_Check_Class__c = className,
            PW_Order__c = order,
            PW_Applies_To__c = 'All',
            PW_Blocking__c = true,
            PW_Active__c = true
        );
    }

    /**
     * The shipped checks, out of order, so tests do not depend on the org's own records and prove
     * the service sorts them.
     * @return the records
     */
    public static List<PW_Eligibility_Check__mdt> builtInChecks() {
        PW_Eligibility_Check__mdt status = check('PW_Volunteer_Status', 'PW_StatusEligibilityCheck', 5);
        status.PW_Applies_To__c = 'Volunteer';
        return new List<PW_Eligibility_Check__mdt>{
            check('PW_Schedule_Overlap', 'PW_OverlapEligibilityCheck', 60),
            check('PW_Minimum_Age', 'PW_AgeEligibilityCheck', 10),
            check('PW_Waivers', 'PW_WaiverEligibilityCheck', 20),
            check('PW_Qualifications', 'PW_QualificationEligibilityCheck', 30),
            check('PW_Background_Checks', 'PW_BackgroundEligibilityCheck', 40),
            check('PW_Skills', 'PW_SkillEligibilityCheck', 50),
            status
        };
    }

    /**
     * A volunteer role.
     * @param minimumAge its Minimum Age, or null
     * @return the role
     */
    public static PW_Role__c role(Decimal minimumAge) {
        return (PW_Role__c) PW_TestDataFactoryPrograms.role()
            .put('PW_Minimum_Age__c', minimumAge)
            .put('PW_Worker_Type__c', 'Volunteer')
            .insertOne();
    }

    /**
     * An active, blocking requirement on a role (a Waiver unless the values say otherwise).
     * @param roleId the role
     * @param values requirement fields by API name
     * @return the requirement
     */
    public static PW_Requirement__c requireOn(Id roleId, Map<String, Object> values) {
        PW_TestDataFactoryCompliance.RequirementBuilder builder = PW_TestDataFactoryCompliance.requirement()
            .put('PW_Blocking__c', true)
            .put('PW_Active__c', true);
        for (String field : values.keySet()) {
            builder.put(field, values.get(field));
        }
        PW_Requirement__c requirement = builder.insertOne();
        PW_TestDataFactoryCompliance.roleRequirement().withRole(roleId).withRequirement(requirement.Id).insertOne();
        return requirement;
    }

    /**
     * An active waiver template an adult or a minor may sign alone.
     * @return the template
     */
    public static PW_Waiver_Template__c waiverTemplate() {
        return PW_TestDataFactoryCompliance.waiverTemplate().put('PW_Status__c', 'Active').insertOne();
    }

    /**
     * An active waiver template a guardian must sign for minors.
     * @return the template
     */
    public static PW_Waiver_Template__c guardianWaiverTemplate() {
        return PW_TestDataFactoryCompliance.waiverTemplate()
            .put('PW_Status__c', 'Active')
            .put('PW_Requires_Guardian__c', true)
            .insertOne();
    }

    /**
     * An open three-hour shift tomorrow.
     * @param roleId the role
     * @param startHour the hour it starts
     * @param capacity People Needed
     * @return the shift
     */
    public static PW_Shift__c shiftTomorrow(Id roleId, Integer startHour, Integer capacity) {
        return PW_TestDataFactoryScheduling.shift()
            .withRole(roleId)
            .withStart(tomorrowAt(startHour))
            .withEnd(tomorrowAt(startHour + 3))
            .withCapacity(capacity)
            .insertOne();
    }

    /**
     * An Active volunteer of an age.
     * @param age the age in years
     * @return the person
     */
    public static Contact person(Integer age) {
        return PW_TestDataFactory.contact()
            .withAge(age)
            .withVolunteerStatus('Active')
            .put('OwnerId', peopleOwnerId ?? UserInfo.getUserId())
            .insertOne();
    }

    /**
     * A Valid waiver signature that lasts past every test shift.
     * @param contactId the signer
     * @param templateId the waiver
     * @param signedBy Self or Guardian
     */
    public static void signWaiver(Id contactId, Id templateId, String signedBy) {
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .withContact(contactId)
            .withWaiverTemplate(templateId)
            .withStatus('Valid')
            .withExpiresOn(NEXT_YEAR)
            .put('PW_Accepted_By__c', signedBy)
            .insertOne();
    }

    /**
     * A waiver signature that expired yesterday.
     * @param contactId the signer
     * @param templateId the waiver
     */
    public static void expiredWaiver(Id contactId, Id templateId) {
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .withContact(contactId)
            .withWaiverTemplate(templateId)
            .withStatus('Expired')
            .withExpiresOn(Date.today().addDays(-1))
            .insertOne();
    }

    /**
     * A Valid training credential that lasts past every test shift, unless the values say otherwise.
     * @param contactId the holder
     * @param values credential fields by API name
     */
    public static void giveCredential(Id contactId, Map<String, Object> values) {
        PW_TestDataFactoryCompliance.QualificationBuilder builder = PW_TestDataFactoryCompliance.qualification()
            .withContact(contactId)
            .withStatus('Valid')
            .withExpiresOn(NEXT_YEAR);
        for (String field : values.keySet()) {
            builder.put(field, values.get(field));
        }
        builder.insertOne();
    }

    /**
     * The reason codes of a result, in order.
     * @param result the result
     * @return the codes
     */
    public static List<String> codes(PW_EligibilityResultDto result) {
        List<String> found = new List<String>();
        for (PW_EligibilityReasonDto reason : result.reasons) {
            found.add(reason.code);
        }
        return found;
    }

    /**
     * Results keyed by person and shift (or role).
     * @param results the results
     * @return each result under "contactId|shiftId" or "contactId|roleId"
     */
    public static Map<String, PW_EligibilityResultDto> byPair(List<PW_EligibilityResultDto> results) {
        Map<String, PW_EligibilityResultDto> found = new Map<String, PW_EligibilityResultDto>();
        for (PW_EligibilityResultDto result : results) {
            found.put(result.contactId + '|' + (result.shiftId ?? result.roleId), result);
        }
        return found;
    }

    /**
     * Roles that each need one waiver and one course, their shifts, and 200 Active people: the
     * first 100 signed the waiver, and all 200 hold the course.
     */
    public class BulkSetup {
        /** The roles. */
        public final List<Id> roles = new List<Id>();
        /** The shifts, in no particular order. */
        public final List<Id> shifts = new List<Id>();
        /** The people, the 100 who signed first. */
        public final List<Id> people = new List<Id>();

        /**
         * Makes the records.
         * @param roleCount how many roles
         * @param shiftsPerRole how many shifts each role has
         */
        public BulkSetup(Integer roleCount, Integer shiftsPerRole) {
            PW_Waiver_Template__c waiver = waiverTemplate();
            PW_Course__c course = PW_TestDataFactoryTraining.course().insertOne();
            List<PW_Requirement__c> needs = new List<PW_Requirement__c>{
                requirement('Waiver', PW_Requirement__c.PW_Waiver_Template__c, waiver.Id),
                requirement('Training', PW_Requirement__c.PW_Course__c, course.Id)
            };
            List<Map<SObjectField, Object>> links = new List<Map<SObjectField, Object>>();
            List<Map<SObjectField, Object>> shiftRows = new List<Map<SObjectField, Object>>();
            for (PW_Role__c role : insertRoles(roleCount)) {
                roles.add(role.Id);
                for (PW_Requirement__c need : needs) {
                    links.add(
                        new Map<SObjectField, Object>{
                            PW_Role_Requirement__c.PW_Role__c => role.Id,
                            PW_Role_Requirement__c.PW_Requirement__c => need.Id
                        }
                    );
                }
                shiftRows.addAll(shiftRows(role.Id, shiftsPerRole));
            }
            PW_TestDataFactoryCompliance.roleRequirement().insertRows(links);
            if (!shiftRows.isEmpty()) {
                shifts.addAll(
                    new Map<Id, PW_Shift__c>(PW_TestDataFactoryScheduling.shift().insertRows(shiftRows)).keySet()
                );
            }
            addPeople(waiver.Id, course.Id);
        }

        private List<PW_Role__c> insertRoles(Integer count) {
            List<Map<SObjectField, Object>> roleRows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < count; index++) {
                roleRows.add(new Map<SObjectField, Object>{ PW_Role__c.PW_Worker_Type__c => 'Volunteer' });
            }
            return PW_TestDataFactoryPrograms.role().insertRows(roleRows);
        }

        private PW_Requirement__c requirement(String requirementType, SObjectField field, Id value) {
            return PW_TestDataFactoryCompliance.requirement()
                .put('PW_Requirement_Type__c', requirementType)
                .put(field.toString(), value)
                .put('PW_Blocking__c', true)
                .put('PW_Active__c', true)
                .insertOne();
        }

        private List<Map<SObjectField, Object>> shiftRows(Id roleId, Integer count) {
            List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < count; index++) {
                Integer day = roles.size() * count + index;
                rows.add(
                    new Map<SObjectField, Object>{
                        PW_Shift__c.PW_Role__c => roleId,
                        PW_Shift__c.PW_Start__c => tomorrowAt(8).addDays(day),
                        PW_Shift__c.PW_End__c => tomorrowAt(11).addDays(day)
                    }
                );
            }
            return rows;
        }

        private void addPeople(Id waiverId, Id courseId) {
            List<Map<SObjectField, Object>> contactRows = new List<Map<SObjectField, Object>>();
            for (Integer index = 0; index < 200; index++) {
                contactRows.add(
                    new Map<SObjectField, Object>{
                        Contact.PW_Volunteer_Status__c => 'Active',
                        Contact.Birthdate => Date.today().addYears(-30),
                        Contact.OwnerId => peopleOwnerId ?? UserInfo.getUserId()
                    }
                );
            }
            List<Map<SObjectField, Object>> waiverRows = new List<Map<SObjectField, Object>>();
            List<Map<SObjectField, Object>> credentialRows = new List<Map<SObjectField, Object>>();
            for (Contact member : PW_TestDataFactory.createContacts(contactRows)) {
                people.add(member.Id);
                credentialRows.add(
                    new Map<SObjectField, Object>{
                        PW_Qualification__c.PW_Contact__c => member.Id,
                        PW_Qualification__c.PW_Course__c => courseId,
                        PW_Qualification__c.PW_Status__c => 'Valid',
                        PW_Qualification__c.PW_Expires_On__c => NEXT_YEAR
                    }
                );
                if (people.size() <= 100) {
                    waiverRows.add(
                        new Map<SObjectField, Object>{
                            PW_Waiver_Acceptance__c.PW_Contact__c => member.Id,
                            PW_Waiver_Acceptance__c.PW_Waiver_Template__c => waiverId,
                            PW_Waiver_Acceptance__c.PW_Status__c => 'Valid',
                            PW_Waiver_Acceptance__c.PW_Expires_On__c => NEXT_YEAR
                        }
                    );
                }
            }
            PW_TestDataFactoryCompliance.waiverAcceptance().insertRows(waiverRows);
            PW_TestDataFactoryCompliance.qualification().insertRows(credentialRows);
        }
    }
}
