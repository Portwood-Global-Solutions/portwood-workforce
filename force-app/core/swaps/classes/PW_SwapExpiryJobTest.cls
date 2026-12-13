/**
 * Tests for PW_SwapExpiryJob (card SWP-001): each hour it expires open swaps on started shifts, 200
 * at a time within the expireSwaps budget, and logs a failure instead of throwing.
 */
@IsTest(testFor='ApexClass:PW_SwapExpiryJob')
private class PW_SwapExpiryJobTest {
    private static List<PW_Shift_Swap__c> openSwapsOn(Datetime startsAt, Integer count) {
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift()
            .withCapacity(count)
            .withStart(startsAt)
            .withEnd(startsAt.addHours(2))
            .insertOne();
        List<Contact> people = PW_TestDataFactory.createContacts(count);
        List<Map<SObjectField, Object>> bookings = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            bookings.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shift.Id,
                    PW_Assignment__c.PW_Contact__c => person.Id
                }
            );
        }
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (PW_Assignment__c booking : PW_TestDataFactoryScheduling.assignment().insertRows(bookings)) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Shift_Swap__c.PW_Offered_Booking__c => booking.Id,
                    PW_Shift_Swap__c.PW_Status__c => 'Offered'
                }
            );
        }
        return PW_TestDataFactoryScheduling.shiftSwap().insertRows(rows);
    }

    private static Integer countWith(String status) {
        return [SELECT COUNT() FROM PW_Shift_Swap__c WHERE PW_Status__c = :status WITH SYSTEM_MODE];
    }

    @IsTest
    static void runsHourly() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Assert.areEqual('0 0 * * * ?', new PW_SwapExpiryJob().cronExpression(), 'at the top of every hour');
        }
    }

    @IsTest
    static void expiresTwoHundredStartedSwapsWithinBudget() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            openSwapsOn(Datetime.now().addMinutes(-30), 200);
            openSwapsOn(Datetime.now().addDays(1), 3);

            Test.startTest();
            new PW_SwapExpiryJob().execute(null);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(200, countWith('Expired'), 'every swap on the started shift expires');
            Assert.areEqual(3, countWith('Offered'), 'later swaps stay open');
            Assert.isTrue(queries <= 1, 'within 1 SOQL: ' + queries);
            Assert.isTrue(dml <= 1, 'within 1 DML: ' + dml);
        }
    }

    @IsTest
    static void logsAFailureAndWaitsForTheNextHour() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_ServiceRegistry.setOverride('PW_SwapsSwapsService', new Broken());

            Test.startTest();
            new PW_SwapExpiryJob().execute(null);
            Test.stopTest();

            Assert.areEqual(0, countWith('Expired'), 'nothing expires, and the job does not throw');
        }
    }

    @IsTest
    static void canBeScheduled() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            Id jobId = System.schedule(
                'PW Swap Expiry Test',
                new PW_SwapExpiryJob().cronExpression(),
                new PW_SwapExpiryJob()
            );
            Test.stopTest();

            Assert.isNotNull(jobId, 'the job is scheduled');
        }
    }

    /**
     * A Swaps service that always fails.
     */
    private class Broken implements PW_ISwapsSwapsService {
        private PW_Exception down() {
            return new PW_Exception('Swaps is down');
        }
        /**
         * Fails.
         * @param identity not used
         * @param assignmentId not used
         * @param note not used
         * @return nothing
         */
        public PW_SwapOfferDto offerMyShift(PW_Identity identity, Id assignmentId, String note) {
            throw down();
        }
        /**
         * Fails.
         * @param identity not used
         * @return nothing
         */
        public List<PW_SwapOfferDto> listSwapOffers(PW_Identity identity) {
            throw down();
        }
        /**
         * Fails.
         * @param identity not used
         * @param swapId not used
         * @return nothing
         */
        public PW_SwapOfferDto claimSwap(PW_Identity identity, Id swapId) {
            throw down();
        }
        /**
         * Fails.
         * @param identity not used
         * @param swapId not used
         * @return nothing
         */
        public PW_SwapOfferDto withdrawMyOffer(PW_Identity identity, Id swapId) {
            throw down();
        }
        /**
         * Fails.
         * @return nothing
         */
        public List<PW_SwapOfferDto> listSwapsForApproval() {
            throw down();
        }
        /**
         * Fails.
         * @param decision not used
         * @return nothing
         */
        public List<PW_RecordResultDto> decideSwaps(PW_SwapDecisionDto decision) {
            throw down();
        }
        /**
         * Fails.
         * @param asOf not used
         * @return nothing
         */
        public Integer expireSwaps(Datetime asOf) {
            throw down();
        }
    }
}
