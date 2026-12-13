/**
 * Tests for PW_SwapsSwapsSystem (card SWP-001): every portal read is limited to the resolved
 * person, invites count by shift, role, or program, and the expiry read finds only started shifts.
 */
@IsTest(testFor='ApexClass:PW_SwapsSwapsSystem')
private class PW_SwapsSwapsSystemTest {
    private static PW_Shift__c shiftAt(Datetime startsAt) {
        return PW_TestDataFactoryScheduling.shift().withStart(startsAt).withEnd(startsAt.addHours(3)).insertOne();
    }

    private static PW_Assignment__c book(Id shiftId, Id contactId, String status) {
        return PW_TestDataFactoryScheduling.assignment()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => shiftId,
                        PW_Assignment__c.PW_Contact__c => contactId,
                        PW_Assignment__c.PW_Status__c => status
                    }
                }
            )[0];
    }

    private static PW_Shift_Swap__c offer(Id bookingId, String status) {
        return PW_TestDataFactoryScheduling.shiftSwap()
            .withOfferedBooking(bookingId)
            .put('PW_Status__c', status)
            .insertOne();
    }

    @IsTest
    static void bookingAndNameReadsStayWithThePerson() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            List<Contact> pair = PW_TestDataFactory.createContacts(2);
            PW_Assignment__c anas = book(shiftAt(Datetime.now().addDays(1)).Id, pair[0].Id, 'Confirmed');

            Assert.isNotNull(PW_SwapsSwapsSystem.bookingOfContact(anas.Id, pair[0].Id), 'Ana reads her booking');
            Assert.isNull(PW_SwapsSwapsSystem.bookingOfContact(anas.Id, pair[1].Id), 'Ben cannot read it');
            Assert.areEqual(pair[0].Id, PW_SwapsSwapsSystem.personOf(pair[0].Id).Id, 'Ana\'s own record');
            Assert.isNull(PW_SwapsSwapsSystem.personOf(anas.Id), 'nobody for another Id');
        }
    }

    @IsTest
    static void offerReadsFindOpenOffersByOthersOutsideTheCutoff() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            List<Contact> pair = PW_TestDataFactory.createContacts(2);
            PW_Assignment__c anas = book(shiftAt(Datetime.now().addDays(1)).Id, pair[0].Id, 'Confirmed');
            PW_Assignment__c bens = book(shiftAt(Datetime.now().addDays(2)).Id, pair[1].Id, 'Confirmed');
            PW_Assignment__c bensSoon = book(shiftAt(Datetime.now().addHours(1)).Id, pair[1].Id, 'Confirmed');
            PW_Shift_Swap__c anasOffer = offer(anas.Id, 'Offered');
            PW_Shift_Swap__c bensOffer = offer(bens.Id, 'Offered');
            offer(bensSoon.Id, 'Offered');
            offer(bens.Id, 'Withdrawn');

            List<PW_Shift_Swap__c> forAna = PW_SwapsSwapsSystem.offersFor(pair[0].Id, Datetime.now().addHours(12), 200);

            Assert.areEqual(1, forAna.size(), 'only Ben\'s later offer');
            Assert.areEqual(bensOffer.Id, forAna[0].Id, 'the open one');
            Assert.areEqual(anasOffer.Id, PW_SwapsSwapsSystem.openOfferOn(anas.Id).Id, 'Ana\'s open offer');
            Assert.isNull(PW_SwapsSwapsSystem.openOfferOn(pair[0].Id), 'no offer on another Id');
            Assert.areEqual(anasOffer.Id, PW_SwapsSwapsSystem.swapForUpdate(anasOffer.Id).Id, 'locks the swap');
            Assert.isNull(PW_SwapsSwapsSystem.swapForUpdate(pair[0].Id), 'no swap for another Id');
        }
    }

    @IsTest
    static void liveBookingsCountOnlyOverlappingLiveShifts() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            Datetime day = Datetime.now().addDays(1);
            book(shiftAt(day).Id, ana.Id, 'Confirmed');
            book(shiftAt(day.addHours(1)).Id, ana.Id, 'Cancelled');
            book(shiftAt(day.addDays(1)).Id, ana.Id, 'Confirmed');

            List<PW_Assignment__c> found = PW_SwapsSwapsSystem.liveBookingsBetween(
                ana.Id,
                day.addHours(2),
                day.addHours(4)
            );

            Assert.areEqual(1, found.size(), 'only the live booking that overlaps');
        }
    }

    @IsTest
    static void invitesCountByShiftRoleOrProgram() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
            PW_Role__c programRole = PW_TestDataFactoryPrograms.role().withProgram(program.Id).insertOne();
            PW_Role__c invitedRole = PW_TestDataFactoryPrograms.role().insertOne();
            PW_Shift__c byShift = shiftAt(Datetime.now().addDays(1));
            PW_Shift__c byRole = PW_TestDataFactoryScheduling.shift().withRole(invitedRole.Id).insertOne();
            PW_Shift__c byProgram = PW_TestDataFactoryScheduling.shift().withRole(programRole.Id).insertOne();
            PW_Shift__c notInvited = shiftAt(Datetime.now().addDays(2));
            PW_TestDataFactoryPrograms.invite().put('PW_Contact__c', ana.Id).put('PW_Shift__c', byShift.Id).insertOne();
            PW_TestDataFactoryPrograms.invite()
                .put('PW_Contact__c', ana.Id)
                .put('PW_Role__c', invitedRole.Id)
                .insertOne();
            PW_TestDataFactoryPrograms.invite()
                .put('PW_Contact__c', ana.Id)
                .put('PW_Program__c', program.Id)
                .insertOne();
            List<PW_Shift__c> shifts = [
                SELECT Id, PW_Role__c, PW_Role__r.PW_Program__c
                FROM PW_Shift__c
                WHERE Id IN :new List<Id>{ byShift.Id, byRole.Id, byProgram.Id, notInvited.Id }
                WITH SYSTEM_MODE
            ];

            Set<Id> invited = PW_SwapsSwapsSystem.invitedShifts(ana.Id, shifts);

            Assert.areEqual(new Set<Id>{ byShift.Id, byRole.Id, byProgram.Id }, invited, 'by shift, role, or program');
            Assert.isTrue(PW_SwapsSwapsSystem.invitedShifts(ana.Id, new List<PW_Shift__c>()).isEmpty(), 'no shifts');
        }
    }

    @IsTest
    static void staleSwapsAreOpenSwapsOnStartedShiftsAndSaveWritesThem() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Contact ana = PW_TestDataFactory.createContacts(1)[0];
            PW_Shift_Swap__c started = offer(
                book(shiftAt(Datetime.now().addHours(-2)).Id, ana.Id, 'Confirmed').Id,
                'Offered'
            );
            offer(book(shiftAt(Datetime.now().addHours(-2)).Id, ana.Id, 'Confirmed').Id, 'Withdrawn');
            offer(book(shiftAt(Datetime.now().addHours(2)).Id, ana.Id, 'Confirmed').Id, 'Offered');

            List<PW_Shift_Swap__c> stale = PW_SwapsSwapsSystem.staleSwaps(Datetime.now(), 200);
            stale[0].PW_Status__c = 'Expired';
            PW_SwapsSwapsSystem.save(stale, new List<SObject>());
            PW_SwapsSwapsSystem.save(new List<SObject>(), new List<SObject>());

            Assert.areEqual(1, stale.size(), 'only the open swap on a started shift');
            Assert.areEqual(started.Id, stale[0].Id, 'that one');
            Assert.areEqual(
                'Expired',
                [SELECT PW_Status__c FROM PW_Shift_Swap__c WHERE Id = :started.Id WITH SYSTEM_MODE].PW_Status__c,
                'and it is saved'
            );
        }
    }
}
