/**
 * Tests for PW_KioskCheckInService (KSK-002): search, check-in with the waivers to sign, check-out
 * with hours, walk-ups, ticket scans, and equipment, each kept to the kiosk's own place and today,
 * with the 200-record bulk case.
 */
@IsTest(testFor='ApexClass:PW_KioskCheckInService, ApexClass:PW_KioskCheckInSystem')
private class PW_KioskCheckInServiceTest {
    private static final String CHICAGO = 'America/Chicago';

    private static PW_IKioskCheckInService service() {
        return PW_KioskServices.checkIn();
    }

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static Datetime soon() {
        return Datetime.now();
    }

    private class World {
        PW_Location__c north;
        PW_Location__c south;
        PW_Role__c sorter;
        PW_Shift__c today;
        PW_Shift__c southToday;
        Contact ava;
        PW_Assignment__c avaBooking;
        Contact avery;
        PW_Assignment__c averyBooking;

        World() {
            north = PW_TestDataFactoryPrograms.location()
                .put('Name', 'North Warehouse')
                .put('PW_Time_Zone__c', CHICAGO)
                .insertOne();
            south = PW_TestDataFactoryPrograms.location()
                .put('Name', 'South Pantry')
                .put('PW_Time_Zone__c', CHICAGO)
                .insertOne();
            sorter = PW_TestDataFactoryPrograms.role().put('Name', 'Sorter').insertOne();
            today = shiftAt(north.Id, 'Today Sort', soon());
            southToday = shiftAt(south.Id, 'South Sort', soon());
            ava = PW_TestDataFactory.contact().put('FirstName', 'Ava').put('LastName', 'Reed').insertOne();
            avery = PW_TestDataFactory.contact().put('FirstName', 'Avery').put('LastName', 'Rhodes').insertOne();
            avaBooking = book(today.Id, ava.Id, 'Confirmed');
            averyBooking = book(southToday.Id, avery.Id, 'Confirmed');
        }

        PW_Shift__c shiftAt(Id locationId, String name, Datetime starts) {
            return PW_TestDataFactoryScheduling.shift()
                .put('Name', name)
                .put('PW_Role__c', sorter.Id)
                .put('PW_Location__c', locationId)
                .put('PW_Start__c', starts)
                .put('PW_End__c', starts.addHours(4))
                .put('PW_Check_In_Ref__c', 'CHK-' + name.deleteWhitespace())
                .insertOne();
        }

        PW_Assignment__c book(Id shiftId, Id contactId, String status) {
            return PW_TestDataFactoryScheduling.assignment()
                .withShift(shiftId)
                .withContact(contactId)
                .withStatus(status)
                .insertOne();
        }

        PW_Identity kiosk(String modes) {
            return kioskFor(new Map<String, Object>{ 'PW_Location__c' => north.Id, 'PW_Kiosk_Mode__c' => modes });
        }

        PW_Waiver_Template__c requireWaiver() {
            PW_Waiver_Template__c template = PW_TestDataFactoryCompliance.waiverTemplate()
                .put('Name', 'Warehouse Waiver')
                .put('PW_Status__c', 'Active')
                .put('PW_Body__c', '<p>Lift with your legs.</p>')
                .insertOne();
            PW_Requirement__c requirement = PW_TestDataFactoryCompliance.requirement()
                .put('PW_Waiver_Template__c', template.Id)
                .put('PW_Active__c', true)
                .insertOne();
            PW_TestDataFactoryCompliance.roleRequirement()
                .put('PW_Role__c', sorter.Id)
                .put('PW_Requirement__c', requirement.Id)
                .insertOne();
            return template;
        }
    }

    private static PW_Identity kioskFor(Map<String, Object> fields) {
        PW_TestDataFactoryOperations.KioskDeviceBuilder builder = PW_TestDataFactoryOperations.kioskDevice()
            .put('PW_Active__c', true);
        for (String field : fields.keySet()) {
            builder.put(field, fields.get(field));
        }
        return PW_Identity.forKiosk(builder.insertOne().Id, null);
    }

    private static PW_Assignment__c reread(Id assignmentId) {
        return [
            SELECT
                PW_Status__c,
                PW_Check_In_Time__c,
                PW_Check_Out_Time__c,
                PW_Hours__c,
                PW_Hours_Status__c,
                PW_Source__c
            FROM PW_Assignment__c
            WHERE Id = :assignmentId
            WITH SYSTEM_MODE
        ];
    }

