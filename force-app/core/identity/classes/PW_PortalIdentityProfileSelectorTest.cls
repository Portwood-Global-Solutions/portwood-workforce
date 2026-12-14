/**
 * Tests for PW_PortalIdentityProfileSelector: Contacts are read in user mode.
 */
@IsTest(testFor='ApexClass:PW_PortalIdentityProfileSelector, ApexClass:PW_PortalIdentityProfileService')
private class PW_PortalIdentityProfileSelectorTest {
    @IsTest
    static void readsTheContactsAStaffUserCanSee() {
        List<Contact> people = PW_TestDataFactory.contact().withVolunteerStatus('Active').insertMany(200);
        Set<Id> ids = new Map<Id, Contact>(people).keySet();
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Test.startTest();
            List<Contact> found = new PW_PortalIdentityProfileSelector().selectForPortalUsers(ids);
            Assert.areEqual(1, Limits.getQueries(), 'One query for 200 Contacts');
            Test.stopTest();
            Assert.areEqual(200, found.size(), 'Every Contact the user can see');
            Assert.areEqual('Active', found[0].PW_Volunteer_Status__c, 'The status is read');
        }
    }

    @IsTest
    static void readsNothingForNoIds() {
        System.runAs(new User(Id = UserInfo.getUserId())) {
            Assert.areEqual(
                0,
                new PW_PortalIdentityProfileSelector().selectForPortalUsers(null).size(),
                'No Ids, no query'
            );
            Assert.areEqual(
                0,
                new PW_PortalIdentityProfileSelector().selectForPortalUsers(new Set<Id>()).size(),
                'No Ids, no query'
            );
        }
    }

    @IsTest
    static void readsNothingForAUserWithNoPortwoodAccess() {
        Contact person = PW_TestDataFactory.contact().insertOne();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            Assert.areEqual(
                0,
                new PW_PortalIdentityProfileSelector().selectForPortalUsers(new Set<Id>{ person.Id }).size(),
                'A user who may not read Contacts sees no one'
            );
        }
    }

    @IsTest
    static void createPortalUsersReadsPeopleInUserMode() {
        Contact person = PW_TestDataFactory.contact().withVolunteerStatus('Active').insertOne();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        Profile portal = [
            SELECT Name
            FROM Profile
            WHERE UserType IN :PW_PortalIdentityProfileSystem.PORTAL_USER_TYPES
            LIMIT 1
        ];
        PW_PortalIdentityProfileService.settingsOverride = new PW_Settings__mdt(
            PW_Identity_Mode__c = 'Large',
            PW_Portal_Profile__c = portal.Name
        );
        List<PW_RecordResultDto> results;
        System.runAs(outsider) {
            results = new PW_PortalIdentityProfileService().createPortalUsers(new List<Id>{ person.Id });
        }
        Assert.isFalse(results[0].success, 'A user with no Portwood access sees no one');
        Assert.areEqual(PW_PortalIdentityProfileService.LABEL_NOT_FOUND, results[0].errorKey, 'Not found');
        Assert.areEqual(0, [SELECT COUNT() FROM User WHERE ContactId = :person.Id], 'No user is made');
    }
}
