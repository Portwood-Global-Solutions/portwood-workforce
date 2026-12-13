/**
 * Tests for PW_WaiverTemplatesSelector (WVR-001): the Templates queries run in user mode.
 */
@IsTest(testFor='ApexClass:PW_WaiverTemplatesSelector')
private class PW_WaiverTemplatesSelectorTest {
    @IsTest
    static void aCoordinatorReadsTemplatesRequirementsAndRoles() {
        PW_Program__c program = PW_TestDataFactoryPrograms.program().insertOne();
        PW_Role__c role = PW_TestDataFactoryPrograms.role().withProgram(program.Id).insertOne();
        PW_Waiver_Template__c template = PW_TestDataFactoryCompliance.waiverTemplate()
            .put('PW_Series__c', 'pantry')
            .put('PW_Status__c', 'Active')
            .insertOne();
        PW_Requirement__c requirement = PW_TestDataFactoryCompliance.requirement()
            .put('PW_Requirement_Type__c', 'Waiver')
            .put('PW_Waiver_Template__c', template.Id)
            .insertOne();
        PW_TestDataFactoryCompliance.roleRequirement().withRole(role.Id).withRequirement(requirement.Id).insertOne();
        PW_TestDataFactoryCompliance.waiverAcceptance().withWaiverTemplate(template.Id).insertOne();
        User coordinator = PW_TestDataFactory.user().withPermissionSetGroup('PW_Coordinator').insertOne();

        System.runAs(coordinator) {
            PW_WaiverTemplatesSelector selector = new PW_WaiverTemplatesSelector();
            Set<Id> ids = new Set<Id>{ template.Id };
            Assert.areEqual('pantry', selector.selectTemplate(template.Id).PW_Series__c, 'The version');
            Assert.areEqual(1, selector.selectSeries('pantry').size(), 'Its series');
            Assert.areEqual(
                1,
                selector.selectWaiverRequirements('pantry')[0].PW_Role_Requirements__r.size(),
                'Its requirement and role'
            );
            Assert.areEqual(1, selector.selectCurrentRoles(new Set<Id>{ program.Id }).size(), 'The open role');
            Assert.areEqual(1, selector.selectAllTemplates().size(), 'Every version');
            Assert.areEqual(1, selector.countSignatures(ids).get(template.Id), 'One signature');
            Assert.areEqual(role.Id, selector.selectRolesRequiring(ids)[0].PW_Role__c, 'Required for the role');
            Assert.areEqual('Active', selector.selectForSending(template.Id).PW_Status__c, 'Live');
        }
    }

    @IsTest
    static void missingVersionsAreNull() {
        PW_Waiver_Template__c gone = PW_TestDataFactoryCompliance.waiverTemplate().insertOne();
        delete gone;
        System.runAs(new User(Id = UserInfo.getUserId())) {
            PW_WaiverTemplatesSelector selector = new PW_WaiverTemplatesSelector();
            Assert.isNull(selector.selectTemplate(gone.Id), 'Gone');
            Assert.isNull(selector.selectForSending(gone.Id), 'Gone');
        }
    }
}
