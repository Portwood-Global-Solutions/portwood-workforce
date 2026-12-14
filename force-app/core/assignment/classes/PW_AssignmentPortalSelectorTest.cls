/**
 * Tests for PW_AssignmentPortalSelector: a shift hidden by its role is refused, and the people the
 * client sends are checked against the signed-in person's groups.
 */
@IsTest(testFor='ApexClass:PW_AssignmentPortalSelector')
private class PW_AssignmentPortalSelectorTest {
    @IsTest
    static void aShiftHiddenByItsRoleIsRefused() {
        PW_Role__c invited = PW_TestDataFactoryPrograms.role().put('PW_Visibility__c', 'Invite Only').insertOne();
        PW_Shift__c shift = PW_TestDataFactoryScheduling.shift().put('PW_Role__c', invited.Id).insertOne();
        String label;

        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            try {
                new PW_AssignmentPortalSelector(new PW_AssignmentPortalSystem()).visibleShift(shift.Id);
            } catch (PW_Exception error) {
                label = error.getLabelKey();
            }
        }

        Assert.areEqual('PW_Error_Not_Authorized', label, 'the role is invite-only, so the shift is too');
    }

    @IsTest
    static void aPersonWhoIsNotAMemberIsRefused() {
        Contact lee = PW_TestDataFactory.contact().put('LastName', 'Lee').insertOne();
        Contact kim = PW_TestDataFactory.contact().put('LastName', 'Kim').insertOne();
        String label;

        System.runAs(PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>())) {
            try {
                new PW_AssignmentPortalSelector(new PW_AssignmentPortalSystem())
                    .bookableMembers(lee.Id, new List<Id>{ kim.Id, null });
            } catch (PW_Exception error) {
                label = error.getLabelKey();
            }
        }

        Assert.areEqual('PW_Error_Asg_Not_Your_Member', label, 'Kim is not in any group Lee leads');
    }
}
