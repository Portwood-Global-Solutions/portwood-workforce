/**
 * Tests for the staff side of PW_SwapsSwapsService (card SWP-001): the approval list, approving and
 * declining in user mode up to 200 at a time, expiring swaps, and the emails after each change.
 */
@IsTest(
    testFor='ApexClass:PW_SwapsSwapsService, ApexClass:PW_SwapDecisions, ApexClass:PW_SwapMoves, ApexClass:PW_SwapNotices, ApexClass:PW_SwapsSwapsSelector'
)
private class PW_SwapsStaffServiceTest {
    private static PW_SwapsTestSupport.Doubles doubles = PW_SwapsTestSupport.doubles;

    private static String failure(PW_SwapDecisionDto decision) {
        try {
            PW_SwapsTestSupport.service().decideSwaps(decision);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_SwapDecisionDto decision(List<Id> swapIds, String outcome, String note) {
        return PW_SwapsTestSupport.decision(swapIds, outcome, note);
    }

    private static PW_Shift__c laterShift() {
        return PW_SwapsTestSupport.shift(Datetime.now().addDays(2));
    }

    private static PW_Shift_Swap__c claimedSwap(Id shiftId, Contact offerer, Contact claimant) {
        PW_Assignment__c booking = PW_SwapsTestSupport.book(shiftId, offerer, 'Confirmed');
        return PW_SwapsTestSupport.swapOn(booking, 'Claimed', claimant.Id);
    }

    @IsTest
    static void coordinatorsSeeClaimedSwapsAndDecideThem() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            List<Contact> crowd = PW_SwapsTestSupport.people(4);
            PW_Shift__c target = laterShift();
            PW_Shift_Swap__c toApprove = claimedSwap(target.Id, crowd[0], crowd[2]);
            PW_Shift_Swap__c toDecline = claimedSwap(target.Id, crowd[1], crowd[3]);
            PW_SwapsTestSupport.swapOn(PW_SwapsTestSupport.book(target.Id, crowd[2], 'Cancelled'), 'Offered', null);

            Test.startTest();
            List<PW_SwapOfferDto> waiting = PW_SwapsTestSupport.service().listSwapsForApproval();
            Integer listQueries = Limits.getQueries();
            PW_RecordResultDto approved = PW_SwapsTestSupport.service()
                .decideSwaps(decision(new List<Id>{ toApprove.Id }, 'Approved', 'Thanks'))[0];
            PW_RecordResultDto declined = PW_SwapsTestSupport.service()
                .decideSwaps(decision(new List<Id>{ toDecline.Id }, 'Declined', 'We need you'))[0];
            Test.stopTest();

            Assert.areEqual(2, waiting.size(), 'the two claimed swaps wait');
            Assert.areEqual('Person 2', waiting[0].claimedByName, 'with who claimed them');
            Assert.isTrue(listQueries <= 2, 'within 2 SOQL: ' + listQueries);
            Assert.isTrue(approved.success && declined.success, 'both decisions are saved');
            Assert.areEqual(
                UserInfo.getUserId(),
                PW_SwapsTestSupport.reread(toApprove.Id).PW_Approved_By__c,
                'approver'
            );
            Assert.areEqual('Declined', PW_SwapsTestSupport.reread(toDecline.Id).PW_Status__c, 'the other is declined');
            List<PW_Assignment__c> rows = PW_SwapsTestSupport.bookingsOn(target.Id);
            Assert.areEqual('Cancelled', rows[0].PW_Status__c, 'Ana gave her spot away');
            Assert.areEqual('Confirmed', rows[1].PW_Status__c, 'Ben keeps his');
            Assert.areEqual(crowd[2].Id, rows[3].PW_Contact__c, 'Cal has Ana\'s spot');
            Assert.areEqual(3, doubles.sent.size(), 'two approval emails and one decline');
            Assert.areEqual('PW_Swap_Approved', doubles.sent[0].templateKey, 'Ana and Cal hear yes');
            Assert.areEqual('Thanks', doubles.sent[0].mergeValues.get('note'), 'with the note');
            Assert.areEqual('PW_Swap_Declined', doubles.sent[2].templateKey, 'Dee hears no');
            Assert.areEqual(crowd[3].Id, doubles.sent[2].contactId, 'sent to Dee');
            Assert.areEqual('We need you', doubles.sent[2].mergeValues.get('note'), 'with the note');
        }
    }

    @IsTest
    static void decideAnswersPerSwapAndRefusesBadInput() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            List<Contact> crowd = PW_SwapsTestSupport.people(3);
            PW_Shift__c target = laterShift();
            PW_Shift_Swap__c open = PW_SwapsTestSupport.swapOn(
                PW_SwapsTestSupport.book(target.Id, crowd[0], 'Confirmed'),
                'Offered',
                null
            );
            PW_Shift_Swap__c blocked = claimedSwap(target.Id, crowd[1], crowd[2]);
            doubles.blockPerson(crowd[2].Id);
            List<Id> tooMany = new List<Id>();
            for (Integer i = 0; i < 201; i++) {
                tooMany.add(PW_SwapsTestSupport.missingSwapId(i));
            }

