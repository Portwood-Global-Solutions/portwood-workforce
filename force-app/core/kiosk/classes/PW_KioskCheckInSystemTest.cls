/**
 * Guest tests for the Kiosk CheckIn part (KSK-002) through PW_GuestKioskResource, as a user with no
 * Portwood access: a real kiosk session works, and a missing, blank, expired, revoked, forged, or
 * wrong-kind session, or a retired kiosk, answers 401 and changes nothing.
 */
@IsTest(testFor='ApexClass:PW_KioskCheckInSystem, ApexClass:PW_KioskCheckInService')
private class PW_KioskCheckInSystemTest {
    private static User guest() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    private static RestResponse post(String operation, Map<String, Object> body) {
        PW_RestTestSupport.prepare('/portwood/v1/kiosk/' + operation, body);
        PW_GuestKioskResource.handle();
        return RestContext.response;
    }

    private class Setup {
        Contact ava;
        PW_Assignment__c booking;
        PW_Kiosk_Device__c device;
        PW_Kiosk_Device__c retired;

        Setup() {
            PW_IdentityResolver.modeOverride = PW_IdentityResolver.MODE_SMALL;
            PW_KioskIdentity.kioskOnOverride = true;
            ava = PW_TestDataFactory.contact()
                .put('FirstName', 'Ava')
                .put('LastName', 'Reed')
                .put('Email', 'ava.reed@example.org')
                .insertOne();
            PW_Location__c north = PW_TestDataFactoryPrograms.location()
                .put('PW_Time_Zone__c', 'America/Chicago')
                .insertOne();
            PW_Shift__c today = PW_TestDataFactoryScheduling.shift()
                .put('PW_Location__c', north.Id)
                .put('PW_Start__c', Datetime.now())
                .put('PW_End__c', Datetime.now().addHours(4))
                .insertOne();
            booking = PW_TestDataFactoryScheduling.assignment()
                .withShift(today.Id)
                .withContact(ava.Id)
                .withStatus('Confirmed')
                .insertOne();
            device = kiosk(north.Id, true);
            retired = kiosk(north.Id, false);
        }

        PW_Kiosk_Device__c kiosk(Id locationId, Boolean active) {
            return PW_TestDataFactoryOperations.kioskDevice()
                .put('PW_Location__c', locationId)
                .put('PW_Kiosk_Mode__c', 'Check-In')
                .put('PW_Active__c', active)
                .put('PW_Paired_On__c', Datetime.now().addHours(-1))
                .insertOne();
        }

        String session(Map<Schema.SObjectField, Object> fields) {
            String key = PW_Digest.randomUrlValue();
            Map<Schema.SObjectField, Object> row = new Map<Schema.SObjectField, Object>{
                PW_Portal_Session__c.PW_Session_Digest__c => PW_Digest.sha256Hex(key),
                PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addDays(1),
                PW_Portal_Session__c.PW_Mode__c => PW_Identity.MODE_KIOSK,
                PW_Portal_Session__c.PW_Kiosk_Device__c => device.Id,
                PW_Portal_Session__c.PW_Contact__c => null
            };
            row.putAll(fields);
            PW_TestDataFactory.createPortalSessions(new List<Map<Schema.SObjectField, Object>>{ row });
            return key;
        }

        String personSession(String mode) {
            return session(
                new Map<Schema.SObjectField, Object>{
                    PW_Portal_Session__c.PW_Mode__c => mode,
                    PW_Portal_Session__c.PW_Kiosk_Device__c => null,
                    PW_Portal_Session__c.PW_Contact__c => ava.Id,
                    PW_Portal_Session__c.PW_Issued_Contact_Id__c => String.valueOf(ava.Id),
                    PW_Portal_Session__c.PW_Email_Digest__c => PW_Digest.sha256Hex(PW_Digest.normalizeEmail(ava.Email))
                }
            );
        }
    }

