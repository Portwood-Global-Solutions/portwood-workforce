/**
 * M0 red team findings against portal sessions, staff access to sign-in secrets, and guest error
 * logging (RT-02, RT-04, RT-05 in docs/security/m0-red-team.md), plus a guard for RT-03. Each rt0n
 * method asserts the secure behavior, so it FAILS until its finding is fixed; after that it stays
 * as a regression test (move it into the owning package with the fix). The guard passes today.
 *
 * Needs the platform identity classes from m0/platform and, for the site guest tests, the
 * PW_Volunteer_Portal site from the portal package. Records come from PW_TestDataFactory.
 */
@IsTest(testFor='ApexClass:PW_IdentityResolver, ApexClass:PW_MagicLinkEmailJob, ApexClass:PW_ErrorLog')
private class PW_RedTeamSessionTest {
    private static final String GUEST_PROFILE = 'PW_Volunteer_Portal Profile';

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User siteGuest() {
        return [
            SELECT Id
            FROM User
            WHERE UserType = 'Guest' AND Profile.Name = :GUEST_PROFILE
            WITH SYSTEM_MODE
            LIMIT 1
        ];
    }

    private static List<Contact> people(List<String> emails) {
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (String email : emails) {
            rows.add(new Map<Schema.SObjectField, Object>{ Contact.Email => email });
        }
        return PW_TestDataFactory.createContacts(rows);
    }

    /**
     * Saves a portal session for a Contact and returns its raw value.
     * @param contactId the volunteer
     * @return the session value a client would send
     */
    private static String sessionFor(Id contactId) {
        String value = PW_Digest.randomUrlValue();
        PW_TestDataFactory.createPortalSessions(
            new List<Map<Schema.SObjectField, Object>>{
                new Map<Schema.SObjectField, Object>{
                    PW_Portal_Session__c.PW_Contact__c => contactId,
                    PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(value)
                }
            }
        );
        return value;
    }

    private static Id resolvedContact(String sessionValue) {
        try {
            return PW_IdentityResolver.resolve(sessionValue).contactId;
        } catch (PW_Exception.NotAuthorizedException e) {
            return null;
        }
    }

    @IsTest
    static void rt02AMergedDuplicateSessionDoesNotMoveToTheSurvivor() {
        List<Contact> pair;
        String duplicateSession;
        System.runAs(admin()) {
            pair = people(new List<String>{ 'real.volunteer@example.org', 'attacker@example.org' });
            duplicateSession = sessionFor(pair[1].Id);
        }
        Id after;
        System.runAs(admin()) {
            Test.startTest();
            // The generated factory returns Contacts with read-only fields filled in, which merge
            // refuses to save; merge into a reference to the same record instead.
            Database.merge(new Contact(Id = pair[0].Id), pair[1].Id);
            after = resolvedContact(duplicateSession);
            Test.stopTest();
        }
        Assert.areNotEqual(
            pair[0].Id,
            after,
            'After a merge, the duplicate\'s session signs in as the surviving volunteer'
        );
    }

    @IsTest
    static void rt02ChangingTheEmailEndsSessions() {
        Contact person;
        String sessionValue;
        System.runAs(admin()) {
            person = people(new List<String>{ 'old.address@example.org' })[0];
            sessionValue = sessionFor(person.Id);
        }
        Id after;
        System.runAs(admin()) {
            Test.startTest();
            person.Email = 'new.address@example.org';
            update as system person;
            after = resolvedContact(sessionValue);
            Test.stopTest();
        }
        Assert.isNull(after, 'A session made for the old address still works after the email changed');
    }

    /**
     * Guard for RT-03, not a reproduction: an Apex test cannot reproduce RT-03 (in a test the
     * guest's email to a Contact it cannot see is accepted), so the live script is the failing
     * test. This guard fails if RT-03 is "fixed" by letting the site guest read Contacts.
     */
    @IsTest
    static void rt03GuardTheSiteGuestStillCannotReadContacts() {
        Contact person;
        System.runAs(admin()) {
            person = people(new List<String>{ 'guest.mail@example.org' })[0];
        }
        Integer visible;
        System.runAs(siteGuest()) {
            Test.startTest();
            PW_MagicLinkService.requestLink(person.Email, '203.0.113.5');
            try {
                visible = [SELECT COUNT() FROM Contact WHERE Id = :person.Id WITH USER_MODE];
            } catch (System.SecurityException e) {
                visible = 0;
            }
            Test.stopTest();
        }
        Assert.areEqual(0, visible, 'The site guest user can read volunteer Contacts');
    }

