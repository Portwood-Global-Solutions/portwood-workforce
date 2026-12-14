/**
 * Tests for PW_RecordBackgroundCheckResultAction: the Flow action stores a result through the
 * Checks service for a holder of the PW_Provider_Intake custom permission, refuses everyone else,
 * passes results on 200 at a time, and turns a refused batch into one outcome per result.
 */
@IsTest(testFor='ApexClass:PW_RecordBackgroundCheckResultAction')
private class PW_RecordBackgroundCheckResultActionTest {
    private static final List<Integer> BATCH_SIZES = new List<Integer>();
    private static Boolean refuse = false;

    // An admin holds the PW_Provider_Intake custom permission.
    private static User runner() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Admin' });
    }

    private static PW_RecordBackgroundCheckResultAction.Request clear(String key, Id checkId) {
        PW_RecordBackgroundCheckResultAction.Request request = new PW_RecordBackgroundCheckResultAction.Request();
        request.requestKey = key;
        request.checkId = checkId;
        request.status = 'Clear';
        request.completedOn = Date.today();
        request.expiresOn = Date.today().addYears(2);
        request.providerReference = 'DEMO-BC-0001';
        return request;
    }

    @IsTest
    static void storesAResultFromAFlow() {
        User officer = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Safety_Officer' }
        );
        PW_Background_Check__c check;
        // A Requested check is saved as Portwood code saves it: with PW_ProviderSlotsGuard on.
        PW_ProviderSlotsGuard.turnOn();
        System.runAs(officer) {
            check = PW_TestDataFactoryProviderSlots.backgroundCheck()
                .insertRows(
                    new List<Map<SObjectField, Object>>{
                        new Map<SObjectField, Object>{
                            PW_Background_Check__c.PW_Status__c => 'Requested',
                            PW_Background_Check__c.PW_Request_Id__c => 'flow-key'
                        }
                    }
                )[0];
        }
        PW_ProviderSlotsGuard.turnOff();
        List<PW_RecordBackgroundCheckResultAction.Result> outcomes;
        System.runAs(runner()) {
            outcomes = PW_RecordBackgroundCheckResultAction.record(
                new List<PW_RecordBackgroundCheckResultAction.Request>{
                    clear('flow-key', check.Id),
                    clear('nope', null)
                }
            );
        }
        Assert.isTrue(outcomes[0].success, 'Stored');
        Assert.areEqual(check.Id, outcomes[0].recordId, 'On its check');
        Assert.isFalse(outcomes[1].success, 'An unknown request is refused');
        Assert.areEqual('PW_Error_Prv_Unknown_Request', outcomes[1].errorKey, 'With its reason');
        Assert.areEqual(
            'DEMO-BC-0001',
            [SELECT PW_Provider_Ref__c FROM PW_Background_Check__c WHERE Id = :check.Id WITH SYSTEM_MODE]
            .PW_Provider_Ref__c,
            'Provider Reference stored'
        );
    }

    @IsTest
    static void passesResultsOnTwoHundredAtATime() {
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsChecksService', new ChecksDouble());
        List<PW_RecordBackgroundCheckResultAction.Request> requests = new List<PW_RecordBackgroundCheckResultAction.Request>();
        for (Integer i = 0; i < 201; i++) {
            requests.add(clear('key-' + i, null));
        }
        List<PW_RecordBackgroundCheckResultAction.Result> outcomes;
        System.runAs(runner()) {
            outcomes = PW_RecordBackgroundCheckResultAction.record(requests);
        }
        Assert.areEqual(new List<Integer>{ 200, 1 }, BATCH_SIZES, 'Two calls: 200, then 1');
        Assert.areEqual(201, outcomes.size(), 'One outcome per result');
        Assert.isTrue(outcomes[200].success, 'Every result answered');
    }

    @IsTest
    static void aRefusedBatchAnswersEveryResult() {
        refuse = true;
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsChecksService', new ChecksDouble());
        List<PW_RecordBackgroundCheckResultAction.Result> outcomes;
        System.runAs(runner()) {
            outcomes = PW_RecordBackgroundCheckResultAction.record(
                new List<PW_RecordBackgroundCheckResultAction.Request>{ clear('a', null), clear('b', null) }
            );
        }
        Assert.areEqual(2, outcomes.size(), 'Both answered');
        Assert.isFalse(outcomes[1].success, 'Refused');
        Assert.areEqual('PW_Error_Too_Many', outcomes[1].errorKey, 'With the service reason');
    }

    @IsTest
    static void aUserWithoutTheIntakePermissionIsRefused() {
        PW_ServiceRegistry.setOverride('PW_ProviderSlotsChecksService', new ChecksDouble());
        User officer = PW_TestDataFactory.createUser(
            'Minimum Access - Salesforce',
            new List<String>{ 'PW_Safety_Officer' }
        );
        Id checkId = PW_TestDataFactoryProviderSlots.backgroundCheck().insertMany(1)[0].Id;
        List<PW_RecordBackgroundCheckResultAction.Result> outcomes;
        System.runAs(officer) {
            outcomes = PW_RecordBackgroundCheckResultAction.record(
                new List<PW_RecordBackgroundCheckResultAction.Request>{ clear('a', checkId), clear('b', null) }
            );
        }
        Assert.areEqual(2, outcomes.size(), 'Both answered');
        Assert.isFalse(outcomes[0].success || outcomes[1].success, 'Both refused');
        Assert.areEqual(PW_Exception.LABEL_NOT_AUTHORIZED, outcomes[0].errorKey, 'Not authorized');
        Assert.areEqual(checkId, outcomes[0].recordId, 'Named by the check it asked for');
        Assert.isTrue(BATCH_SIZES.isEmpty(), 'The service was never called');
    }

    /** The Checks part, faked: records each batch size and answers success, or refuses. */
    private class ChecksDouble implements PW_IProviderSlotsChecksService {
        /**
         * Records the batch size and stores every result, or refuses the batch.
         * @param results the results
         * @return one success per result
         */
        public List<PW_RecordResultDto> recordBackgroundCheckResults(List<PW_BackgroundCheckResultDto> results) {
            if (refuse) {
                throw PW_Exception.validation('PW_Error_Too_Many', 'Refused');
            }
            BATCH_SIZES.add(results.size());
            List<PW_RecordResultDto> rows = new List<PW_RecordResultDto>();
            for (PW_BackgroundCheckResultDto result : results) {
                PW_RecordResultDto row = new PW_RecordResultDto();
                row.success = true;
                rows.add(row);
            }
            return rows;
        }

        /**
         * Not used by the action.
         * @param request the request
         * @return nothing
         */
        public List<PW_ProviderRequestResultDto> requestBackgroundChecks(PW_BackgroundCheckRequestDto request) {
            return null;
        }

        /**
         * Not used by the action.
         * @param statuses the statuses
         * @return nothing
         */
        public List<PW_BackgroundCheckViewDto> listBackgroundChecks(List<String> statuses) {
            return null;
        }

        /**
         * Not used by the action.
         * @param review the review
         * @return nothing
         */
        public PW_BackgroundCheckViewDto reviewBackgroundCheck(PW_CheckReviewDto review) {
            return null;
        }
    }
}
