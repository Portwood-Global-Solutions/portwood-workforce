/**
 * Tests for PW_RetentionNotesSelector: user-mode reads of notes and tags, and a refusal for a user
 * without access.
 */
@IsTest(testFor='ApexClass:PW_RetentionNotesSelector')
private class PW_RetentionNotesSelectorTest {
    @IsTest
    static void aCoordinatorReadsNotesAndTags() {
        User staff = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>{ 'PW_Coordinator' });
        System.runAs(staff) {
            Contact person = PW_TestDataFactory.contact().insertOne();
            PW_TestDataFactoryEngagement.staffNote().withContact(person.Id).insertMany(2);
            PW_Tag__c tag = PW_TestDataFactoryEngagement.tag().put('Name', 'Driver').insertOne();
            PW_TestDataFactoryEngagement.tagLink().withTag(tag.Id).put('PW_Contact__c', person.Id).insertOne();
            PW_RetentionNotesSelector selector = new PW_RetentionNotesSelector();
            Assert.areEqual(2, selector.contactWithNotes(person.Id).PW_Staff_Notes__r.size(), 'Both notes');
            Assert.isNull(selector.contactWithNotes(PW_RestTestSupport.ids(1)[0]), 'No such person');
            Assert.areEqual(
                tag.Id,
                selector.tagIdsByLowerName(new Set<String>{ 'DRIVER' }).get('driver'),
                'Names match without case'
            );
            Assert.areEqual(1, selector.linkKeys(new Set<Id>{ tag.Id }, new Set<Id>{ person.Id }).size(), 'The link');
            Assert.areEqual(1, selector.allTags().size(), 'Every tag');
            Assert.areEqual(1, selector.linkCounts(new Set<Id>{ tag.Id }).get(tag.Id), 'One use');
        }
    }

    @IsTest
    static void aUserWithoutAccessReadsNothing() {
        Contact person = PW_TestDataFactory.contact().insertOne();
        User outsider = PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
        System.runAs(outsider) {
            try {
                new PW_RetentionNotesSelector().contactWithNotes(person.Id);
                Assert.fail('User mode refuses an object the user cannot read');
            } catch (QueryException error) {
                Assert.isNotNull(error.getMessage(), 'The query is refused');
            }
        }
    }
}
