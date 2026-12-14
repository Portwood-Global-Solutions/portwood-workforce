/**
 * Tests PW_ReadableRecords (PLT-019) and holds the RT-45 red-team template
 * (docs/security/templates/rt-lookup-parent-fields.md) as passing tests of the helper. Records come
 * from PW_TestDataFactory; an admin owns the hidden records and shares them with no one.
 */
@IsTest(testFor='ApexClass:PW_ReadableRecords')
private class PW_ReadableRecordsTest {
    private static final String PROFILE = 'Minimum Access - Salesforce';

    private static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    private static User persona(String access) {
        return PW_TestDataFactory.createUser(PROFILE, new List<String>{ access });
    }

    private static Contact person(String lastName) {
        return PW_TestDataFactory.createContacts(
            new List<Map<SObjectField, Object>>{
                new Map<SObjectField, Object>{
                    Contact.LastName => lastName,
                    Contact.Email => lastName.toLowerCase() + '@example.org'
                }
            }
        )[0];
    }

    // Ids that name no record: they still cost their type's one query.
    private static List<Id> madeUpIds(Schema.SObjectType type, Integer count) {
        String prefix = type.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
        List<Id> made = new List<Id>();
        for (Integer i = 1; i <= count; i++) {
            made.add(Id.valueOf(prefix + String.valueOf(i).leftPad(12, '0')));
        }
        return made;
    }

    @IsTest
    static void answersOnlyTheContactsAndPlacementsTheUserCanRead() {
        User chapterLead = persona('PW_Chapter_Coordinator');
        Contact hidden;
        Contact own;
        List<PW_Placement__c> placements;
        System.runAs(admin()) {
            hidden = person('Hidden');
            placements = PW_TestDataFactoryScheduling.placement().insertMany(2);
            update new PW_Placement__c(Id = placements[1].Id, OwnerId = chapterLead.Id);
        }
        System.runAs(chapterLead) {
            own = person('Ruiz');
        }
        System.runAs(chapterLead) {
            Integer queries = Limits.getQueries();
            Set<Id> answer = PW_ReadableRecords.readable(
                new Set<Id>{ hidden.Id, own.Id, placements[0].Id, placements[1].Id, null }
            );
            Assert.areEqual(
                new Set<Id>{ own.Id, placements[1].Id },
                answer,
                'Only the Contact and Placement the user owns'
            );
            Assert.areEqual(2, Limits.getQueries() - queries, 'One query per object type');
        }
    }

    @IsTest
    static void aTypeWithoutReadAndAnEmptySetAnswerNoneWithoutAQuery() {
        User nobody = PW_TestDataFactory.createUser(PROFILE, new List<String>());
        List<PW_Placement__c> placements;
        System.runAs(admin()) {
            placements = PW_TestDataFactoryScheduling.placement().insertMany(2);
        }
        System.runAs(nobody) {
            Integer queries = Limits.getQueries();
            Assert.isTrue(
                PW_ReadableRecords.readable(new Map<Id, SObject>(placements).keySet()).isEmpty(),
                'No Read on Placement answers none'
            );
            Assert.isTrue(PW_ReadableRecords.readable(new Set<Id>()).isEmpty(), 'An empty set answers none');
            Assert.isTrue(PW_ReadableRecords.readable(null).isEmpty(), 'Null answers none');
            Assert.areEqual(0, Limits.getQueries() - queries, 'None of these makes a query');
        }
    }

    @IsTest
    static void twoThousandIdsOverThreeTypesCostThreeQueries() {
        Set<Id> recordIds = new Set<Id>();
        recordIds.addAll(madeUpIds(Contact.SObjectType, 700));
        recordIds.addAll(madeUpIds(PW_Placement__c.SObjectType, 700));
        recordIds.addAll(madeUpIds(PW_Payout_Batch__c.SObjectType, 600));
        System.runAs(persona('PW_Coordinator')) {
            Integer queries = Limits.getQueries();
            Assert.isTrue(PW_ReadableRecords.readable(recordIds).isEmpty(), 'Ids that name no record are not readable');
            Assert.areEqual(3, Limits.getQueries() - queries, 'One query for each of the three types');
        }
    }

    // RT-45 template: the answer drops the hidden parent's name, and both rows still come back.
    @IsTest
    static void rtAHiddenParentShowsNoName() {
        User casey = persona('PW_Coordinator');
        Contact hidden;
        Contact shown;
        System.runAs(admin()) {
            hidden = person('Hidden');
        }
        System.runAs(casey) {
            shown = person('Ruiz');
        }
        System.runAs(admin()) {
            PW_Payout_Batch__c batch = PW_TestDataFactoryProviderSlots.payoutBatch().insertOne();
            PW_TestDataFactoryProviderSlots.payout()
                .put('PW_Payout_Batch__c', batch.Id)
                .withContact(hidden.Id)
                .insertOne();
            PW_TestDataFactoryProviderSlots.payout()
                .put('PW_Payout_Batch__c', batch.Id)
                .withContact(shown.Id)
                .insertOne();
        }
        System.runAs(casey) {
            List<PW_Payout__c> rows = [SELECT PW_Contact__c, PW_Contact__r.LastName FROM PW_Payout__c WITH USER_MODE];
            Set<Id> people = new Set<Id>();
            for (PW_Payout__c row : rows) {
                people.add(row.PW_Contact__c);
            }
            Set<Id> readable = PW_ReadableRecords.readable(people);
            Map<Id, String> names = new Map<Id, String>();
            for (PW_Payout__c row : rows) {
                names.put(row.PW_Contact__c, readable.contains(row.PW_Contact__c) ? row.PW_Contact__r.LastName : null);
            }
            Assert.areEqual(2, rows.size(), 'Both rows come back');
            Assert.areEqual('Ruiz', names.get(shown.Id), 'The name of a person Casey can open shows');
            Assert.isNull(names.get(hidden.Id), 'The name of a person Casey cannot open is blank');
        }
    }

    // RT-45 template: the platform behavior the rule exists for. If this fails, tell the conductor.
    @IsTest
    static void platformStillAnswersHiddenParentFields() {
        User casey = persona('PW_Coordinator');
        Contact hidden;
        System.runAs(admin()) {
            hidden = person('Hidden');
            PW_TestDataFactoryProviderSlots.payout().withContact(hidden.Id).insertOne();
        }
        System.runAs(casey) {
            Assert.areEqual(
                0,
                [SELECT COUNT() FROM Contact WHERE Id = :hidden.Id WITH USER_MODE],
                'Casey cannot open the Contact'
            );
            PW_Payout__c row = [
                SELECT PW_Contact__r.Name, PW_Contact__r.Email
                FROM PW_Payout__c
                WITH USER_MODE
                LIMIT 1
            ];
            Assert.isNotNull(row.PW_Contact__r?.Name, 'RT-45: user mode still answers a hidden parent name');
            // Found when PLT-019 first ran: the Name comes back, the Email does not.
            Assert.isNull(row.PW_Contact__r?.Email, 'RT-45: user mode answers a hidden parent name, not its Email');
        }
    }
}
