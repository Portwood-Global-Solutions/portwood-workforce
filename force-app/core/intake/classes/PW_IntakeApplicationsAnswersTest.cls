/**
 * Tests for PW_IntakeApplicationsAnswers: each answer type is checked against its question, mapped
 * answers are converted to the Contact field's type, and a user who may not create a field fills
 * nothing. The questions live only in memory, so no records are written.
 */
@IsTest(testFor='ApexClass:PW_IntakeApplicationsAnswers')
private class PW_IntakeApplicationsAnswersTest {
    @IsTest
    static void eachAnswerTypeIsChecked() {
        Map<String, Boolean> results = new Map<String, Boolean>();
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            results.put('number ok', fits('Number', null, '12.5'));
            results.put('number bad', fits('Number', null, 'twelve'));
            results.put('checkbox ok', fits('Checkbox', null, 'true'));
            results.put('checkbox bad', fits('Checkbox', null, 'yes'));
            results.put('email ok', fits('Email', null, 'ava.reed@example.org'));
            results.put('email bad', fits('Email', null, 'not an email'));
            results.put('date bad', fits('Date', null, '2026-13-45'));
            results.put('pick ok', fits('Picklist', 'Red\nBlue', 'Blue'));
            results.put('pick bad', fits('Picklist', 'Red\nBlue', 'Green'));
            results.put('multi twice', fits('Multi-Select', 'Red\nBlue', 'Red;Red'));
            results.put('text', fits('Text', null, 'Anything'));
        }
        Assert.isTrue(results.get('number ok'), 'A number fits');
        Assert.isFalse(results.get('number bad'), 'Words are not a number');
        Assert.isTrue(results.get('checkbox ok'), 'true fits a checkbox');
        Assert.isFalse(results.get('checkbox bad'), 'Only true or false fit a checkbox');
        Assert.isTrue(results.get('email ok'), 'An email fits');
        Assert.isFalse(results.get('email bad'), 'Not an email');
        Assert.isFalse(results.get('date bad'), 'Not a real date');
        Assert.isTrue(results.get('pick ok'), 'A listed choice fits');
        Assert.isFalse(results.get('pick bad'), 'An unlisted choice does not fit');
        Assert.isFalse(results.get('multi twice'), 'A choice picked twice does not fit');
        Assert.isTrue(results.get('text'), 'Free text fits');
    }

    @IsTest
    static void mappedAnswersTakeTheFieldsType() {
        Contact created;
        System.runAs(PW_IntakeApplicationsTestData.coordinator()) {
            created = fill(
                AccessLevel.SYSTEM_MODE,
                new Map<String, String>{
                    'MailingCity' => 'Springfield',
                    'PW_Email_Opt_In__c' => 'true',
                    'PW_Age_Range__c' => '18 to 24',
                    'PW_Gender__c' => 'Not a listed value'
                }
            );
        }
        Assert.areEqual('Springfield', created.MailingCity, 'Text is copied');
        Assert.isTrue(created.PW_Email_Opt_In__c, 'A checkbox is copied');
        Assert.areEqual('18 to 24', created.PW_Age_Range__c, 'An active picklist value is copied');
        Assert.isNull(created.PW_Gender__c, 'A value the picklist does not have is not copied');
    }

    @IsTest
    static void aFieldTheUserMayNotCreateIsLeftEmpty() {
        Contact created;
        System.runAs(PW_IntakeApplicationsTestData.guest()) {
            created = fill(AccessLevel.USER_MODE, new Map<String, String>{ 'MailingCity' => 'Springfield' });
        }
        Assert.isNull(created.MailingCity, 'Nothing is copied to a field the user may not create');
    }

    private static Boolean fits(String type, String options, String value) {
        PW_Form_Question__c question = new PW_Form_Question__c(PW_Answer_Type__c = type, PW_Options__c = options);
        return PW_IntakeApplicationsAnswers.fits(question, PW_IntakeApplicationsTestData.answer(null, value));
    }

    private static Contact fill(AccessLevel mode, Map<String, String> valueByField) {
        PW_IntakeApplicationsAnswers answers = new PW_IntakeApplicationsAnswers(mode);
        Contact created = new Contact(LastName = 'Reed');
        for (String fieldName : valueByField.keySet()) {
            PW_Form_Question__c question = new PW_Form_Question__c(PW_Maps_To_Field__c = fieldName);
            answers.fill(created, question, PW_IntakeApplicationsTestData.answer(null, valueByField.get(fieldName)));
        }
        return created;
    }
}
