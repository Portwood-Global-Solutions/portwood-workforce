/**
 * Every query of the Retention Notes part: private staff notes and tags. Each query runs in user
 * mode, so the running user's object, field, and sharing access decide what comes back. Values
 * always go in bind variables.
 */
public inherited sharing class PW_RetentionNotesSelector {
    private static final Integer MAX_ROWS = 2000;
    private static final List<Schema.SObjectField> LINKED_FIELDS = new List<Schema.SObjectField>{
        PW_Tag_Link__c.PW_Contact__c,
        PW_Tag_Link__c.PW_Program__c,
        PW_Tag_Link__c.PW_Role__c,
        PW_Tag_Link__c.PW_Shift__c
    };

    /**
     * Reads one person with their staff notes, newest first.
     * @param contactId the person
     * @return the Contact with its PW_Staff_Notes__r, or null when the user cannot see it
     */
    public Contact contactWithNotes(Id contactId) {
        List<Contact> people = [
            SELECT
                Id,
                (
                    SELECT Id, PW_Body__c, CreatedDate, CreatedBy.Name
                    FROM PW_Staff_Notes__r
                    ORDER BY CreatedDate DESC, Id DESC
                    LIMIT :MAX_ROWS
                )
            FROM Contact
            WHERE Id = :contactId
            WITH USER_MODE
            LIMIT 1
        ];
        return people.isEmpty() ? null : people[0];
    }

    /**
     * Finds tags by name. Salesforce compares names without regard to case.
     * @param names tag names
     * @return the tag Id by lowercase name; when two tags share a name, the oldest wins
     */
    public Map<String, Id> tagIdsByLowerName(Set<String> names) {
        Map<String, Id> tagIds = new Map<String, Id>();
        for (PW_Tag__c tag : [
            SELECT Id, Name
            FROM PW_Tag__c
            WHERE Name IN :names
            WITH USER_MODE
            ORDER BY CreatedDate DESC, Id DESC
            LIMIT :MAX_ROWS
        ]) {
            tagIds.put(tag.Name.toLowerCase(), tag.Id);
        }
        return tagIds;
    }

    /**
     * Reads the links that already join any of these tags to any of these records.
     * @param tagIds the tags
     * @param recordIds people, programs, roles, and shifts
     * @return a key per link and record: the tag Id followed by the record Id
     */
    public Set<String> linkKeys(Set<Id> tagIds, Set<Id> recordIds) {
        Set<String> keys = new Set<String>();
        for (PW_Tag_Link__c link : [
            SELECT Id, PW_Tag__c, PW_Contact__c, PW_Program__c, PW_Role__c, PW_Shift__c
            FROM PW_Tag_Link__c
            WHERE
                PW_Tag__c IN :tagIds
                AND (PW_Contact__c IN :recordIds
                OR PW_Program__c IN :recordIds
                OR PW_Role__c IN :recordIds
                OR PW_Shift__c IN :recordIds)
            WITH USER_MODE
            LIMIT :MAX_ROWS
        ]) {
            for (Schema.SObjectField field : LINKED_FIELDS) {
                keys.add(String.valueOf(link.PW_Tag__c) + link.get(field));
            }
            keys.remove(String.valueOf(link.PW_Tag__c) + null);
        }
        return keys;
    }

    /**
     * Reads every tag, by name.
     * @return the tags
     */
    public List<PW_Tag__c> allTags() {
        return [SELECT Id, Name FROM PW_Tag__c WITH USER_MODE ORDER BY Name ASC, Id ASC LIMIT :MAX_ROWS];
    }

    /**
     * Counts each tag's links in one query.
     * @param tagIds the tags to count
     * @return link count by tag Id, 0 for tags with none
     */
    public Map<Id, Integer> linkCounts(Set<Id> tagIds) {
        Map<Id, Integer> counts = new Map<Id, Integer>();
        for (Id tagId : tagIds) {
            counts.put(tagId, 0);
        }
        for (AggregateResult row : [
            SELECT PW_Tag__c tag, COUNT(Id) total
            FROM PW_Tag_Link__c
            WHERE PW_Tag__c IN :tagIds
            WITH USER_MODE
            GROUP BY PW_Tag__c
            LIMIT :MAX_ROWS
        ]) {
            counts.put((Id) row.get('tag'), (Integer) row.get('total'));
        }
        return counts;
    }
}
