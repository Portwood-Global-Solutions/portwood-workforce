/**
 * Tests for the Flow action PW_CheckEligibilityAction.
 */
@IsTest(testFor='ApexClass:PW_CheckEligibilityAction')
private class PW_CheckEligibilityActionTest {
    private static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    private static PW_CheckEligibilityAction.Request request(Id contactId, Id shiftId) {
        PW_CheckEligibilityAction.Request request = new PW_CheckEligibilityAction.Request();
        request.contactId = contactId;
        request.shiftId = shiftId;
        return request;
    }

    @IsTest
    static void answersEachRequestInPlainWords() {
        PW_Shift__c open = PW_TestDataFactoryScheduling.shift().insertOne();
        Contact ana = PW_TestDataFactory.contact().withVolunteerStatus('Active').insertOne();
        Contact dee = PW_TestDataFactory.contact().withVolunteerStatus('Do Not Place').insertOne();
        PW_EligibilityChecksService.checksOverride = new List<PW_Eligibility_Check__mdt>{
            new PW_Eligibility_Check__mdt(
                DeveloperName = 'PW_Volunteer_Status',
                PW_Check_Class__c = 'PW_StatusEligibilityCheck',
                PW_Order__c = 5,
                PW_Applies_To__c = 'All',
                PW_Blocking__c = true,
                PW_Active__c = true
            )
        };
        System.runAs(runner()) {
            List<PW_CheckEligibilityAction.Result> results = PW_CheckEligibilityAction.check(
                new List<PW_CheckEligibilityAction.Request>{ request(ana.Id, open.Id), request(dee.Id, open.Id) }
            );
            Assert.areEqual(2, results.size(), 'One answer per request');
            Assert.isTrue(results[0].eligible, 'Ana may take the shift');
            Assert.isFalse(results[1].eligible, 'Dee may not');
            Assert.areEqual(new List<String>{ 'DoNotPlace' }, results[1].reasonCodes, 'The reason code');
            Assert.areEqual(
                System.Label.get('', 'PW_Elg_Reason_Do_Not_Place'),
                results[1].message,
                'The reason in plain words'
            );
            Assert.isNull(results[1].errorKey, 'No error');
        }
    }

    @IsTest
    static void aRefusedCallAnswersEveryRequestWithTheError() {
        PW_Shift__c gone = PW_TestDataFactoryScheduling.shift().insertOne();
        Contact ana = PW_TestDataFactory.contact().insertOne();
        Database.delete(gone.Id, AccessLevel.SYSTEM_MODE);
        System.runAs(runner()) {
            PW_CheckEligibilityAction.Result result = PW_CheckEligibilityAction.check(
                new List<PW_CheckEligibilityAction.Request>{ request(ana.Id, gone.Id) }
            )[0];
            Assert.isFalse(result.eligible, 'Not eligible when the check cannot run');
            Assert.areEqual('PW_Error_Elg_Unknown_Shift', result.errorKey, 'The error label key');
            Assert.areEqual(
                System.Label.get('', 'PW_Error_Elg_Unknown_Shift'),
                result.message,
                'The error in plain words'
            );
        }
    }

    @IsTest
    static void aReasonWithoutALabelShowsItsCode() {
        System.runAs(runner()) {
            Assert.areEqual(
                'LocalReason',
                PW_CheckEligibilityAction.wordsFor('LocalReason'),
                'An unknown code shows as is'
            );
            Assert.areEqual(
                System.Label.get('', 'PW_Elg_Reason_Background_Check_Not_Clear'),
                PW_CheckEligibilityAction.wordsFor('BackgroundCheckNotClear'),
                'Multi-word codes find their label'
            );
        }
    }
}
