/**
 * Guest tests for the Kiosk Offline part (KSK-003) through PW_GuestKioskResource, as a user with no
 * Portwood access: real lead and kiosk sessions work, and a missing, blank, expired, revoked,
 * forged, or wrong-kind session answers 401.
 */
@IsTest(testFor='ApexClass:PW_KioskOfflineSystem, ApexClass:PW_KioskOfflineService')
private class PW_KioskOfflineSystemTest {
    private static User guest() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static String sessionFor(Map<Schema.SObjectField, Object> fields) {
        String key = PW_Digest.randomUrlValue();
        Map<Schema.SObjectField, Object> row = new Map<Schema.SObjectField, Object>{
            PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(key),
            PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addDays(1)
        };
        row.putAll(fields);
        PW_TestDataFactory.createPortalSessions(new List<Map<Schema.SObjectField, Object>>{ row });
        return key;
    }

    private static String personSession(Contact person, String mode, Map<Schema.SObjectField, Object> extra) {
        Map<Schema.SObjectField, Object> row = new Map<Schema.SObjectField, Object>{
            PW_Portal_Session__c.PW_Contact__c => person.Id,
            PW_Portal_Session__c.PW_Issued_Contact_Id__c => String.valueOf(person.Id),
            PW_Portal_Session__c.PW_Email_Digest__c => PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email)),
            PW_Portal_Session__c.PW_Mode__c => mode
        };
        row.putAll(extra);
        return sessionFor(row);
    }

    private static String kioskSession(Id deviceId, Map<Schema.SObjectField, Object> extra) {
        Map<Schema.SObjectField, Object> row = new Map<Schema.SObjectField, Object>{
            PW_Portal_Session__c.PW_Contact__c => null,
            PW_Portal_Session__c.PW_Kiosk_Device__c => deviceId,
            PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_KIOSK
        };
        row.putAll(extra);
        return sessionFor(row);
    }

    private static RestResponse post(String operation, Map<String, Object> body) {
        PW_RestTestSupport.prepare('/portwood/v1/kiosk/' + operation, body);
        PW_GuestKioskResource.handle();
        return RestContext.response;
    }

    private class Setup {
        Contact leo;
        PW_Shift__c today;
        PW_Assignment__c ava;
        PW_Kiosk_Device__c device;

        Setup() {
            PW_IdentityResolver.modeOverride = PW_IdentityResolver.MODE_SMALL;
            PW_KioskIdentity.kioskOnOverride = true;
            leo = PW_TestDataFactory.contact().put('Email', 'leo.lead@example.org').insertOne();
            PW_Location__c north = PW_TestDataFactoryPrograms.location()
                .put('PW_Time_Zone__c', 'America/Chicago')
                .insertOne();
            Datetime noon = PW_KioskOfflineService.dayOf('America/Chicago', Datetime.now())[0].addHours(12);
            today = PW_TestDataFactoryScheduling.shift()
                .put('PW_Location__c', north.Id)
                .put('PW_Lead_Contact__c', leo.Id)
                .put('PW_Start__c', noon)
                .put('PW_End__c', noon.addHours(4))
                .insertOne();
            ava = PW_TestDataFactoryScheduling.assignment().withShift(today.Id).withStatus('Confirmed').insertOne();
            device = PW_TestDataFactoryOperations.kioskDevice()
                .put('PW_Location__c', north.Id)
                .put('PW_Active__c', true)
                .put('PW_Paired_On__c', Datetime.now().addHours(-1))
                .insertOne();
        }

        Map<String, Object> syncBody(String session) {
            return new Map<String, Object>{
                'session' => session,
                'actions' => new List<Object>{
                    new Map<String, Object>{
                        'assignmentId' => ava.Id,
                        'action' => 'CheckIn',
                        'at' => Datetime.now().addMinutes(-10),
                        'clientRef' => 'kiosk-0001'
                    }
                }
            };
        }
    }

    @IsTest
    static void aLeadAndAKioskWorkThroughThePortal() {
        Setup given = new Setup();
        String lead = personSession(given.leo, PW_Identity.MODE_LEAD, new Map<Schema.SObjectField, Object>());
        String kiosk = kioskSession(given.device.Id, new Map<Schema.SObjectField, Object>());
        RestResponse leadRoster;
        RestResponse kioskRoster;
        RestResponse kioskSync;
        System.runAs(guest()) {
            leadRoster = post(
                'getOfflineRoster',
                new Map<String, Object>{ 'session' => lead, 'shiftId' => given.today.Id }
            );
            kioskRoster = post('getKioskOfflineRoster', new Map<String, Object>{ 'session' => kiosk });
            kioskSync = post('syncOfflineActions', given.syncBody(kiosk));
        }
        Assert.areEqual(200, leadRoster.statusCode, leadRoster.responseBody.toString());
        Assert.areEqual(200, kioskRoster.statusCode, kioskRoster.responseBody.toString());
        Assert.areEqual(200, kioskSync.statusCode, kioskSync.responseBody.toString());
        Assert.isFalse(kioskRoster.responseBody.toString().contains('555-'), 'No phone numbers for a kiosk');
        Assert.areEqual(
            'Checked In',
            [SELECT PW_Status__c FROM PW_Assignment__c WHERE Id = :given.ava.Id WITH SYSTEM_MODE].PW_Status__c,
            'The kiosk checked Ava in'
        );
    }

    @IsTest
    static void aBadOrWrongKindOfSessionAnswers401() {
        Setup given = new Setup();
        Map<Schema.SObjectField, Object> expired = new Map<Schema.SObjectField, Object>{
            PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addMinutes(-1)
        };
        Map<Schema.SObjectField, Object> revoked = new Map<Schema.SObjectField, Object>{
            PW_Portal_Session__c.PW_Revoked__c => true
        };
        Map<Schema.SObjectField, Object> none = new Map<Schema.SObjectField, Object>();
        List<String> rosterSessions = new List<String>{
            null,
            '',
            personSession(given.leo, PW_Identity.MODE_LEAD, expired),
            personSession(given.leo, PW_Identity.MODE_LEAD, revoked),
            PW_Digest.randomUrlValue(),
            kioskSession(given.device.Id, none)
        };
        List<String> syncSessions = new List<String>{
            null,
            kioskSession(given.device.Id, revoked),
            PW_Digest.randomUrlValue(),
            personSession(given.leo, PW_Identity.MODE_MAGIC_LINK, none)
        };
        List<RestResponse> answers = new List<RestResponse>();
        System.runAs(guest()) {
            for (String session : rosterSessions) {
                answers.add(
                    post(
                        'getOfflineRoster',
                        new Map<String, Object>{ 'session' => session, 'shiftId' => given.today.Id }
                    )
                );
            }
            for (String session : syncSessions) {
                answers.add(post('syncOfflineActions', given.syncBody(session)));
            }
        }
        for (RestResponse answer : answers) {
            Assert.areEqual(401, answer.statusCode, answer.responseBody.toString());
            Assert.areEqual('PW_Error_Not_Authorized', PW_RestTestSupport.labelOf(answer), 'Not authorized');
        }
        Assert.areEqual(
            'Confirmed',
            [SELECT PW_Status__c FROM PW_Assignment__c WHERE Id = :given.ava.Id WITH SYSTEM_MODE].PW_Status__c,
            'Nothing changed'
        );
    }
}
