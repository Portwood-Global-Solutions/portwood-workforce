/**
 * Tests for the portal side of PW_SwapsSwapsService (card SWP-001): offering, listing, claiming,
 * and withdrawing a swap as the signed-in person, and refusing every call without one.
 */
@IsTest(
    testFor='ApexClass:PW_SwapsSwapsService, ApexClass:PW_SwapRules, ApexClass:PW_SwapClaims, ApexClass:PW_SwapEligibility, ApexClass:PW_SwapsSwapsSystem'
)
private class PW_SwapsSwapsServiceTest {
    private static PW_SwapsTestSupport.Doubles doubles = PW_SwapsTestSupport.doubles;

    private static String failure(String action, PW_Identity who, Id recordId) {
        PW_ISwapsSwapsService swaps = PW_SwapsTestSupport.service();
        try {
            if (action == 'offer') {
                swaps.offerMyShift(who, recordId, null);
            } else if (action == 'list') {
                swaps.listSwapOffers(who);
            } else if (action == 'claim') {
                swaps.claimSwap(who, recordId);
            } else {
                swaps.withdrawMyOffer(who, recordId);
            }
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static PW_Identity me(Contact person) {
        return PW_SwapsTestSupport.me(person);
    }

    private static PW_Shift__c shift(Datetime startsAt) {
        return PW_SwapsTestSupport.shift(startsAt);
    }

    private static PW_Assignment__c book(PW_Shift__c onShift, Contact person) {
        return PW_SwapsTestSupport.book(onShift.Id, person, 'Confirmed');
    }

    private static PW_Shift_Swap__c offered(PW_Assignment__c booking) {
        return PW_SwapsTestSupport.swapOn(booking, 'Offered', null);
    }

    private static PW_Shift__c inviteOnlyShift(Datetime startsAt) {
        return PW_TestDataFactoryScheduling.shift()
            .put('PW_Visibility__c', 'Invite Only')
            .withStart(startsAt)
            .withEnd(startsAt.addHours(3))
            .insertOne();
    }

    @IsTest
    static void offerSavesOneOpenOfferAndGivesItBackWhenAskedAgain() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            Contact ana = PW_SwapsTestSupport.people(1)[0];
            PW_Assignment__c booking = book(shift(Datetime.now().addDays(2)), ana);

            Test.startTest();
            PW_SwapOfferDto offer = PW_SwapsTestSupport.service().offerMyShift(me(ana), booking.Id, '  Family trip ');
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            PW_SwapOfferDto again = PW_SwapsTestSupport.service().offerMyShift(me(ana), booking.Id, null);
            Test.stopTest();

            Assert.areEqual('Offered', offer.status, 'the shift is on offer');
            Assert.areEqual(booking.Id, offer.assignmentId, 'for the booking given');
            Assert.areEqual('Person 0', offer.offeredByName, 'by Ana');
            Assert.areEqual('Family trip', PW_SwapsTestSupport.reread(offer.swapId).PW_Note__c, 'note trimmed');
            Assert.areEqual(offer.swapId, again.swapId, 'offering again gives back the open offer');
            Assert.areEqual(1, [SELECT COUNT() FROM PW_Shift_Swap__c WITH SYSTEM_MODE], 'one offer is saved');
            Assert.isTrue(queries <= 3, 'within 3 SOQL: ' + queries);
            Assert.isTrue(dml <= 1, 'within 1 DML: ' + dml);
        }
    }

    @IsTest
    static void offerRefusesBookingsThatAreNotTheirsOrNotConfirmed() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            List<Contact> pair = PW_SwapsTestSupport.people(2);
            PW_Shift__c later = shift(Datetime.now().addDays(2));
            PW_Assignment__c bens = book(later, pair[1]);
            PW_Assignment__c anas = book(later, pair[0]);
            PW_Assignment__c cancelled = PW_SwapsTestSupport.book(later.Id, pair[0], 'Cancelled');
            Boolean longNoteRefused = false;
            try {
                PW_SwapsTestSupport.service().offerMyShift(me(pair[0]), anas.Id, 'x'.repeat(256));
            } catch (PW_Exception.ValidationException error) {
                longNoteRefused = true;
            }