    @IsTest
    static void rt04PortwoodAdminCannotReadOrForgeSignInSecrets() {
        User staff;
        System.runAs(admin()) {
            staff = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
        }
        List<String> exposed = new List<String>();
        System.runAs(staff) {
            Map<String, Schema.DescribeFieldResult> secrets = new Map<String, Schema.DescribeFieldResult>{
                'PW_Login_Challenge__c.PW_Otp_Digest__c' => PW_Login_Challenge__c.PW_Otp_Digest__c.getDescribe(),
                'PW_Login_Challenge__c.PW_Link_Digest__c' => PW_Login_Challenge__c.PW_Link_Digest__c.getDescribe(),
                'PW_Portal_Session__c.PW_Session_Digest__c' => PW_Portal_Session__c.PW_Session_Digest__c.getDescribe()
            };
            for (String name : secrets.keySet()) {
                Schema.DescribeFieldResult field = secrets.get(name);
                if (field.isAccessible() || field.isCreateable() || field.isUpdateable()) {
                    exposed.add(name);
                }
            }
            Map<String, Boolean> forgeable = new Map<String, Boolean>{
                'PW_Portal_Session__c.PW_Contact__c (edit)' => PW_Portal_Session__c.PW_Contact__c.getDescribe()
                    .isUpdateable(),
                'PW_Portal_Session__c.PW_Expires_At__c (edit)' => PW_Portal_Session__c.PW_Expires_At__c.getDescribe()
                    .isUpdateable(),
                'PW_Login_Challenge__c (create)' => PW_Login_Challenge__c.SObjectType.getDescribe(
                        SObjectDescribeOptions.DEFERRED
                    )
                    .isCreateable(),
                'PW_Portal_Session__c (create)' => PW_Portal_Session__c.SObjectType.getDescribe(
                        SObjectDescribeOptions.DEFERRED
                    )
                    .isCreateable()
            };
            for (String name : forgeable.keySet()) {
                if (forgeable.get(name)) {
                    exposed.add(name);
                }
            }
        }
        Assert.areEqual(
            new List<String>(),
            exposed,
            'Portwood Admin can read or forge sign-in secrets through these: ' + String.join(exposed, ', ')
        );
    }

    /**
     * Re-test variants of RT-04 and RT-02: a Portwood Admin can neither read the sign-in pepper nor
     * move a session onto another volunteer (restamp) nor bring back a revoked one.
     */
    @IsTest
    static void rt04StaffCannotReadThePepperOrRestampOrRestoreSessions() {
        User staff;
        List<Contact> pair;
        String sessionValue;
        System.runAs(admin()) {
            staff = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
            pair = people(new List<String>{ 'restamp.victim@example.org', 'restamp.staff@example.org' });
            sessionValue = sessionFor(pair[1].Id);
            PW_IdentitySystem.pepper();
        }
        Id sessionId = [SELECT Id FROM PW_Portal_Session__c WHERE PW_Contact__c = :pair[1].Id WITH SYSTEM_MODE LIMIT 1]
        .Id;
        List<String> exposed = new List<String>();
        System.runAs(staff) {
            Test.startTest();
            if (pepperReadable()) {
                exposed.add('PW_Identity_Setting__c.PW_Pepper__c (read)');
            }
            if (
                saved(
                    new PW_Portal_Session__c(
                        Id = sessionId,
                        PW_Contact__c = pair[0].Id,
                        PW_Issued_Contact_Id__c = String.valueOf(pair[0].Id),
                        PW_Email_Digest__c = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(pair[0].Email))
                    )
                )
            ) {
                exposed.add('PW_Portal_Session__c restamped onto another volunteer');
            }
            if (saved(new PW_Portal_Session__c(Id = sessionId, PW_Revoked__c = false))) {
                exposed.add('PW_Portal_Session__c.PW_Revoked__c (edit)');
            }
            Test.stopTest();
        }
        Assert.areEqual(new List<String>(), exposed, 'Portwood Admin can: ' + String.join(exposed, ', '));
        Assert.areEqual(
            pair[1].Id,
            resolvedContact(sessionValue),
            'The session must still sign in as its own volunteer'
        );
    }

    private static Boolean pepperReadable() {
        try {
            List<PW_Identity_Setting__c> settings = [
                SELECT PW_Pepper__c
                FROM PW_Identity_Setting__c
                WITH USER_MODE
                LIMIT 1
            ];
            return !settings.isEmpty() && String.isNotBlank(settings[0].PW_Pepper__c);
        } catch (System.QueryException e) {
            return false;
        } catch (System.SecurityException e) {
            return false;
        }
    }

    private static Boolean saved(PW_Portal_Session__c change) {
        try {
            update as user change;
            return true;
        } catch (System.DmlException e) {
            return false;
        } catch (System.SecurityException e) {
            return false;
        } catch (System.TypeException e) {
            // How user-mode DML reports an object the user may not edit.
            return false;
        }
    }

    @IsTest
    static void rt05ErrorsLoggedAsTheSiteGuestAreKept() {
        System.runAs(siteGuest()) {
            Test.startTest();
            PW_ErrorLog.log('PW_RedTeamSessionTest', 'guest error', PW_ErrorLog.SEVERITY_ERROR);
            Test.stopTest();
        }
        Test.getEventBus().deliver();
        Integer logged = [
            SELECT COUNT()
            FROM PW_Error_Log__c
            WHERE PW_Source__c = 'PW_RedTeamSessionTest'
            WITH SYSTEM_MODE
        ];
        Assert.areEqual(1, logged, 'An error logged by the site guest user was dropped');
    }
}