    @IsTest
    static void aKioskSearchesAndChecksInThroughThePortal() {
        Setup given = new Setup();
        String key = given.session(new Map<Schema.SObjectField, Object>());
        RestResponse search;
        RestResponse checkIn;
        System.runAs(guest()) {
            search = post('searchRoster', new Map<String, Object>{ 'session' => key, 'searchText' => 'Av' });
            checkIn = post(
                'kioskCheckIn',
                new Map<String, Object>{ 'session' => key, 'assignmentId' => given.booking.Id }
            );
        }
        Assert.areEqual(200, search.statusCode, search.responseBody.toString());
        Assert.isTrue(search.responseBody.toString().contains('Ava R.'), 'Ava, first name and last initial');
        Assert.isFalse(search.responseBody.toString().contains('Reed'), 'No full last name');
        Assert.areEqual(200, checkIn.statusCode, checkIn.responseBody.toString());
        Assert.areEqual(
            'Checked In',
            [SELECT PW_Status__c FROM PW_Assignment__c WHERE Id = :given.booking.Id WITH SYSTEM_MODE].PW_Status__c,
            'Checked in'
        );
    }

    @IsTest
    static void aBadSessionOrRetiredKioskAnswers401AndChangesNothing() {
        Setup given = new Setup();
        Map<String, Map<String, Object>> bodies = new Map<String, Map<String, Object>>{
            'searchRoster' => new Map<String, Object>{ 'searchText' => 'Av' },
            'kioskCheckIn' => new Map<String, Object>{ 'assignmentId' => given.booking.Id },
            'kioskCheckOut' => new Map<String, Object>{ 'assignmentId' => given.booking.Id },
            'kioskWalkIn' => new Map<String, Object>{
                'request' => new Map<String, Object>{
                    'shiftId' => given.booking.PW_Shift__c,
                    'firstName' => 'Wes',
                    'lastName' => 'Walker'
                }
            },
            'kioskScanTicket' => new Map<String, Object>{ 'ticketCode' => 'GALA-0001' },
            'kioskEquipment' => new Map<String, Object>{
                'request' => new Map<String, Object>{
                    'assignmentId' => given.booking.Id,
                    'equipmentIds' => new List<Id>(),
                    'action' => 'CheckOut'
                }
            }
        };
        List<String> sessions = new List<String>{
            null,
            '',
            given.session(
                new Map<Schema.SObjectField, Object>{
                    PW_Portal_Session__c.PW_Expires_At__c => Datetime.now().addMinutes(-1)
                }
            ),
            given.session(new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Revoked__c => true }),
            PW_Digest.randomUrlValue(),
            given.session(
                new Map<Schema.SObjectField, Object>{ PW_Portal_Session__c.PW_Kiosk_Device__c => given.retired.Id }
            ),
            given.personSession(PW_Identity.MODE_MAGIC_LINK),
            given.personSession(PW_Identity.MODE_LEAD)
        };
        List<String> operations = new List<String>{
            'searchRoster',
            'kioskCheckIn',
            'kioskCheckOut',
            'kioskWalkIn',
            'kioskScanTicket',
            'kioskEquipment'
        };
        List<RestResponse> answers = new List<RestResponse>();
        System.runAs(guest()) {
            for (Integer index = 0; index < sessions.size(); index++) {
                String operation = operations[Math.mod(index, operations.size())];
                Map<String, Object> body = new Map<String, Object>(bodies.get(operation));
                body.put('session', sessions[index]);
                answers.add(post(operation, body));
            }
        }
        for (RestResponse answer : answers) {
            Assert.areEqual(401, answer.statusCode, answer.responseBody.toString());
            Assert.areEqual('PW_Error_Not_Authorized', PW_RestTestSupport.labelOf(answer), 'Not authorized');
        }
        Assert.areEqual(
            'Confirmed',
            [SELECT PW_Status__c FROM PW_Assignment__c WHERE Id = :given.booking.Id WITH SYSTEM_MODE].PW_Status__c,
            'Nothing changed'
        );
    }
}
