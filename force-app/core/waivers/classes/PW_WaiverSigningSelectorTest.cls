/**
 * Tests for PW_WaiverSigningSelector (WVR-002): staff queries run in user mode.
 */
@IsTest(testFor='ApexClass:PW_WaiverSigningSelector')
private class PW_WaiverSigningSelectorTest {
    @IsTest
    static void aCoordinatorReadsSignaturesTemplatesAndBookings() {
        PW_Waiver_Template__c template = PW_TestDataFactoryCompliance.waiverTemplate()
            .put('PW_Series__c', 'kitchen')
            .put('PW_Status__c', 'Active')
            .insertOne();
        Contact ana = PW_TestDataFactory.contact().insertOne();
        PW_TestDataFactoryCompliance.waiverAcceptance()
            .withContact(ana.Id)
            .withWaiverTemplate(template.Id)
            .withStatus('Valid')
            .insertOne();
        PW_Role__c role = PW_TestDataFactoryPrograms.role().insertOne();
        PW_Requirement__c requirement = PW_TestDataFactoryCompliance.requirement()
            .put('PW_Waiver_Template__c', template.Id)
            .insertOne();
        PW_TestDataFactoryCompliance.roleRequirement().withRole(role.Id).withRequirement(requirement.Id).insertOne();
        Datetime start = Datetime.now().addDays(1);
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().withRole(role.Id).withStart(start).insertOne();
        PW_TestDataFactoryScheduling.assignment()
            .withShift(shift.Id)
            .withContact(ana.Id)
            .withStatus('Confirmed')
            .insertOne();
        User coordinator = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();

        System.runAs(coordinator) {
            PW_WaiverSigningSelector selector = new PW_WaiverSigningSelector();
            Set<String> series = new Set<String>{ 'kitchen' };
            Assert.areEqual(1, selector.selectSignatures(new Set<Id>{ ana.Id }).size(), 'Ana\'s signature');
            Assert.areEqual('kitchen', selector.selectTemplate(template.Id).PW_Series__c, 'The template');
            Assert.isNotNull(selector.selectShift(shift.Id), 'The shift');
            Assert.areEqual(1, selector.selectBookingsOnShift(shift.Id).size(), 'Ana on the shift');
            Assert.areEqual(
                1,
                selector.selectBookingsBetween(start.addHours(-1), start.addHours(1)).size(),
                'In the window'
            );
            Assert.areEqual(1, selector.selectWaiverRequirements(new Set<Id>{ role.Id }).size(), 'The role needs it');
            Assert.areEqual(1, selector.selectActiveTemplates(series).size(), 'The Active version');
            Assert.areEqual(
                1,
                selector.selectSignaturesInSeries(new Set<Id>{ ana.Id }, series).size(),
                'In the series'
            );
            Assert.areEqual(0, selector.selectFiles(new Set<Id>()).size(), 'No files asked');
        }
    }

    @IsTest
    static void aUserWithoutAccessIsRefusedByUserMode() {
        PW_Waiver_Template__c template = PW_TestDataFactoryCompliance.waiverTemplate().insertOne();
        User outsider = PW_TestDataFactory.user().insertOne();
        System.runAs(outsider) {
            Boolean refused = false;
            try {
                new PW_WaiverSigningSelector().selectTemplate(template.Id);
            } catch (QueryException error) {
                refused = true;
            }
            Assert.isTrue(refused, 'User mode refuses an object the user cannot read');
        }
    }
}
