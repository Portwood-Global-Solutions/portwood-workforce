/**
 * Tests PW_IntakeApplicationsNewPerson against the org's real duplicate rules (A41, RT-30): an
 * Alert rule's near match saves and is reported, a refused save names the Contacts the rule
 * matched, and any other failure comes back as its status code only. What a rule answers depends
 * on whether the org has an active duplicate rule on Contact, so each check reads that first.
 */
@IsTest(testFor='ApexClass:PW_IntakeApplicationsNewPerson')
private class PW_IntakeNewPersonTest {
    private static Boolean contactRuleActive() {
        return [SELECT COUNT() FROM DuplicateRule WHERE SobjectType = 'Contact' AND IsActive = TRUE] > 0;
    }

    private static Contact nearMatch() {
        return new Contact(FirstName = 'Ava', LastName = 'Reed', Email = 'ava.reed@example.org', Phone = '555-0100');
    }

    @IsTest
    static void aNearMatchSavesAndIsReportedWhenARuleIsActive() {
        PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', '555-0100');
        Boolean active = contactRuleActive();
        Contact near = nearMatch();
        PW_IntakeApplicationsNewPerson.Result result;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            result = PW_IntakeApplicationsNewPerson.save(near, AccessLevel.SYSTEM_MODE);
        }
        Assert.isTrue(result.saved, 'Saved past an Alert rule');
        Assert.isNotNull(near.Id, 'The new Contact has its Id');
        Assert.areEqual(active, result.duplicate, 'Reported as a duplicate exactly when a rule is active');
        Assert.isNull(result.statusCode, 'No error');
    }

    @IsTest
    static void aRefusedSaveNamesTheContactsTheRuleMatched() {
        Contact ava = PW_IntakeApplicationsTestData.person('Ava Reed', 'ava.reed@example.org', '555-0100');
        Boolean active = contactRuleActive();
        PW_IntakeApplicationsNewPerson.allowAlerts = false;
        PW_IntakeApplicationsNewPerson.Result result;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            result = PW_IntakeApplicationsNewPerson.save(nearMatch(), AccessLevel.SYSTEM_MODE);
        }
        Assert.areEqual(!active, result.saved, 'Refused exactly when a rule is active');
        Assert.areEqual(active, result.duplicate, 'As a duplicate');
        Assert.areEqual(active ? new List<Id>{ ava.Id } : new List<Id>(), result.matchedIds, 'Naming Ava');
        Assert.isNull(result.statusCode, 'A duplicate is not another failure');
        if (active) {
            Assert.areEqual(ava.Id, PW_IntakeApplicationsNewPerson.blockedMatch(result), 'The oldest match');
        }
    }

    @IsTest
    static void anyOtherFailureIsItsStatusCodeOnly() {
        PW_IntakeApplicationsNewPerson.Result result;
        Exception refused;
        Exception dmlFailure;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            result = PW_IntakeApplicationsNewPerson.save(
                new Contact(FirstName = 'Zed', Email = 'zed@example.org'),
                AccessLevel.SYSTEM_MODE
            );
            try {
                PW_IntakeApplicationsNewPerson.blockedMatch(result);
            } catch (PW_IntakeApplicationsNewPerson.SaveFailedException failure) {
                refused = failure;
            }
            try {
                PW_IntakeApplicationsSystem.insertApplication(new PW_Application__c(PW_Status__c = 'Submitted'));
            } catch (DmlException failure) {
                dmlFailure = failure;
            }
        }
        Assert.isFalse(result.saved, 'No last name');
        Assert.areEqual('REQUIRED_FIELD_MISSING', result.statusCode, 'The status code');
        Assert.areEqual('REQUIRED_FIELD_MISSING', PW_IntakeApplicationsNewPerson.statusOf(refused), 'Carried as is');
        Assert.areEqual(
            String.valueOf(((DmlException) dmlFailure).getDmlType(0)),
            PW_IntakeApplicationsNewPerson.statusOf(dmlFailure),
            'A DML error is its status code, never its message'
        );
        Assert.areEqual(
            'System.NullPointerException',
            PW_IntakeApplicationsNewPerson.statusOf(new NullPointerException()),
            'Anything else is its type, never its message'
        );
    }

    @IsTest
    static void anOrgWithNoMatchFindsNone() {
        Boolean matched;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            matched = PW_IntakeApplicationsNewPerson.rulesMatch(
                new Contact(FirstName = 'Una', LastName = 'Known', Email = 'una@example.org')
            );
        }
        Assert.isFalse(matched, 'Nobody like Una');
    }

    @IsTest
    static void aFailureIsDescribedByItsTypeAndStatusOnly() {
        List<String> described = new List<String>();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            described.add(
                PW_IntakeApplicationsNewPerson.describe(
                    new PW_IntakeApplicationsNewPerson.SaveFailedException(PW_IntakeApplicationsFiles.FILE_NOT_LINKED)
                )
            );
            described.add(PW_IntakeApplicationsNewPerson.describe(new NullPointerException()));
        }
        Assert.areEqual(
            'PW_IntakeApplicationsNewPerson.SaveFailedException FILE_NOT_LINKED',
            described[0],
            'The type, then the status code'
        );
        Assert.areEqual('System.NullPointerException', described[1], 'Once when the type is all there is');
    }
}
