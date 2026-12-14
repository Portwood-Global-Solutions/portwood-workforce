/**
 * RT-45 (docs/security/templates/rt-lookup-parent-fields.md): ProviderSlots.listBackgroundChecks and
 * reviewBackgroundCheck show a check's person name only for Contacts the caller can read. Records come
 * from PW_TestDataFactory. An admin owns the hidden Contact and shares it with no one; the Safety
 * Officer owns the shown Contact and the checks.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsChecksService, ApexClass:PW_ReadableRecords')
private class PW_ProviderSlotsChecksLookupNamesTest {
    private static final String NEEDS_REVIEW = 'Needs Review';

    private static User officer() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Safety_Officer' });
    }

    private static Contact person(String lastName, Id ownerId) {
        return PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{
                    Contact.LastName => lastName,
                    Contact.Email => lastName.toLowerCase() + '@example.org',
                    Contact.OwnerId => ownerId
                }
            }
        )[0];
    }

    // Checks in Needs Review are saved the way Portwood saves them: with the guard on.
    private static Map<Id, PW_Background_Check__c> checksFor(List<Contact> people, Id ownerId) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Background_Check__c.PW_Contact__c => person.Id,
                    PW_Background_Check__c.PW_Status__c => NEEDS_REVIEW,
                    PW_Background_Check__c.OwnerId => ownerId
                }
            );
        }
        PW_ProviderSlotsGuard.turnOn();
        try {
            Map<Id, PW_Background_Check__c> byPerson = new Map<Id, PW_Background_Check__c>();
            for (PW_Background_Check__c check : PW_TestDataFactoryProviderSlots.backgroundCheck().insertRows(rows)) {
                byPerson.put(check.PW_Contact__c, check);
            }
            return byPerson;
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
    }

    @IsTest
    static void rtAHiddenParentShowsNoName() {
        User sam = officer();
        Contact hidden = person('Hidden', UserInfo.getUserId());
        Contact shown = person('Ruiz', sam.Id);
        checksFor(new List<Contact>{ hidden, shown }, sam.Id);
        System.runAs(sam) {
            Map<Id, String> names = new Map<Id, String>();
            List<PW_BackgroundCheckViewDto> views = new PW_ProviderSlotsChecksService().listBackgroundChecks(null);
            for (PW_BackgroundCheckViewDto view : views) {
                names.put(view.contactId, view.contactName);
            }
            Assert.areEqual(2, views.size(), 'Both checks come back');
            Assert.isTrue(names.get(shown.Id).contains('Ruiz'), 'The name of a person Sam can open shows');
            Assert.isNull(names.get(hidden.Id), 'The name of a person Sam cannot open is blank');
        }
    }

    @IsTest
    static void rtAReviewedCheckOfAHiddenPersonShowsNoName() {
        User sam = officer();
        Contact hidden = person('Hidden', UserInfo.getUserId());
        Contact shown = person('Ruiz', sam.Id);
        Map<Id, PW_Background_Check__c> byPerson = checksFor(new List<Contact>{ hidden, shown }, sam.Id);
        System.runAs(sam) {
            PW_IProviderSlotsChecksService service = new PW_ProviderSlotsChecksService();
            PW_BackgroundCheckViewDto hiddenView = service.reviewBackgroundCheck(clear(byPerson.get(hidden.Id).Id));
            PW_BackgroundCheckViewDto shownView = service.reviewBackgroundCheck(clear(byPerson.get(shown.Id).Id));
            Assert.areEqual('Clear', hiddenView.status, 'The review is saved for the hidden person too');
            Assert.isNull(hiddenView.contactName, 'The name of a person Sam cannot open is blank');
            Assert.isTrue(shownView.contactName.contains('Ruiz'), 'The name of a person Sam can open shows');
        }
    }

    // RT-45 template: the platform behavior the rule exists for. If this fails, tell the conductor.
    @IsTest
    static void platformStillAnswersHiddenParentFields() {
        User sam = officer();
        Contact hidden = person('Hidden', UserInfo.getUserId());
        checksFor(new List<Contact>{ hidden }, sam.Id);
        System.runAs(sam) {
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM Contact WHERE Id = :hidden.Id WITH USER_MODE],
                'Sam cannot open the Contact'
            );
            PW_Background_Check__c row = [
                SELECT PW_Contact__r.Name, PW_Contact__r.Email
                FROM PW_Background_Check__c
                WITH USER_MODE
                LIMIT 1
            ];
            Assert.isNotNull(row.PW_Contact__r?.Name, 'RT-45: user mode still answers a hidden parent name');
            Assert.isNull(row.PW_Contact__r?.Email, 'RT-45: user mode answers a hidden parent name, not its Email');
        }
    }

    private static PW_CheckReviewDto clear(Id checkId) {
        PW_CheckReviewDto review = new PW_CheckReviewDto();
        review.checkId = checkId;
        review.outcome = 'Clear';
        return review;
    }
}