            Assert.areEqual(PW_SwapRules.NOT_YOURS, failure('offer', me(pair[0]), bens.Id), 'Ben\'s booking');
            Assert.areEqual(PW_SwapRules.NOT_YOURS, failure('offer', me(pair[0]), pair[0].Id), 'not a booking');
            Assert.areEqual(PW_SwapRules.NOT_YOURS, failure('offer', me(pair[0]), null), 'no Id');
            Assert.areEqual('PW_Error_Validation', failure('offer', me(pair[0]), cancelled.Id), 'cancelled');
            Assert.isTrue(longNoteRefused, 'a note over 255 characters');
            Assert.areEqual(0, [SELECT COUNT() FROM PW_Shift_Swap__c WITH SYSTEM_MODE], 'nothing is offered');
        }
    }

    @IsTest
    static void offerRefusesInsideTheCutoffAndAllowsItJustOutside() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            Contact ana = PW_SwapsTestSupport.people(1)[0];
            PW_Assignment__c soon = book(shift(Datetime.now().addHours(12).addMinutes(-1)), ana);
            PW_Assignment__c atCutoff = book(shift(Datetime.now().addHours(12).addMinutes(1)), ana);

            Assert.areEqual(PW_SwapRules.TOO_LATE, failure('offer', me(ana), soon.Id), 'inside 12 hours');
            Assert.isNull(failure('offer', me(ana), atCutoff.Id), 'at the cutoff it is still allowed');
        }
    }

    @IsTest
    static void everyPortalCallNeedsASignedInPersonBeforeAnyQuery() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            Contact ana = PW_SwapsTestSupport.people(1)[0];
            List<PW_Identity> refused = new List<PW_Identity>{
                null,
                new PW_Identity(ana.Id, PW_Identity.MODE_KIOSK, null)
            };
            PW_SwapsTestSupport.service();
            Integer before = Limits.getQueries();
            for (PW_Identity who : refused) {
                for (String action : new List<String>{ 'offer', 'list', 'claim', 'withdraw' }) {
                    Assert.areEqual('PW_Error_Not_Authorized', failure(action, who, ana.Id), action);
                }
            }
            Assert.areEqual(before, Limits.getQueries(), 'no query runs for a failed session');
        }
    }

    @IsTest
    static void listShowsOnlyOffersThePersonCanClaim() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            List<Contact> crowd = PW_SwapsTestSupport.people(8);
            Contact ana = crowd[0];
            Datetime day = Datetime.now().addDays(2);
            PW_Role__c privateRole = PW_TestDataFactoryPrograms.role()
                .put('PW_Visibility__c', 'Invite Only')
                .insertOne();
            PW_Shift__c open = shift(day);
            PW_Shift__c invited = PW_TestDataFactoryScheduling.shift()
                .withRole(privateRole.Id)
                .withStart(day.addDays(1))
                .withEnd(day.addDays(1).addHours(3))
                .insertOne();
            PW_Shift__c blocked = shift(day.addDays(3));
            PW_Shift__c full = shift(day.addDays(4));
            PW_Shift__c clash = shift(day.addDays(5));
            book(clash, ana);
            List<PW_Shift__c> offeredShifts = new List<PW_Shift__c>{
                open,
                invited,
                inviteOnlyShift(day.addDays(2)),
                blocked,
                full,
                clash,
                shift(Datetime.now().addHours(2))
            };
            List<PW_Assignment__c> bookings = new List<PW_Assignment__c>{ book(shift(day.addDays(6)), ana) };
            for (Integer i = 0; i < offeredShifts.size(); i++) {
                bookings.add(book(offeredShifts[i], crowd[i + 1]));
            }
            PW_SwapsTestSupport.swapsOn(bookings, 'Offered', new List<Id>(bookings.size()));
            PW_TestDataFactoryPrograms.invite()
                .put('PW_Contact__c', ana.Id)
                .put('PW_Role__c', privateRole.Id)
                .insertOne();
            doubles.blockShift(blocked.Id, 'MissingWaiver');
            doubles.blockShift(full.Id, 'CapacityFull');

            Test.startTest();
            List<PW_SwapOfferDto> offers = PW_SwapsTestSupport.service().listSwapOffers(me(ana));
            Integer queries = Limits.getQueries();
            Test.stopTest();

            List<Id> shown = new List<Id>();
            for (PW_SwapOfferDto offer : offers) {
                shown.add(offer.shiftId);
            }
            Assert.areEqual(new List<Id>{ open.Id, invited.Id, full.Id }, shown, 'open, invited, and full shifts');
            Assert.areEqual('Offered', offers[0].status, 'each one is on offer');
            Assert.isTrue(queries <= 12, 'within 12 SOQL: ' + queries);
            Assert.isTrue(PW_SwapsTestSupport.service().listSwapOffers(me(crowd[7])).size() > 0, 'others see offers');
        }
    }

    @IsTest
    static void listIsEmptyWhenNothingIsOffered() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            Contact ana = PW_SwapsTestSupport.people(1)[0];
            Assert.areEqual(0, PW_SwapsTestSupport.service().listSwapOffers(me(ana)).size(), 'no offers');
        }
    }

    @IsTest
    static void claimWaitsForACoordinatorAndTellsTheOfferer() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            List<Contact> pair = PW_SwapsTestSupport.people(2);
            PW_Shift_Swap__c swap = offered(book(shift(Datetime.now().addDays(2)), pair[0]));

            Test.startTest();
            PW_SwapOfferDto claimed = PW_SwapsTestSupport.service().claimSwap(me(pair[1]), swap.Id);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            PW_Shift_Swap__c saved = PW_SwapsTestSupport.reread(swap.Id);
            Assert.areEqual('Claimed', claimed.status, 'the swap waits for approval');
            Assert.areEqual('Person 1', claimed.claimedByName, 'Ben claimed it');
            Assert.areEqual(pair[1].Id, saved.PW_Claimant__c, 'Ben is saved as the claimant');
            Assert.isNotNull(saved.PW_Claimed_On__c, 'with the time');
            Assert.areEqual(1, doubles.sent.size(), 'one email');
            Assert.areEqual('PW_Swap_Claimed', doubles.sent[0].templateKey, 'saying it was claimed');
            Assert.areEqual(pair[0].Id, doubles.sent[0].contactId, 'to Ana, who offered it');
            Assert.areEqual('Person 1', doubles.sent[0].mergeValues.get('claimerName'), 'naming Ben');
            Assert.isTrue(queries <= 14, 'within 14 SOQL: ' + queries);
            Assert.isTrue(dml <= 3, 'within 3 DML: ' + dml);
        }
    }

    @IsTest
    static void claimApprovesItselfWhenTheOrgSaysSo() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            List<Contact> pair = PW_SwapsTestSupport.people(2);
            PW_Shift__c target = shift(Datetime.now().addDays(2));
            PW_Shift_Swap__c swap = offered(book(target, pair[0]));
            PW_SwapRules.autoApproveOverride = true;

            Test.startTest();
            PW_SwapOfferDto approved = PW_SwapsTestSupport.service().claimSwap(me(pair[1]), swap.Id);
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            List<PW_Assignment__c> rows = PW_SwapsTestSupport.bookingsOn(target.Id);
            Assert.areEqual('Approved', approved.status, 'the swap is approved');
            Assert.areEqual('Cancelled', rows[0].PW_Status__c, 'Ana\'s booking is cancelled');
            Assert.areEqual('Swapped', rows[0].PW_Cancel_Reason__c, 'because of the swap');
            Assert.isNotNull(rows[0].PW_Cancelled_On__c, 'with the time');
            Assert.areEqual(pair[1].Id, rows[1].PW_Contact__c, 'Ben is booked');
            Assert.areEqual('Confirmed', rows[1].PW_Status__c, 'and confirmed');
            Assert.areEqual('Swap', rows[1].PW_Source__c, 'through a swap');
            Assert.areEqual('Volunteer', rows[1].PW_Worker_Type__c, 'as the same kind of worker');
            Assert.areEqual(2, PW_SwapMoves.published.size(), 'one event per booking change');
            Assert.areEqual(2, doubles.sent.size(), 'both people hear');
            Assert.areEqual('PW_Swap_Approved', doubles.sent[1].templateKey, 'that it was approved');
            Assert.isTrue(dml <= 3, 'within 3 DML: ' + dml);
        }
    }

    @IsTest
    static void claimRefusesWithTheReason() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            List<Contact> crowd = PW_SwapsTestSupport.people(4);
            Contact ben = crowd[1];
            Datetime day = Datetime.now().addDays(2);
            PW_Shift_Swap__c anas = offered(book(shift(day), crowd[0]));
            PW_Shift_Swap__c taken = PW_SwapsTestSupport.swapOn(
                book(shift(day.addDays(1)), crowd[2]),
                'Claimed',
                crowd[3].Id
            );
            PW_Shift_Swap__c bensOwn = offered(book(shift(day.addDays(2)), ben));
            PW_Shift_Swap__c soon = offered(book(shift(Datetime.now().addHours(2)), crowd[2]));
            PW_Shift_Swap__c hidden = offered(book(inviteOnlyShift(day.addDays(4)), crowd[2]));
            book(shift(day.addDays(5).addHours(1)), ben);
            PW_Shift_Swap__c clash = offered(book(shift(day.addDays(5)), crowd[2]));
            PW_Shift__c blocked = shift(day.addDays(6));
            PW_Shift_Swap__c needsWaiver = offered(book(blocked, crowd[2]));
            doubles.blockShift(blocked.Id, 'MissingWaiver');

            Assert.areEqual(PW_SwapRules.OWN_OFFER, failure('claim', me(ben), bensOwn.Id), 'own');
            Assert.areEqual(PW_SwapRules.ALREADY_CLAIMED, failure('claim', me(ben), taken.Id), 'taken');
            Assert.areEqual(PW_SwapRules.TOO_LATE, failure('claim', me(ben), soon.Id), 'too soon');
            Assert.areEqual(PW_SwapRules.OVERLAP, failure('claim', me(ben), clash.Id), 'booked then');
            Assert.areEqual(PW_SwapRules.NOT_ELIGIBLE, failure('claim', me(ben), needsWaiver.Id), 'needs a waiver');
            Assert.areEqual('PW_Error_Not_Authorized', failure('claim', me(ben), hidden.Id), 'not invited');
            Assert.areEqual(
                'PW_Error_Not_Authorized',
                failure('claim', me(ben), PW_SwapsTestSupport.missingSwapId(0)),
                'missing'
            );
            Assert.areEqual('PW_Error_Not_Authorized', failure('claim', me(ben), ben.Id), 'not a swap');
            Assert.areEqual('Offered', PW_SwapsTestSupport.reread(anas.Id).PW_Status__c, 'the open offer is untouched');
        }
    }

    @IsTest
    static void withdrawTakesBackAnOpenOfferOnly() {
        System.runAs(PW_SwapsTestSupport.runner()) {
            List<Contact> crowd = PW_SwapsTestSupport.people(3);
            PW_Shift__c later = shift(Datetime.now().addDays(2));
            PW_Shift_Swap__c open = offered(book(later, crowd[0]));
            PW_Shift_Swap__c taken = PW_SwapsTestSupport.swapOn(book(later, crowd[0]), 'Claimed', crowd[2].Id);
            PW_Shift_Swap__c bens = offered(book(later, crowd[1]));

            Test.startTest();
            PW_SwapOfferDto withdrawn = PW_SwapsTestSupport.service().withdrawMyOffer(me(crowd[0]), open.Id);
            Integer queries = Limits.getQueries();
            Integer dml = Limits.getDmlStatements();
            Test.stopTest();

            Assert.areEqual('Withdrawn', withdrawn.status, 'the offer is taken back');
            Assert.areEqual('Withdrawn', PW_SwapsTestSupport.reread(open.Id).PW_Status__c, 'and saved');
            Assert.isNull(failure('withdraw', me(crowd[0]), open.Id), 'again is harmless');
            Assert.areEqual(PW_SwapRules.NOT_YOURS, failure('withdraw', me(crowd[0]), bens.Id), 'Ben\'s');
            Assert.areEqual(PW_SwapRules.NOT_YOURS, failure('withdraw', me(crowd[0]), null), 'none');
            Assert.areEqual(PW_SwapRules.ALREADY_CLAIMED, failure('withdraw', me(crowd[0]), taken.Id), 'claimed');
            Assert.isTrue(queries <= 2, 'within 2 SOQL: ' + queries);
            Assert.isTrue(dml <= 1, 'within 1 DML: ' + dml);
        }
    }
}
