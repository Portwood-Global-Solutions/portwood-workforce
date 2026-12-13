/**
 * Tests for PW_SignInLimits as a guesser meets them (IDN-009, red team note R8): how many codes
 * one address can have compared in a day, and that a code of any form but 8 digits counts and
 * costs like a wrong code. Each limit on its own is tested in PW_MagicLinkServiceTest and
 * PW_MagicLinkServiceAbuseTest.
 */
@IsTest(testFor='ApexClass:PW_SignInLimits, ApexClass:PW_MagicLinkService')
private class PW_SignInLimitsTest {
    private static final String LIVE_CODE = '24681357';

    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    /**
     * Opens a challenge for each Contact, with LIVE_CODE as its code, stored as requestLink stores one.
     * @param people the Contacts
     */
    private static void openCodes(List<Contact> people) {
        List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
        for (Contact person : people) {
            String emailDigest = PW_Digest.sha256Hex(PW_Digest.normalizeEmail(person.Email));
            rows.add(
                new Map<Schema.SObjectField, Object>{
                    PW_Login_Challenge__c.PW_Contact__c => person.Id,
                    PW_Login_Challenge__c.PW_Email_Digest__c => emailDigest,
                    PW_Login_Challenge__c.PW_Otp_Digest__c => PW_LoginChallengeDomain.codeDigest(emailDigest, LIVE_CODE)
                }
            );
        }
        PW_TestDataFactory.createLoginChallenges(rows);
    }

    /**
     * One window of wrong codes for an address, with a fresh code each time one locks; then every
     * rate-limit window is moved 16 minutes into the past, as if the window had ended.
     * @param person the address's Contact
     * @param window the window's number, to keep each guess different
     * @return how many checks the limits refused
     */
    private static Integer guessOneWindow(Contact person, Integer window) {
        Integer refused = 0;
        for (Integer i = 0; i < PW_MagicLinkService.CODE_CHECKS_PER_WINDOW; i++) {
            if (Math.mod(i, PW_MagicLinkService.MAX_CODE_ATTEMPTS) == 0) {
                openCodes(new List<Contact>{ person });
            }
            try {
                PW_MagicLinkService.exchangeCode(person.Email, String.valueOf(10000000 + window * 100 + i), null);
            } catch (PW_Exception.RateLimitedException e) {
                refused++;
            }
        }
        List<PW_Rate_Limit_Bucket__c> buckets = [SELECT Id FROM PW_Rate_Limit_Bucket__c WITH SYSTEM_MODE LIMIT 1000];
        for (PW_Rate_Limit_Bucket__c bucket : buckets) {
            bucket.PW_Window_Start__c = Datetime.now().addMinutes(-16);
        }
        update as system buckets;
        return refused;
    }

    /**
     * Checks a code from a network of its own and describes the answer and the database work.
     * @param person the address's Contact
     * @param code the code to check
     * @param network the last part of the network's IPv4 address
     * @return the answer, with the queries, writes, and rows it took
     */
    private static String costOf(Contact person, String code, Integer network) {
        RestContext.request.remoteAddress = '198.51.100.' + network;
        Integer queries = Limits.getQueries();
        Integer writes = Limits.getDmlStatements();
        Integer rows = Limits.getDmlRows();
        String answer = JSON.serialize(PW_MagicLinkService.exchangeCode(person.Email, code, null));
        return answer +
            ' after ' +
            (Limits.getQueries() - queries) +
            ' queries, ' +
            (Limits.getDmlStatements() - writes) +
            ' writes, ' +
            (Limits.getDmlRows() - rows) +
            ' rows';
    }

    @IsTest
    static void oneAddressHasAtMost1200CodesComparedADay() {
        // As if the address could be sent any number of emails, and every check its limits let
        // through is a guess: with 100,000,000 codes, 1,200 a day is at most a 1 in 83,333 chance.
        Integer refused = 0;
        System.runAs(runner()) {
            Contact person = PW_TestDataFactory.createContacts(1)[0];
            refused += guessOneWindow(person, 0) + guessOneWindow(person, 1);
            Test.startTest();
            refused += guessOneWindow(person, 2) + guessOneWindow(person, 3);
            Test.stopTest();
        }
        Integer compared = ((Decimal) [SELECT SUM(PW_Attempts__c) tries FROM PW_Login_Challenge__c WITH SYSTEM_MODE][0]
                .get('tries'))
            .intValue();
        Assert.areEqual(PW_MagicLinkService.CODE_CHECKS_PER_DAY, compared, 'The address\'s checks a day stop it');
        Assert.areEqual(
            4 * PW_MagicLinkService.CODE_CHECKS_PER_WINDOW - compared,
            refused,
            'Every check past them is refused'
        );
        Assert.isTrue(
            compared <= 1200 && Math.pow(10, PW_MagicLinkService.CODE_DIGITS) / compared >= 83333,
            compared + ' codes compared for one address in a day'
        );
    }

    @IsTest
    static void aCodeThatIsNotEightDigitsCountsAndCostsLikeAWrongCode() {
        // Each address has a live code and checks from a network of its own, after a first check
        // that makes the org's rows, so only the form of the code differs.
        List<String> codes = new List<String>{ '87654321', '876543', '876543210', '8765432x', '8765 4321', '' };
        List<String> costs = new List<String>();
        System.runAs(runner()) {
            List<Contact> people = PW_TestDataFactory.createContacts(codes.size() + 1);
            openCodes(people);
            RestContext.request = new RestRequest();
            costOf(people[codes.size()], codes[0], 1);
            for (Integer i = 0; i < codes.size(); i++) {
                costs.add(costOf(people[i], codes[i], i + 2));
            }
        }
        Assert.areEqual(
            1,
            new Set<String>(costs).size(),
            'Each is answered and handled alike:\n' + String.join(costs, '\n')
        );
        Assert.areEqual(
            codes.size() + 1,
            [SELECT COUNT() FROM PW_Login_Challenge__c WHERE PW_Attempts__c = 1 WITH SYSTEM_MODE],
            'Each uses up one try on its address\'s code'
        );
        Decimal orgWrongCodes = (Decimal) [
                SELECT SUM(PW_Count__c) total
                FROM PW_Rate_Limit_Bucket__c
                WHERE PW_Bucket_Digest__c IN :PW_SharedLimit.digests(PW_SignInLimits.ORG_WRONG_CODES_KEY)
                WITH SYSTEM_MODE
            ][0]
            .get('total');
        Assert.areEqual(codes.size() + 1, orgWrongCodes.intValue(), 'Each counts as a wrong code across the org');
    }
}