            Assert.areEqual('PW_Error_Too_Many', failure(decision(tooMany, 'Approved', null)), '201 swaps');
            Assert.areEqual('PW_Error_Validation', failure(null), 'no decision');
            Assert.areEqual('PW_Error_Validation', failure(decision(new List<Id>(), 'Approved', null)), 'empty');
            Assert.areEqual(
                'PW_Error_Validation',
                failure(decision(new List<Id>{ open.Id }, 'Maybe', null)),
                'outcome'
            );
            Assert.areEqual(
                'PW_Error_Validation',
                failure(decision(new List<Id>{ open.Id }, 'Declined', 'x'.repeat(1001))),
                'note over 1000 characters'
            );
            List<PW_RecordResultDto> results = PW_SwapsTestSupport.service()
                .decideSwaps(
                    decision(new List<Id>{ open.Id, blocked.Id, tooMany[0], null, open.Id }, 'Approved', null)
                );
            Assert.areEqual(3, results.size(), 'one answer per swap, repeats and blanks left out');
            Assert.areEqual('PW_Error_Validation', results[0].errorKey, 'an open offer cannot be decided');
            Assert.areEqual(PW_SwapRules.NOT_ELIGIBLE, results[1].errorKey, 'the claimant is not eligible');
            Assert.areEqual(PW_SwapRules.NOT_FOUND, results[2].errorKey, 'a missing swap');
            Assert.areEqual('Claimed', PW_SwapsTestSupport.reread(blocked.Id).PW_Status__c, 'nothing changes');
        }
    }

    @IsTest
    static void decideApprovesTwoHundredSwapsWithinBudget() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            List<Contact> crowd = PW_SwapsTestSupport.people(400);
            List<Contact> offerers = new List<Contact>();
            List<Id> claimants = new List<Id>();
            for (Integer i = 0; i < 200; i++) {
                offerers.add(crowd[i]);
                claimants.add(crowd[i + 200].Id);
            }
            PW_Shift__c target = PW_TestDataFactoryScheduling.shift().withCapacity(400).insertOne();
            List<PW_Shift_Swap__c> swaps = PW_SwapsTestSupport.swapsOn(
                PW_SwapsTestSupport.book(target.Id, offerers, 'Confirmed'),
                'Claimed',
                claimants
            );
            List<Id> swapIds = new List<Id>(new Map<Id, PW_Shift_Swap__c>(swaps).keySet());

            Test.startTest();
            List<PW_RecordResultDto> results = PW_SwapsTestSupport.service()
                .decideSwaps(decision(swapIds, 'Approved', null));
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual(200, results.size(), 'one answer per swap');
            Assert.isTrue(results[199].success, 'all approved');
            Assert.areEqual(400, PW_SwapsTestSupport.bookingsOn(target.Id).size(), '200 cancelled and 200 new');
            Assert.areEqual(400, PW_SwapMoves.published.size(), 'two events per swap');
            Assert.areEqual(400, doubles.sent.size(), 'both people hear for each swap');
            Assert.isTrue(queries <= 14, 'within 14 SOQL: ' + queries);
            Assert.isTrue(dml <= 3, 'within 3 DML: ' + dml);
        }
    }

    @IsTest
    static void aUserWithoutPortwoodAccessSeesAndChangesNothing() {
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        PW_Shift_Swap__c swap;
        System.runAs(PW_SwapsTestSupport.runner()) {
            List<Contact> pair = PW_SwapsTestSupport.people(2);
            swap = claimedSwap(laterShift().Id, pair[0], pair[1]);
        }
        Integer seen = 0;
        Boolean refused = false;

        Boolean decideRefused = false;
        System.runAs(outsider) {
            try {
                seen = PW_SwapsTestSupport.service().listSwapsForApproval().size();
            } catch (QueryException error) {
                refused = true;
            }
            try {
                PW_SwapsTestSupport.service().decideSwaps(decision(new List<Id>{ swap.Id }, 'Approved', null));
            } catch (QueryException error) {
                decideRefused = true;
            }
        }

        Assert.areEqual(0, seen, 'no swaps are shown');
        Assert.isTrue(refused, 'the read is refused in user mode');
        Assert.isTrue(decideRefused, 'and so is the decision');
        Assert.areEqual('Claimed', PW_SwapsTestSupport.reread(swap.Id).PW_Status__c, 'the swap stays claimed');
    }

    @IsTest
    static void expireClosesOpenSwapsOnStartedShifts() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            List<Contact> crowd = PW_SwapsTestSupport.people(3);
            PW_Shift_Swap__c started = claimedSwap(
                PW_SwapsTestSupport.shift(Datetime.now().addHours(-1)).Id,
                crowd[0],
                crowd[2]
            );
            PW_Shift_Swap__c later = PW_SwapsTestSupport.swapOn(
                PW_SwapsTestSupport.book(laterShift().Id, crowd[1], 'Confirmed'),
                'Offered',
                null
            );

            Test.startTest();
            Integer expired = PW_SwapsTestSupport.service().expireSwaps(null);
            Test.stopTest();

            Assert.areEqual(1, expired, 'one swap expires');
            Assert.areEqual('Expired', PW_SwapsTestSupport.reread(started.Id).PW_Status__c, 'the started one');
            Assert.areEqual('Offered', PW_SwapsTestSupport.reread(later.Id).PW_Status__c, 'the later one stays open');
        }
    }

    @IsTest
    static void noticeJobLogsWhenMessagingFails() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            PW_SwapsTestSupport.service();
            doubles.failSends();
            Boolean thrown = false;

            Test.startTest();
            try {
                System.enqueueJob(
                    new PW_SwapNotices.NoticeJob(new List<PW_TemplatedSendDto>{ new PW_TemplatedSendDto() })
                );
            } catch (Exception error) {
                thrown = true;
            }
            Test.stopTest();

            Assert.isFalse(thrown, 'the failure is logged, not thrown');
            Assert.areEqual(0, doubles.sent.size(), 'nothing is sent');
        }
    }
}
