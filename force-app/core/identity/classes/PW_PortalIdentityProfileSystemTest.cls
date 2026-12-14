/**
 * Tests for PW_PortalIdentityProfileSystem: every read is filtered to the Contact or Ids it is
 * given, and only Experience Cloud profiles and the two portal access names are used. Also tests
 * createPortalUsers end to end, since it makes its Users through this class.
 */
@IsTest(testFor='ApexClass:PW_PortalIdentityProfileSystem, ApexClass:PW_PortalIdentityProfileService')
private class PW_PortalIdentityProfileSystemTest {
    private static final Set<String> SELF_SCOPE = new Set<String>{ PW_Identity.SCOPE_SELF };

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Contact volunteer() {
        return PW_TestDataFactory.createContacts(
            new List<Map<Schema.SObjectField, Object>>{
                new Map<Schema.SObjectField, Object>{
                    Contact.FirstName => 'Ana',
                    Contact.LastName => 'Ruiz',
                    Contact.Email => 'ana.ruiz@example.org',
                    Contact.Phone => '555-0100'
                }
            }
        )[0];
    }

    @IsTest
    static void readsOnlyTheGivenContact() {
        System.runAs(runner()) {
            List<Contact> people = PW_TestDataFactory.createContacts(2);
            Contact found = PW_PortalIdentityProfileSystem.profileOf(people[0].Id);
            Assert.areEqual(people[0].Id, found.Id, 'Only the given Contact');
            Assert.isNull(
                PW_PortalIdentityProfileSystem.profileOf(PW_RestTestSupport.ids(1)[0]),
                'No Contact, no profile'
            );
        }
    }

    @IsTest
    static void findsTheContactsThatUseAnEmail() {
        System.runAs(runner()) {
            List<Contact> people = PW_TestDataFactory.createContacts(3);
            String email = PW_Digest.normalizeEmail(people[1].Email);
            List<Contact> found = PW_PortalIdentityProfileSystem.selfAndEmailOwners(people[0].Id, email);
            Set<Id> ids = new Map<Id, Contact>(found).keySet();
            Assert.areEqual(new Set<Id>{ people[0].Id, people[1].Id }, ids, 'Self and the email owner only');
        }
    }