    private static String labelOf(Exception error) {
        return error instanceof PW_Exception ? ((PW_Exception) error).getLabelKey() : error.getTypeName();
    }

    @IsTest
    static void searchFindsTodayHereByNameOrQrCodeOnly() {
        System.runAs(admin()) {
            World world = new World();
            PW_Identity kiosk = world.kiosk('Check-In');
            world.book(world.shiftAt(world.north.Id, 'Tomorrow Sort', soon().addDays(1)).Id, world.ava.Id, 'Confirmed');

            List<PW_KioskSearchResultDto> found = service().searchRoster(kiosk, ' Av ');
            List<PW_KioskSearchResultDto> byCode = service().searchRoster(kiosk, 'CHK-TodaySort');

            Assert.areEqual(1, found.size(), 'Only Ava, today, at North Warehouse');
            Assert.areEqual('Ava R.', found[0].displayName, 'First name and last initial');
            Assert.areEqual('Today Sort', found[0].shiftName, 'Her shift');
            Assert.isFalse(found[0].waiverNeeded, 'No waiver is required');
            Assert.areEqual(1, byCode.size(), 'Everyone on the shift with that QR poster');
            Assert.isFalse(JSON.serialize(found).contains('Reed'), 'No full last name');
            Assert.isFalse(JSON.serialize(found).contains(String.valueOf(world.ava.Id)), 'No Contact Id');
        }
    }

