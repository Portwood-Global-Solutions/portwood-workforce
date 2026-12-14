/**
 * RT-45 (docs/security/templates/rt-lookup-parent-fields.md): ProviderSlots.listExpenseClaims and
 * exportPayoutCsv show a person's name only for Contacts the caller can read. Records come from
 * PW_TestDataFactory. An admin owns the hidden Contact and shares it with no one; the coordinator owns
 * the shown Contact.
 */
@IsTest(testFor='ApexClass:PW_ProviderSlotsStipendsService, ApexClass:PW_ReadableRecords')
private class PW_ProviderSlotsStipendsLookupNamesTest {
    private static User coordinator() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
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

    // Submitted claims are saved the way Portwood saves them: with the guard on.
    private static void claimsFor(List<Contact> people) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Expense_Claim__c.PW_Contact__c => person.Id,
                    PW_Expense_Claim__c.PW_Category__c => 'Supplies',
                    PW_Expense_Claim__c.PW_Amount__c => 20,
                    PW_Expense_Claim__c.PW_Spent_On__c => Date.today(),
                    PW_Expense_Claim__c.PW_Status__c => 'Submitted'
                }
            );
        }
        PW_ProviderSlotsGuard.turnOn();
        try {
            PW_TestDataFactoryProviderSlots.expenseClaim().insertRows(rows);
        } finally {
            PW_ProviderSlotsGuard.turnOff();
        }
    }

    private static Id batchFor(List<Contact> people) {
        PW_Payout_Batch__c batch = PW_TestDataFactoryProviderSlots.payoutBatch()
            .insertRows(
                new List<Map<SObjectField, Object>>{
                    new Map<SObjectField, Object>{
                        PW_Payout_Batch__c.PW_Status__c => 'Sent',
                        PW_Payout_Batch__c.PW_Period_Start__c => Date.today(),
                        PW_Payout_Batch__c.PW_Period_End__c => Date.today()
                    }
                }
            )[0];
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : people) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Payout__c.PW_Payout_Batch__c => batch.Id,
                    PW_Payout__c.PW_Contact__c => person.Id,
                    PW_Payout__c.PW_Amount__c => 30,
                    PW_Payout__c.PW_Status__c => 'Sent'
                }
            );
        }
        PW_TestDataFactoryProviderSlots.payout().insertRows(rows);
        return batch.Id;
    }

    @IsTest
    static void rtAHiddenParentShowsNoName() {
        User casey = coordinator();
        Contact hidden = person('Hidden', UserInfo.getUserId());
        Contact shown = person('Ruiz', casey.Id);
        claimsFor(new List<Contact>{ hidden, shown });
        System.runAs(casey) {
            List<PW_ExpenseClaimViewDto> views = new PW_ProviderSlotsStipendsService().listExpenseClaims(null);
            Set<String> names = new Set<String>();
            for (PW_ExpenseClaimViewDto view : views) {
                names.add(view.contactName);
            }
            Assert.areEqual(2, views.size(), 'Both claims come back');
            Assert.areEqual(2, names.size(), 'One name and one blank');
            Assert.isTrue(names.contains(null), 'The name of a person Casey cannot open is blank');
            for (String name : names) {
                Assert.isFalse(name?.contains('Hidden') == true, 'The hidden name never shows');
            }
        }
    }

    @IsTest
    static void rtTheCsvNamesOnlyPeopleTheCallerCanOpen() {
        User casey = coordinator();
        Contact hidden = person('Hidden', UserInfo.getUserId());
        Contact shown = person('Ruiz', casey.Id);
        Id batchId = batchFor(new List<Contact>{ hidden, shown });
        PW_FileLinkDto link;
        System.runAs(casey) {
            link = new PW_ProviderSlotsStipendsService().exportPayoutCsv(batchId);
        }
        String csv = [SELECT VersionData FROM ContentVersion WHERE Id = :link.contentVersionId WITH SYSTEM_MODE]
            .VersionData.toString();
        Assert.areEqual(3, csv.trim().split('\r\n').size(), 'A header and both payouts');
        Assert.isTrue(csv.contains('Ruiz'), 'The name of a person Casey can open is in the file');
        Assert.isFalse(csv.contains('Hidden'), 'The name of a person Casey cannot open is not');
    }

    // RT-45 template: the platform behavior the rule exists for. If this fails, tell the conductor.
    @IsTest
    static void platformStillAnswersHiddenParentFields() {
        User casey = coordinator();
        Contact hidden = person('Hidden', UserInfo.getUserId());
        claimsFor(new List<Contact>{ hidden });
        System.runAs(casey) {
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM Contact WHERE Id = :hidden.Id WITH USER_MODE],
                'Casey cannot open the Contact'
            );
            PW_Expense_Claim__c row = [
                SELECT PW_Contact__r.Name, PW_Contact__r.Email
                FROM PW_Expense_Claim__c
                WITH USER_MODE
                LIMIT 1
            ];
            Assert.isNotNull(row.PW_Contact__r?.Name, 'RT-45: user mode still answers a hidden parent name');
            Assert.isNull(row.PW_Contact__r?.Email, 'RT-45: user mode answers a hidden parent name, not its Email');
        }
    }
}