    @IsTest
    static void savesTheProfile() {
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            PW_PortalIdentityProfileSystem.saveProfile(new Contact(Id = person.Id, Phone = '555-0111'));
            Assert.areEqual('555-0111', [SELECT Phone FROM Contact WHERE Id = :person.Id].Phone, 'Saved');
        }
    }

    @IsTest
    static void findsOnlyExperienceCloudProfiles() {
        System.runAs(runner()) {
            Assert.isNull(
                PW_PortalIdentityProfileSystem.portalProfileId('System Administrator', 'PW_Volunteer_Portal'),
                'An internal profile is never a portal profile'
            );
            Assert.isNull(
                PW_PortalIdentityProfileSystem.portalProfileId(null, 'No Such Site ' + PW_Digest.randomHex()),
                'No site, no default profile'
            );
            List<Profile> portal = [
                SELECT Id, Name
                FROM Profile
                WHERE UserType IN :PW_PortalIdentityProfileSystem.PORTAL_USER_TYPES
                LIMIT 1
            ];
            Assert.areEqual(1, portal.size(), 'An org with Experience Cloud has portal profiles');
            Assert.areEqual(
                portal[0].Id,
                PW_PortalIdentityProfileSystem.portalProfileId(portal[0].Name, 'PW_Volunteer_Portal'),
                'A named Experience Cloud profile is found'
            );
        }
    }

    @IsTest
    static void refusesAUserWithoutAContactOrProfile() {
        System.runAs(runner()) {
            try {
                PW_PortalIdentityProfileSystem.insertUsers(new List<User>{ new User(LastName = 'Nobody') });
                Assert.fail('A portal user needs a Contact and a profile');
            } catch (PW_Exception error) {
                Assert.isNotNull(error.getMessage(), 'Refused');
            }
            Assert.areEqual(
                0,
                PW_PortalIdentityProfileSystem.contactsWithUsers(new Set<Id>(PW_RestTestSupport.ids(2))).size(),
                'No users'
            );
        }
    }

    @IsTest
    static void portalAccessSkipsUsersThatAreNotPortalUsers() {
        System.runAs(runner()) {
            Test.startTest();
            PW_PortalIdentityProfileSystem.grantPortalAccessLater(new Set<Id>());
            PW_PortalIdentityProfileSystem.grantPortalAccessLater(new Set<Id>{ UserInfo.getUserId() });
            Test.stopTest();
            Assert.areEqual(
                0,
                [
                    SELECT COUNT()
                    FROM PermissionSetAssignment
                    WHERE
                        AssigneeId = :UserInfo.getUserId()
                        AND PermissionSet.Name = :PW_PortalIdentityProfileSystem.PORTAL_MEMBER_SET
                ],
                'An internal user never gets portal access'
            );
        }
    }
    // --- createPortalUsers through the service ---------------------------------------------------------------------

    private static PW_Settings__mdt largeMode(String profileName) {
        return new PW_Settings__mdt(PW_Identity_Mode__c = 'Large', PW_Portal_Profile__c = profileName);
    }

    private static String portalProfileName() {
        List<Profile> profiles = [
            SELECT Name
            FROM Profile
            WHERE UserType IN :PW_PortalIdentityProfileSystem.PORTAL_USER_TYPES
            ORDER BY Name
            LIMIT 1
        ];
        return profiles.isEmpty() ? null : profiles[0].Name;
    }

    // Portal users need a Contact on an Account whose owner has a role.
    private static List<Contact> activeVolunteersWithAccount(Integer count) {
        User owner = PW_TestDataFactory.createUser('Standard User', new List<String>());
        System.runAs(runner()) {
            SObject role = new PW_TestDataFactoryEngine(UserRole.SObjectType)
                .saveRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{ UserRole.Name => 'Portwood Test Owners' }
                    }
                )[0];
            Database.update(new User(Id = owner.Id, UserRoleId = role.Id), AccessLevel.SYSTEM_MODE);
        }
        Account household = PW_TestDataFactory.account().put('OwnerId', owner.Id).insertOne();
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Integer index = 0; index < count; index++) {
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    Contact.FirstName => 'Vol',
                    Contact.LastName => 'Unteer' + index,
                    Contact.Email => 'pw.portal' +
                    index +
                    '.' +
                    PW_Digest.randomDigits(6) +
                    '@example.org',
                    Contact.AccountId => household.Id,
                    Contact.PW_Volunteer_Status__c => 'Active'
                }
            );
        }
        return PW_TestDataFactory.createContacts(rows);
    }

    private static Database.SaveResult failedSave(String statusCode, String field) {
        return (Database.SaveResult) JSON.deserialize(
            '{"success":false,"errors":[{"statusCode":"' +
                statusCode +
                '","message":"refused","fields":["' +
                field +
                '"]}]}',
            Database.SaveResult.class
        );
    }

    @IsTest
    static void saveErrorsBecomePlainAnswers() {
        System.runAs(runner()) {
            Assert.areEqual(
                'PW_Error_Idn_Email_Taken',
                PW_PortalIdentityProfileSystem.errorKeyFor(failedSave('DUPLICATE_USERNAME', 'Username').getErrors()[0]),
                'A taken username is a taken email'
            );
            Assert.areEqual(
                'PW_Error_Feature_Off',
                PW_PortalIdentityProfileSystem.errorKeyFor(
                    failedSave('FIELD_INTEGRITY_EXCEPTION', 'ProfileId').getErrors()[0]
                ),
                'A refused profile means portal users are not set up'
            );
            Assert.areEqual(
                PW_Exception.LABEL_UNEXPECTED,
                PW_PortalIdentityProfileSystem.errorKeyFor(
                    failedSave('FIELD_INTEGRITY_EXCEPTION', 'Email').getErrors()[0]
                ),
                'Anything else is unexpected'
            );
        }
    }

    @IsTest
    static void portalAccessBuildsOneGroupAndOneSetPerUserAndLogsFailures() {
        System.runAs(runner()) {
            PW_PortalIdentityProfileSystem.PortalAccess job = new PW_PortalIdentityProfileSystem.PortalAccess(
                new Set<Id>()
            );
            List<User> users = new List<User>{ new User(Id = UserInfo.getUserId()) };
            Integer expected =
                [SELECT COUNT() FROM PermissionSetGroup WHERE DeveloperName = 'PW_Volunteer_Portal'] +
                [SELECT COUNT() FROM PermissionSet WHERE Name = 'PW_Portal_Member' AND IsOwnedByProfile = FALSE];
            List<PermissionSetAssignment> access = job.accessFor(users);
            Assert.areEqual(expected, access.size(), 'One row for each portal permission the org has');
            for (PermissionSetAssignment row : access) {
                Assert.areEqual(UserInfo.getUserId(), row.AssigneeId, 'Each row is for the user');
            }
            Test.startTest();
            job.logFailures(new List<Database.SaveResult>{ failedSave('DUPLICATE_VALUE', 'AssigneeId') });
            Test.stopTest();
        }
        List<PW_Error_Log__c> logs = [SELECT PW_Message__c FROM PW_Error_Log__c WITH SYSTEM_MODE LIMIT 10];
        Assert.areEqual(1, logs.size(), 'The failure is logged');
        Assert.isTrue(logs[0].PW_Message__c.contains('DUPLICATE_VALUE'), 'The log names what went wrong');
    }

    // Salesforce refuses new users on a standard external profile unless Digital Experiences
    // Settings allows them; then every row answers Feature Off and nobody gets a user. Answers
    // whether the users were made, after checking the rows all agree.
    private static Boolean madeOrProfileRefused(List<PW_RecordResultDto> results) {
        Boolean made = results[0].success;
        Set<Id> contactIds = new Set<Id>();
        Set<String> outcomes = new Set<String>();
        for (PW_RecordResultDto result : results) {
            contactIds.add(result.recordId);
            outcomes.add(result.success + ' ' + result.errorKey);
        }
        Assert.areEqual(
            new Set<String>{
                new Map<Boolean, String>{
                        true => 'true null',
                        false => 'false ' + PW_PortalIdentityProfileService.LABEL_FEATURE_OFF
                    }
                    .get(made)
            },
            outcomes,
            'Every row is made, or every row is refused because portal users are not set up'
        );
        Assert.areEqual(
            new Map<Boolean, Integer>{ true => contactIds.size(), false => 0 }.get(made),
            [SELECT COUNT() FROM User WHERE ContactId IN :contactIds],
            'Users exist only when made'
        );
        return made;
    }

    @IsTest
    static void createPortalUsersMakesUsersInLargeOrgMode() {
        String profileName = portalProfileName();
        Assert.isNotNull(profileName, 'The org needs an Experience Cloud profile');
        List<Contact> people = activeVolunteersWithAccount(2);
        PW_PortalIdentityProfileService.settingsOverride = largeMode(profileName);
        List<PW_RecordResultDto> results;
        Integer usedQueries;
        Integer usedDml;
        System.runAs(runner()) {
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            results = new PW_PortalIdentityProfileService()
                .createPortalUsers(new List<Id>{ people[0].Id, people[1].Id });
            usedQueries = Limits.getQueries() - queries;
            usedDml = Limits.getDmlStatements() - dml;
            Test.stopTest();
        }
        Assert.areEqual(2, results.size(), 'One result per person');
        Assert.areEqual(3, usedQueries, 'createPortalUsers reads with 3 queries');
        Assert.areEqual(1, usedDml, 'createPortalUsers saves once');
        for (Integer index = 0; index < 2; index++) {
            Assert.areEqual(people[index].Id, results[index].recordId, 'Results follow the order asked');
        }
        if (!madeOrProfileRefused(results)) {
            return;
        }
        List<User> made = [SELECT Email, Profile.Name, IsActive, ContactId FROM User WHERE ContactId IN :people];
        Assert.areEqual(2, made.size(), 'Two portal users exist');
        for (User portalUser : made) {
            Assert.areEqual(profileName, portalUser.Profile.Name, 'The profile the org picked');
            Assert.isTrue(portalUser.IsActive, 'The user is active');
        }
    }

    @IsTest
    static void createPortalUsersCountsAnExistingUserAsDoneAndRefusesTheRest() {
        String profileName = portalProfileName();
        List<Contact> people = activeVolunteersWithAccount(1);
        Contact noEmail = PW_TestDataFactory.contact()
            .put('Email', null)
            .put('AccountId', people[0].AccountId)
            .withVolunteerStatus('Active')
            .insertOne();
        Contact applicant = PW_TestDataFactory.contact()
            .put('AccountId', people[0].AccountId)
            .withVolunteerStatus('Applicant')
            .insertOne();
        PW_PortalIdentityProfileService.settingsOverride = largeMode(profileName);
        Id missing = PW_RestTestSupport.ids(1)[0];
        List<PW_RecordResultDto> first;
        List<PW_RecordResultDto> again;
        System.runAs(runner()) {
            first = new PW_PortalIdentityProfileService()
                .createPortalUsers(new List<Id>{ people[0].Id, noEmail.Id, applicant.Id, missing, null });
        }
        System.runAs(runner()) {
            again = new PW_PortalIdentityProfileService().createPortalUsers(new List<Id>{ people[0].Id });
        }
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, first[1].errorKey, 'A person without an email gets none');
        Assert.areEqual(PW_Exception.LABEL_VALIDATION, first[2].errorKey, 'Only Active volunteers get one');
        Assert.areEqual(
            PW_PortalIdentityProfileService.LABEL_NOT_FOUND,
            first[3].errorKey,
            'An unknown Id is not found'
        );
        Assert.areEqual(PW_PortalIdentityProfileService.LABEL_NOT_FOUND, first[4].errorKey, 'A blank Id is not found');
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM User WHERE ContactId IN (:noEmail.Id, :applicant.Id)],
            'Refused people get no user'
        );
        if (!madeOrProfileRefused(new List<PW_RecordResultDto>{ first[0] })) {
            return;
        }
        Assert.isTrue(again[0].success, 'A person who already has a user counts as done');
        Assert.areEqual(1, [SELECT COUNT() FROM User WHERE ContactId = :people[0].Id], 'No second user is made');
        Assert.areEqual(
            0,
            [SELECT COUNT() FROM User WHERE ContactId IN (:noEmail.Id, :applicant.Id)],
            'Refused people get no user'
        );
    }

    @IsTest
    static void createPortalUsersHandles200InOneCallWithinBudget() {
        String profileName = portalProfileName();
        List<Contact> people = activeVolunteersWithAccount(200);
        List<Id> ids = new List<Id>(new Map<Id, Contact>(people).keySet());
        PW_PortalIdentityProfileService.settingsOverride = largeMode(profileName);
        List<PW_RecordResultDto> results;
        Integer usedQueries;
        Integer usedDml;
        Integer usedCpu;
        System.runAs(runner()) {
            Test.startTest();
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Integer cpu = Limits.getCpuTime();
            results = new PW_PortalIdentityProfileService().createPortalUsers(ids);
            usedQueries = Limits.getQueries() - queries;
            usedDml = Limits.getDmlStatements() - dml;
            usedCpu = Limits.getCpuTime() - cpu;
            Test.stopTest();
        }
        Assert.areEqual(200, results.size(), 'One result per person');
        madeOrProfileRefused(results);
        Assert.areEqual(3, usedQueries, 'Three queries for 200 people');
        // One save for the Users; when the org runs out of portal licenses, one more logs the rows
        // that could not be saved.
        Assert.isTrue(usedDml <= 2, 'One save for 200 people, plus the error log: ' + usedDml);
        Assert.isTrue(usedCpu < 3000, 'Within 3000 ms of CPU: ' + usedCpu);
    }

    @IsTest
    static void createPortalUsersNeedsAPortalProfile() {
        System.runAs(runner()) {
            Contact self = PW_TestDataFactory.createContacts(1)[0];
            PW_PortalIdentityProfileService.settingsOverride = largeMode('System Administrator');
            try {
                new PW_PortalIdentityProfileService().createPortalUsers(new List<Id>{ self.Id });
                Assert.fail('Only an Experience Cloud profile may be used');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Feature_Off', error.getLabelKey(), 'Feature off');
            }
        }
    }

    @IsTest
    static void createPortalUsersRefusesMoreThan200() {
        System.runAs(runner()) {
            PW_PortalIdentityProfileService.settingsOverride = largeMode(portalProfileName());
            PW_PortalIdentityProfileService service = new PW_PortalIdentityProfileService();
            Assert.areEqual(0, service.createPortalUsers(null).size(), 'No people, no results');
            try {
                service.createPortalUsers(PW_RestTestSupport.ids(201));
                Assert.fail('201 people is too many');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Too_Many', error.getLabelKey(), 'Too many');
            }
        }
    }

    // --- the guest path: what PW_GuestPortalIdentityResource does before and around the service

    private static String sessionFor(Id contactId, Map<Schema.SObjectField, Object> extra) {
        String sessionValue = PW_Digest.randomUrlValue();
        Map<Schema.SObjectField, Object> row = new Map<Schema.SObjectField, Object>{
            PW_Portal_Session__c.PW_Contact__c => contactId,
            PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(sessionValue)
        };
        row.putAll(extra);
        PW_TestDataFactory.createPortalSessions(new List<Map<Schema.SObjectField, Object>>{ row });
        return sessionValue;
    }

    @IsTest
    static void guestGetMyProfileAnswersOnlyTheProfileFields() {
        System.runAs(runner()) {
            Contact self = volunteer();
            String sessionValue = sessionFor(self.Id, new Map<Schema.SObjectField, Object>());
            PW_MyProfileDto profile = new PW_PortalIdentityProfileService()
                .getMyProfile(PW_ContractSupport.resolve(sessionValue, SELF_SCOPE));
            Map<String, Object> answer = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(profile));
            Set<String> allowed = new Set<String>{
                'firstName',
                'lastName',
                'email',
                'phone',
                'mailingCity',
                'mailingPostalCode',
                'emergencyContactName',
                'emergencyContactPhone',
                'preferredLanguage',
                'messageKey',
                'pendingEmail'
            };
            Assert.isTrue(allowed.containsAll(answer.keySet()), 'Only MyProfile fields: ' + answer.keySet());
            Assert.isNull(answer.get('pendingEmail'), 'Reading the profile starts no email change');
            Assert.areEqual('Ana', answer.get('firstName'), 'Ana sees her own profile');
        }
    }

    @IsTest
    static void guestSaveMyProfileRefusesAContactIdInTheBody() {
        System.runAs(runner()) {
            Contact self = volunteer();
            Contact ben = PW_TestDataFactory.createContacts(1)[0];
            Map<String, Object> profile = (Map<String, Object>) JSON.deserializeUntyped(
                JSON.serialize(
                    new PW_PortalIdentityProfileService()
                        .getMyProfile(new PW_Identity(self.Id, PW_Identity.MODE_MAGIC_LINK, null))
                )
            );
            profile.put('phone', '555-0999');
            profile.put('contactId', ben.Id);
            // The resource reads its body strictly, so a field outside MyProfile fails the parse,
            // which PW_RestSupport answers with PW_Error_Validation before the service runs.
            try {
                JSON.deserializeStrict(JSON.serialize(profile), PW_MyProfileDto.class);
                Assert.fail('A contactId in the profile must fail the parse');
            } catch (JSONException error) {
                Assert.isNotNull(error.getMessage(), 'The unknown field is refused');
            }
            Assert.isNull([SELECT Phone FROM Contact WHERE Id = :ben.Id].Phone, 'Ben is unchanged');
        }
    }

    @IsTest
    static void guestProfileOperationsRefuseBadSessionsBeforeAnyWork() {
        System.runAs(runner()) {
            Contact self = volunteer();
            List<String> sessions = new List<String>{
                null,
                '',
                PW_Digest.randomHex(),
                sessionFor(
                    self.Id,
                    new Map<Schema.SObjectField, Object>{
                        PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addMinutes(-1)
                    }
                ),
                sessionFor(self.Id, new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Revoked__c => true }),
                sessionFor(
                    self.Id,
                    new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_KIOSK }
                )
            };
            for (String sessionValue : sessions) {
                Integer queries = Limits.getQueries();
                try {
                    PW_ContractSupport.resolve(sessionValue, SELF_SCOPE);
                    Assert.fail('A bad session must be refused: ' + sessionValue);
                } catch (PW_Exception.NotAuthorizedException error) {
                    Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, error.getLabelKey(), 'Refused with 401');
                }
                Assert.isTrue(Limits.getQueries() - queries <= 1, 'Only the session lookup runs');
            }
            Assert.areEqual('555-0100', [SELECT Phone FROM Contact WHERE Id = :self.Id].Phone, 'No Contact changes');
        }
    }
}