    @IsTest
    static void searchRefusesBlankOrLongTextAndWildcardsMatchNothing() {
        System.runAs(admin()) {
            World world = new World();
            PW_Identity kiosk = world.kiosk('Check-In');
            for (String text : new List<String>{ null, '  ', 'x'.repeat(81) }) {
                try {
                    service().searchRoster(kiosk, text);
                    Assert.fail('Refused');
                } catch (PW_Exception error) {
                    Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'Not a search');
                }
            }
            Assert.isTrue(service().searchRoster(kiosk, '%').isEmpty(), 'A % is a character, not a wildcard');
            Assert.isTrue(service().searchRoster(kiosk, '_').isEmpty(), 'An _ is a character, not a wildcard');
        }
    }

    @IsTest
    static void checkInListsTheWaiversToSignAndPublishesTheChange() {
        System.runAs(admin()) {
            World world = new World();
            PW_Waiver_Template__c waiver = world.requireWaiver();
            PW_Identity kiosk = world.kiosk('Check-In');

            Assert.isTrue(service().searchRoster(kiosk, 'Ava')[0].waiverNeeded, 'Ava has not signed');
            PW_KioskCheckInResultDto result = service().kioskCheckIn(kiosk, world.avaBooking.Id);

            Assert.areEqual('Checked In', result.status, 'Checked in');
            Assert.areEqual('Ava R.', result.displayName, 'First name and last initial');
            Assert.areEqual(1, result.waiversToSign.size(), 'One waiver');
            Assert.areEqual(waiver.Id, result.waiversToSign[0].templateId, 'The Warehouse Waiver');
            Assert.areEqual(world.ava.Id, result.waiversToSign[0].forContactId, 'For Ava');
            PW_Assignment__c saved = reread(world.avaBooking.Id);
            Assert.areEqual('Checked In', saved.PW_Status__c, 'Saved');
            Assert.isNotNull(saved.PW_Check_In_Time__c, 'Check-in time now');

            PW_TestDataFactoryCompliance.waiverAcceptance()
                .put('PW_Contact__c', world.ava.Id)
                .put('PW_Waiver_Template__c', waiver.Id)
                .put('PW_Status__c', 'Valid')
                .insertOne();
            PW_KioskCheckInResultDto again = service().kioskCheckIn(kiosk, world.avaBooking.Id);
            Assert.areEqual('Checked In', again.status, 'Checking in twice changes nothing');
            Assert.isTrue(again.waiversToSign.isEmpty(), 'Signed now');
        }
    }

    @IsTest
    static void checkInRefusesSomeoneNotOnTodaysListHere() {
        System.runAs(admin()) {
            World world = new World();
            PW_Identity kiosk = world.kiosk('Check-In');
            PW_Assignment__c cancelled = world.book(
                world.today.Id,
                PW_TestDataFactory.contact().insertOne().Id,
                'Cancelled'
            );
            Map<Id, String> expected = new Map<Id, String>{
                world.averyBooking.Id => 'PW_Error_Ksk_Not_Here',
                cancelled.Id => 'PW_Error_Ksk_Not_Here',
                world.ava.Id => 'PW_Error_Ksk_Not_Here',
                world.today.Id => 'PW_Error_Ksk_Not_Here'
            };
            for (Id target : expected.keySet()) {
                try {
                    service().kioskCheckIn(kiosk, target);
                    Assert.fail('Refused');
                } catch (Exception error) {
                    String key = labelOf(error);
                    Assert.isTrue(
                        key.contains(expected.get(target)),
                        'Refused with ' + expected.get(target) + ', was ' + key
                    );
                }
            }
            Assert.areEqual('Confirmed', reread(world.averyBooking.Id).PW_Status__c, 'Avery is untouched');
        }
    }

    @IsTest
    static void checkOutRecordsHoursFromTheTimesAndListsEquipmentDue() {
        System.runAs(admin()) {
            World world = new World();
            PW_Identity kiosk = world.kiosk('Check-In');
            try {
                service().kioskCheckOut(kiosk, world.avaBooking.Id);
                Assert.fail('Not checked in yet');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Hrs_Not_Checked_In', error.getLabelKey(), 'Check in first');
            }
            update new PW_Assignment__c(
                Id = world.avaBooking.Id,
                PW_Status__c = 'Checked In',
                PW_Check_In_Time__c = Datetime.now().addHours(-3)
            );
            PW_Equipment__c vest = PW_TestDataFactoryOperations.equipment()
                .put('Name', 'Safety Vest')
                .put('PW_Location__c', world.north.Id)
                .insertOne();
            PW_TestDataFactoryOperations.equipmentLoan()
                .put('PW_Equipment__c', vest.Id)
                .put('PW_Contact__c', world.ava.Id)
                .insertOne();

            PW_KioskCheckInResultDto result = service().kioskCheckOut(kiosk, world.avaBooking.Id);

            Assert.areEqual('Completed', result.status, 'Completed');
            Assert.areEqual(new List<String>{ 'Safety Vest' }, result.equipmentDue, 'The vest is still out');
            PW_Assignment__c saved = reread(world.avaBooking.Id);
            Assert.areEqual(3.00, saved.PW_Hours__c, 'Three hours');
            Assert.isNotNull(saved.PW_Check_Out_Time__c, 'Check-out time now');
            Assert.isNotNull(saved.PW_Hours_Status__c, 'Hours wait for approval or are approved');
        }
    }

    @IsTest
    static void aCheckOutPastTheDailyLimitKeepsWhatFitsForACoordinatorToReview() {
        System.runAs(admin()) {
            World world = new World();
            PW_TestDataFactoryScheduling.timeEntry()
                .withContact(world.ava.Id)
                .withDate(world.today.PW_Start__c.date())
                .withHours(PW_HoursRules.dailyLimit() - 1)
                .withStatus('Approved')
                .insertOne();
            update new PW_Assignment__c(
                Id = world.avaBooking.Id,
                PW_Status__c = 'Checked In',
                PW_Check_In_Time__c = Datetime.now().addHours(-3)
            );

            PW_KioskCheckInResultDto result = service().kioskCheckOut(world.kiosk('Check-In'), world.avaBooking.Id);

            Assert.areEqual('Completed', result.status, 'A kiosk never refuses a check-out');
            PW_Assignment__c saved = reread(world.avaBooking.Id);
            Assert.areEqual(1, saved.PW_Hours__c, 'Only the hour left in the day');
            Assert.areEqual('Pending', saved.PW_Hours_Status__c, 'Cut hours wait for a coordinator');
        }
    }

    @IsTest
    static void aWalkUpIsSavedAsANewPersonAndCheckedIn() {
        System.runAs(admin()) {
            World world = new World();
            world.requireWaiver();
            PW_WalkInRequestDto request = new PW_WalkInRequestDto();
            request.shiftId = world.today.Id;
            request.firstName = 'Wes';
            request.lastName = 'Walker';
            request.email = 'wes.walker@example.org';
            request.emergencyContactName = 'Wanda Walker';
            request.emergencyContactPhone = '555-0142';

            PW_KioskCheckInResultDto result = service().kioskWalkIn(world.kiosk('Check-In;Walk-Ins'), request);

            Assert.areEqual('Wes W.', result.displayName, 'First name and last initial');
            Assert.areEqual(1, result.waiversToSign.size(), 'The Warehouse Waiver is next');
            Contact wes = [
                SELECT Id, PW_Emergency_Contact_Name__c
                FROM Contact
                WHERE LastName = 'Walker' AND FirstName = 'Wes'
                WITH SYSTEM_MODE
            ];
            Assert.areEqual('Wanda Walker', wes.PW_Emergency_Contact_Name__c, 'The emergency contact');
            Assert.areEqual(wes.Id, result.waiversToSign[0].forContactId, 'For Wes');
            PW_Assignment__c booking = reread(result.assignmentId);
            Assert.areEqual('Kiosk', booking.PW_Source__c, 'Booked at the kiosk');
            Assert.areEqual('Checked In', booking.PW_Status__c, 'Checked in');
        }
    }

    @IsTest
    static void aWalkUpIsRefusedWithoutTheModeOrForAnotherPlace() {
        System.runAs(admin()) {
            World world = new World();
            PW_WalkInRequestDto request = new PW_WalkInRequestDto();
            request.shiftId = world.southToday.Id;
            request.firstName = 'Wes';
            request.lastName = 'Walker';
            List<String> seen = new List<String>();
            for (PW_Identity kiosk : new List<PW_Identity>{ world.kiosk('Check-In'), world.kiosk('Walk-Ins') }) {
                try {
                    service().kioskWalkIn(kiosk, request);
                    Assert.fail('Refused');
                } catch (Exception error) {
                    seen.add(labelOf(error));
                }
            }
            request.lastName = ' ';
            try {
                service().kioskWalkIn(world.kiosk('Walk-Ins'), request);
                Assert.fail('Refused');
            } catch (Exception error) {
                seen.add(labelOf(error));
            }
            Assert.areEqual('PW_Error_Validation', seen[0], 'No Walk-Ins mode');
            Assert.areEqual('PW_Error_Ksk_Not_Here', seen[1], 'Not this kiosk\'s place');
            Assert.areEqual('PW_Error_Validation', seen[2], 'A name is needed');
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM Contact WHERE LastName = 'Walker' WITH SYSTEM_MODE],
                'No one saved'
            );
        }
    }

    @IsTest
    static void aTicketScanAdmitsThePartyAtTheKiosksEventOnly() {
        System.runAs(admin()) {
            World world = new World();
            PW_Event__c gala = PW_TestDataFactoryEvents.event().put('PW_Status__c', 'Published').insertOne();
            PW_Registration__c ticket = PW_TestDataFactoryEvents.registration()
                .withEvent(gala.Id)
                .withRegistrant(world.ava.Id)
                .withPartySize(3)
                .put('PW_Check_In_Ref__c', 'GALA-0001')
                .insertOne();
            PW_TestDataFactoryEvents.attendee().withRegistration(ticket.Id).insertOne();
            PW_TestDataFactoryEvents.registration().put('PW_Check_In_Ref__c', 'OTHER-0001').insertOne();
            PW_Identity door = kioskFor(
                new Map<String, Object>{ 'PW_Event__c' => gala.Id, 'PW_Kiosk_Mode__c' => 'Tickets' }
            );

            PW_ScanResultDto admitted = service().kioskScanTicket(door, ' gala-0001 ');
            PW_ScanResultDto again = service().kioskScanTicket(door, 'GALA-0001');
            PW_ScanResultDto other = service().kioskScanTicket(door, 'OTHER-0001');
            PW_ScanResultDto unknown = service().kioskScanTicket(door, 'NOPE');

            Assert.areEqual('Admitted', admitted.outcome, 'Admitted');
            Assert.areEqual(3, admitted.partySize, 'A party of three');
            Assert.areEqual('Ava R.', admitted.partyName, 'First name and last initial');
            Assert.areEqual('AlreadyAdmitted', again.outcome, 'Once only');
            Assert.areEqual('WrongEvent', other.outcome, 'Another event');
            Assert.isNull(other.registrationId, 'Nothing about another event');
            Assert.areEqual('NotFound', unknown.outcome, 'No such ticket');
            Assert.areEqual(
                'Attended',
                [SELECT PW_Status__c FROM PW_Registration__c WHERE Id = :ticket.Id WITH SYSTEM_MODE].PW_Status__c,
                'Attended'
            );
            Assert.areEqual(
                0,
                [
                    SELECT COUNT()
                    FROM PW_Attendee__c
                    WHERE PW_Registration__c = :ticket.Id AND PW_Checked_In_At__c = NULL
                    WITH SYSTEM_MODE
                ],
                'Every attendee is in'
            );
            try {
                service().kioskScanTicket(world.kiosk('Check-In'), 'GALA-0001');
                Assert.fail('Not a Tickets kiosk');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'Refused: no Tickets mode');
            }
        }
    }

    @IsTest
    static void equipmentGoesOutAndComesBackAtTheKiosksLocationOnly() {
        System.runAs(admin()) {
            World world = new World();
            PW_Identity kiosk = world.kiosk('Check-In');
            PW_Equipment__c vest = PW_TestDataFactoryOperations.equipment()
                .put('Name', 'Safety Vest')
                .put('PW_Location__c', world.north.Id)
                .put('PW_Quantity__c', 1)
                .insertOne();
            PW_Equipment__c cart = PW_TestDataFactoryOperations.equipment()
                .put('Name', 'Pantry Cart')
                .put('PW_Location__c', world.south.Id)
                .insertOne();
            PW_EquipmentRequestDto request = new PW_EquipmentRequestDto();
            request.assignmentId = world.avaBooking.Id;
            request.equipmentIds = new List<Id>{ vest.Id };
            request.action = 'CheckOut';

            List<PW_EquipmentViewDto> out = service().kioskEquipment(kiosk, request);
            Assert.isFalse(out[0].available, 'The only vest is out');
            Assert.areEqual('Ava R.', out[0].heldByName, 'Ava has it');
            try {
                service().kioskEquipment(kiosk, request);
                Assert.fail('Already out');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Ksk_Equipment_Out', error.getLabelKey(), 'Already out');
            }
            request.equipmentIds = new List<Id>{ cart.Id };
            try {
                service().kioskEquipment(kiosk, request);
                Assert.fail('Kept elsewhere');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Ksk_Not_Here', error.getLabelKey(), 'Kept at South Pantry');
            }
            request.equipmentIds = new List<Id>{ vest.Id };
            request.action = 'Return';
            List<PW_EquipmentViewDto> back = service().kioskEquipment(kiosk, request);
            Assert.isTrue(back[0].available, 'The vest is back');
            Assert.isNull(back[0].heldByName, 'No one has it');
            Assert.areEqual(
                1,
                [
                    SELECT COUNT()
                    FROM PW_Equipment_Loan__c
                    WHERE
                        PW_Equipment__c = :vest.Id
                        AND PW_Status__c = 'Returned'
                        AND PW_Booking__c = :world.avaBooking.Id
                    WITH SYSTEM_MODE
                ],
                'One loan, returned, on Ava\'s assignment'
            );
            request.action = 'Lend';
            try {
                service().kioskEquipment(kiosk, request);
                Assert.fail('Not an action');
            } catch (PW_Exception error) {
                Assert.areEqual('PW_Error_Validation', error.getLabelKey(), 'Not an action');
            }
        }
    }

    @IsTest
    static void aRetiredKioskDoesNothing() {
        System.runAs(admin()) {
            World world = new World();
            PW_Identity retired = kioskFor(
                new Map<String, Object>{ 'PW_Location__c' => world.north.Id, 'PW_Active__c' => false }
            );
            try {
                service().searchRoster(retired, 'Ava');
                Assert.fail('Refused');
            } catch (PW_Exception.NotAuthorizedException error) {
                Assert.isNotNull(error.getMessage(), 'Refused');
            }
        }
    }

    @IsTest
    static void searchingWith200PeopleOnTheListStaysInsideItsBudget() {
        System.runAs(admin()) {
            World world = new World();
            world.requireWaiver();
            List<Map<Schema.SObjectField, Object>> rows = new List<Map<Schema.SObjectField, Object>>();
            for (Contact each : PW_TestDataFactory.createContacts(200)) {
                rows.add(
                    new Map<Schema.SObjectField, Object>{
                        PW_Assignment__c.PW_Shift__c => world.today.Id,
                        PW_Assignment__c.PW_Contact__c => each.Id,
                        PW_Assignment__c.PW_Status__c => 'Confirmed'
                    }
                );
            }
            PW_TestDataFactoryScheduling.assignment().insertRows(rows);
            PW_Identity kiosk = world.kiosk('Check-In');
            Test.startTest();
            List<PW_KioskSearchResultDto> found = service().searchRoster(kiosk, 'CHK-TodaySort');
            Integer queries = Limits.getQueries();
            Integer statements = Limits.getDmlStatements();
            Test.stopTest();
            Assert.areEqual(200, found.size(), 'At most 200 answers');
            Assert.isTrue(queries <= 4, 'At most 4 queries, used ' + queries);
            Assert.areEqual(0, statements, 'No DML');
        }
    }
}
