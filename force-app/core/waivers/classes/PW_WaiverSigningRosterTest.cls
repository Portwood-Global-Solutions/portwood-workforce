/**
 * Tests for PW_WaiverSigningRoster (WVR-002): the staff roster of who must sign which waiver.
 */
@IsTest(testFor='ApexClass:PW_WaiverSigningRoster, ApexClass:PW_WaiverSigningService')
private class PW_WaiverSigningRosterTest {
    private static PW_Waiver_Template__c activeWaiver() {
        return PW_TestDataFactoryCompliance.waiverTemplate()
            .put('Name', 'Warehouse Waiver')
            .put('PW_Series__c', 'warehouse')
            .put('PW_Status__c', 'Active')
            .put('PW_Validity_Months__c', 12)
            .insertOne();
    }

    private static PW_Shift__c shiftFor(Id templateId, Integer daysAhead) {
        PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
        Id requirementId = PW_TestDataFactoryCompliance.requirement()
            .put('PW_Waiver_Template__c', templateId)
            .put('PW_Requirement_Type__c', 'Waiver')
            .insertOne()
            .Id;
        PW_TestDataFactoryCompliance.roleRequirement().withRequirement(requirementId).withRole(role.Id).insertOne();
        Datetime begins = Datetime.now().addDays(daysAhead);
        return PW_TestDataFactoryScheduling.shift()
            .withStart(begins)
            .withEnd(begins.addHours(2))
            .withRole(role.Id)
            .insertOne();
    }

    private static Contact volunteer(String lastName, Id shiftId) {
        Contact person = PW_TestDataFactory.contact().put('LastName', lastName).insertOne();
        PW_TestDataFactoryScheduling.assignment()
            .withContact(person.Id)
            .withShift(shiftId)
            .withStatus('Confirmed')
            .insertOne();
        return person;
    }

    private static PW_WaiverRosterQueryDto forShift(Id shiftId, Boolean notSignedOnly) {
        PW_WaiverRosterQueryDto query = new PW_WaiverRosterQueryDto();
        query.shiftId = shiftId;
        query.notSignedOnly = notSignedOnly;
        return query;
    }

    private static PW_WaiverRosterQueryDto between(Integer firstDay, Integer lastDay) {
        PW_WaiverRosterQueryDto query = new PW_WaiverRosterQueryDto();
        query.range = new PW_DateRangeDto();
        query.range.startDate = Date.today().addDays(firstDay);
        query.range.endDate = Date.today().addDays(lastDay);
        return query;
    }

    private static String refusalOf(PW_WaiverRosterQueryDto query) {
        try {
            new PW_WaiverSigningService().listWaiverRoster(query);
        } catch (PW_Exception error) {
            return error.getLabelKey();
        }
        return null;
    }

    private static User coordinator() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();
    }

    @IsTest
    static void theRosterShowsWhoHasNotSignedForAShift() {
        PW_Waiver_Template__c current = activeWaiver();
        PW_Shift__c saturday = shiftFor(current.Id, 4);
        Contact ana = volunteer('Ruiz', saturday.Id);
        Contact ben = volunteer('Cole', saturday.Id);
        Contact cara = volunteer('Diaz', saturday.Id);
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .withContact(ana.Id)
            .withWaiverTemplate(current.Id)
            .withStatus('Valid')
            .withExpiresOn(Date.today().addMonths(6))
            .insertOne();
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .withContact(ben.Id)
            .withWaiverTemplate(current.Id)
            .withStatus('Expired')
            .withExpiresOn(Date.today().addDays(-7))
            .insertOne();

        System.runAs(coordinator()) {
            Test.startTest();
            List<PW_WaiverRosterRowDto> notSigned = new PW_WaiverSigningService()
                .listWaiverRoster(forShift(saturday.Id, true));
            Integer queries = Limits.getQueries();
            List<PW_WaiverRosterRowDto> everyone = new PW_WaiverSigningService()
                .listWaiverRoster(forShift(saturday.Id, false));
            Test.stopTest();

            Assert.areEqual(2, notSigned.size(), 'Ben and Cara');
            Assert.areEqual(ben.Id, notSigned[0].contactId, 'Ben (Cole) first by name');
            Assert.isFalse(notSigned[0].signed, 'Ben has not signed');
            Assert.areEqual('Expired', notSigned[0].status, 'His expired');
            Assert.areEqual(cara.Id, notSigned[1].contactId, 'Then Cara');
            Assert.isNull(notSigned[1].status, 'Cara never signed');
            Assert.areEqual('Warehouse Waiver', notSigned[0].templateName, 'The waiver');
            Assert.isTrue(queries <= 6, 'Within 6 SOQL: ' + queries);
            Assert.areEqual(3, everyone.size(), 'Everyone');
            Assert.areEqual(ana.Id, everyone[2].contactId, 'Ana (Ruiz) last by name');
            Assert.isTrue(everyone[2].signed, 'Ana signed');
            Assert.areEqual('Valid', everyone[2].status, 'And it counts');
        }
    }

    @IsTest
    static void theRosterFiltersByRangeAndWaiver() {
        PW_Waiver_Template__c current = activeWaiver();
        PW_Shift__c soon = shiftFor(current.Id, 2);
        PW_Shift__c later = shiftFor(current.Id, 40);
        Contact ana = volunteer('Ruiz', soon.Id);
        volunteer('Cole', later.Id);
        PW_WaiverRosterQueryDto query = between(0, 10);
        query.templateId = current.Id;

        System.runAs(coordinator()) {
            PW_WaiverSigningService service = new PW_WaiverSigningService();
            List<PW_WaiverRosterRowDto> rows = service.listWaiverRoster(query);
            Assert.areEqual(1, rows.size(), 'Only the shift in range');
            Assert.areEqual(ana.Id, rows[0].contactId, 'Ana');
            Assert.isNotNull(rows[0].nextShiftStart, 'With her next shift');
            Assert.areEqual(2, service.listWaiverRoster(null).size(), 'Every upcoming shift by default');
            query.shiftId = later.Id;
            Assert.areEqual(0, service.listWaiverRoster(query).size(), 'The later shift is out of range');
        }
    }

    @IsTest
    static void theRosterRefusesBadRangesAndUnknownRecords() {
        PW_Waiver_Template__c gone = activeWaiver();
        PW_Shift__c goneShift = shiftFor(gone.Id, 1);
        PW_WaiverRosterQueryDto unknownWaiver = new PW_WaiverRosterQueryDto();
        unknownWaiver.templateId = gone.Id;
        PW_WaiverRosterQueryDto unknownShift = forShift(goneShift.Id, false);
        delete goneShift;
        delete [SELECT Id FROM PW_Role_Requirement__c WITH SYSTEM_MODE];
        delete [SELECT Id FROM PW_Requirement__c WITH SYSTEM_MODE];
        delete gone;

        System.runAs(coordinator()) {
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOf(between(0, 119)), '120 days is too long');
            Assert.areEqual(PW_Exception.LABEL_VALIDATION, refusalOf(between(0, -1)), 'Ends before it starts');
            Assert.areEqual('PW_Error_Not_Found', refusalOf(unknownWaiver), 'No such waiver');
            Assert.areEqual('PW_Error_Not_Found', refusalOf(unknownShift), 'No such shift');
        }
    }
}
