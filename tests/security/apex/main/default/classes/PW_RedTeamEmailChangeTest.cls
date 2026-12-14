/**
 * Red team tests for the portal email change (A13, card IDN-008), run as the site guest user
 * through the real REST resource: a stolen portal session cannot move an account, or its sign-in
 * emails, to another address, and Email Taken cannot be used to list who volunteers. The live
 * versions are in tests/security/api/email-change.security.test.ts.
 *
 * Needs the PW_Volunteer_Portal site from the portal package. Records come from
 * PW_TestDataFactory.
 */
@IsTest(
    testFor='ApexClass:PW_PortalIdentityEmailChangeService, ApexClass:PW_PortalIdentityProfileService, ApexClass:PW_GuestPortalIdentityResource'
)
private class PW_RedTeamEmailChangeTest {
    private static final String GUEST_PROFILE = 'PW_Volunteer_Portal Profile';
    private static final String VICTIM_EMAIL = 'victim.volunteer@example.org';
    private static final String ATTACKER = 'attacker@example.net';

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
            rows.add(new Map<Schema.SObjectField, Object>{ Contact.Email => email, Contact.Phone => '555-0100' });
        }
        return PW_TestDataFactory.createContacts(rows);
    }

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

    private static Outbox useOutbox() {
        Outbox outbox = new Outbox();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', outbox);
        PW_MagicLinkService.portalUrlOverride = 'https://helpers.example.org/volunteer';
        return outbox;
    }

    private static RestResponse post(String operation, Map<String, Object> body) {
        PW_RestTestSupport.prepare('/portwood/v1/portal-identity/' + operation, body);
        RestContext.request.remoteAddress = '203.0.113.9';
        PW_GuestPortalIdentityResource.handle();
        return RestContext.response;
    }

    private static Map<String, Object> profileWith(String session, String email) {
        return new Map<String, Object>{
            'session' => session,
            'profile' => new Map<String, Object>{
                'firstName' => 'Vic',
                'lastName' => 'Tim',
                'email' => email,
                'phone' => '555-0100',
                'preferredLanguage' => 'en_US'
            }
        };
    }

    // Status, body, and headers, so two answers can be compared whole.
    private static String whole(RestResponse response) {
        return response.statusCode + ' ' + response.responseBody.toString() + ' ' + JSON.serialize(response.headers);
    }

    private static String emailOf(Id contactId) {
        return [SELECT Email FROM Contact WHERE Id = :contactId WITH SYSTEM_MODE].Email;
    }

    @IsTest
    static void aStolenSessionCannotMoveTheAccountToAnotherEmail() {
        Contact victim;
        String stolen;
        System.runAs(admin()) {
            victim = people(new List<String>{ VICTIM_EMAIL })[0];
            stolen = sessionFor(victim.Id);
        }
        Outbox outbox = useOutbox();
        RestResponse saved;
        System.runAs(siteGuest()) {
            Test.startTest();
            saved = post('saveMyProfile', profileWith(stolen, ATTACKER));
            Test.stopTest();
        }
        Assert.areEqual(200, saved.statusCode, 'The save itself is answered');
        Map<String, Object> answer = (Map<String, Object>) JSON.deserializeUntyped(saved.responseBody.toString());
        Assert.areEqual(VICTIM_EMAIL, answer.get('email'), 'The answer still shows the victim\'s email');
        Assert.areEqual(VICTIM_EMAIL, emailOf(victim.Id), 'A stolen session alone changed the email');
        Assert.areEqual(
            new List<String>{ 'PW_Address_Change_Approve to ' + VICTIM_EMAIL },
            outbox.sent,
            'Only the approve email goes out, and only to the current address'
        );
        String approveKey = outbox.links[0].substringAfter('#link=');
        Map<String, String> made = new Map<String, String>{
            'the session' => stolen,
            'the session digest' => PW_Digest.sha256Hex(stolen),
            'a digest of the email' => PW_Digest.sha256Hex(VICTIM_EMAIL),
            'a random key' => PW_Digest.randomUrlValue(),
            'the approve key, cut short' => approveKey.left(42)
        };
        Set<String> answers = new Set<String>();
        System.runAs(siteGuest()) {
            for (String name : made.keySet()) {
                answers.add(whole(post('confirmEmailChange', new Map<String, Object>{ 'linkKey' => made.get(name) })));
            }
            PW_PortalIdentityEmailChangeService.nowOverride = Datetime.now().addMinutes(31);
            answers.add(whole(post('confirmEmailChange', new Map<String, Object>{ 'linkKey' => approveKey })));
        }
        Assert.areEqual(1, answers.size(), 'Every key the attacker can make gets one answer: ' + answers);
        Assert.isTrue(
            new List<String>(answers)[0].contains('PW_Error_Idn_Link_Expired'),
            'And that answer is Link Expired'
        );
        Assert.areEqual(VICTIM_EMAIL, emailOf(victim.Id), '31 minutes later the email is still the victim\'s');
        Assert.areEqual(
            victim.Id,
            PW_IdentityResolver.resolve(stolen).contactId,
            'Nothing else about the victim changed'
        );
    }

    @IsTest
    static void anEmailChangeKeyNeverSignsAnyoneIn() {
        Contact victim;
        String session;
        System.runAs(admin()) {
            victim = people(new List<String>{ VICTIM_EMAIL })[0];
            session = sessionFor(victim.Id);
        }
        Outbox outbox = useOutbox();
        RestResponse traded;
        System.runAs(siteGuest()) {
            Test.startTest();
            post('saveMyProfile', profileWith(session, ATTACKER));
            Test.stopTest();
            traded = post(
                'exchangeLink',
                new Map<String, Object>{ 'linkKey' => outbox.links[0].substringAfter('#link=') }
            );
        }
        Assert.areNotEqual(200, traded.statusCode, 'An email change key is not a sign-in link');
        Assert.isFalse(traded.responseBody.toString().contains('"session"'), 'No session is handed out');
    }

    @IsTest
    static void emailTakenCannotListWhoVolunteers() {
        List<String> emails = new List<String>{ VICTIM_EMAIL };
        for (Integer index = 0; index < 6; index++) {
            emails.add('someone' + index + '@example.org');
        }
        List<Contact> everyone;
        String session;
        System.runAs(admin()) {
            everyone = people(emails);
            session = sessionFor(everyone[0].Id);
        }
        useOutbox();
        List<String> labels = new List<String>();
        RestResponse free;
        System.runAs(siteGuest()) {
            Test.startTest();
            for (Integer index = 1; index <= 6; index++) {
                labels.add(PW_RestTestSupport.labelOf(post('saveMyProfile', profileWith(session, emails[index]))));
            }
            free = post('saveMyProfile', profileWith(session, 'nobody.uses.this@example.net'));
            Test.stopTest();
        }
        Assert.areEqual(
            new List<String>{
                'PW_Error_Idn_Email_Taken',
                'PW_Error_Idn_Email_Taken',
                'PW_Error_Idn_Email_Taken',
                'PW_Error_Idn_Email_Taken',
                'PW_Error_Idn_Email_Taken',
                'PW_Error_Rate_Limited'
            },
            labels,
            'At most five Email Taken answers a day for one volunteer'
        );
        Assert.areEqual(
            'PW_Error_Rate_Limited',
            PW_RestTestSupport.labelOf(free),
            'Past the limit a free email answers the same as a taken one'
        );
        Assert.areEqual(VICTIM_EMAIL, emailOf(everyone[0].Id), 'The email never changed');
        String buckets = JSON.serialize([SELECT PW_Bucket_Digest__c FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE]);
        for (String email : emails) {
            Assert.isFalse(buckets.containsIgnoreCase(email), 'No rate-limit row holds an address');
        }
    }

    @IsTest
    static void confirmTakesTheKeyOnlyFromTheBodyAndAnswersEveryFailureAlike() {
        Contact victim;
        String session;
        System.runAs(admin()) {
            victim = people(new List<String>{ VICTIM_EMAIL })[0];
            session = sessionFor(victim.Id);
        }
        Outbox outbox = useOutbox();
        Set<String> answers = new Set<String>();
        System.runAs(siteGuest()) {
            Test.startTest();
            post('saveMyProfile', profileWith(session, ATTACKER));
            Test.stopTest();
            String approveKey = outbox.links[0].substringAfter('#link=');
            PW_RestTestSupport.prepare('/portwood/v1/portal-identity/confirmEmailChange', new Map<String, Object>());
            RestContext.request.addParameter('linkKey', approveKey);
            RestContext.request.addHeader('X-Link-Key', approveKey);
            PW_GuestPortalIdentityResource.handle();
            answers.add(whole(RestContext.response));
            for (String key : new List<String>{ '', approveKey + approveKey.left(22), PW_Digest.randomUrlValue() }) {
                answers.add(whole(post('confirmEmailChange', new Map<String, Object>{ 'linkKey' => key })));
            }
            Assert.isTrue(
                whole(post('confirmEmailChange', new Map<String, Object>{ 'linkKey' => approveKey }))
                    .startsWith('200 '),
                'The same key in the body works'
            );
            answers.add(whole(post('confirmEmailChange', new Map<String, Object>{ 'linkKey' => approveKey })));
        }
        Assert.areEqual(
            1,
            answers.size(),
            'A key outside the body, and a used key, answer like any failure: ' + answers
        );
        Assert.isFalse(new List<String>(answers)[0].containsIgnoreCase('example'), 'The answer names no address');
        Assert.isFalse(new List<String>(answers)[0].contains(victim.Id), 'Or Contact');
    }

    /**
     * Stands in for Messaging and notes who each email went to, and the links it carried.
     */
    private class Outbox implements PW_IMessagingSendsService {
        final List<String> sent = new List<String>();
        final List<String> links = new List<String>();

        /**
         * Notes each send.
         * @param sends the sends
         * @return an empty result per send
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            List<PW_RecordResultDto> answers = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                sent.add(send.templateKey + ' to ' + send.emailAddress);
                for (String value : send.mergeValues.values()) {
                    if (value.contains('#link=')) {
                        links.add(value);
                    }
                }
                answers.add(new PW_RecordResultDto());
            }
            return answers;
        }

        /**
         * Not used here.
         * @param asOf unused
         * @return 0
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }
}
