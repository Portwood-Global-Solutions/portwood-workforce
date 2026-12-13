/**
 * Reads people for the People directory (listPeople). Every query runs in user mode, so a person
 * finds only the Contacts their access lets them see, and the search text is always a bind value.
 */
public inherited sharing class PW_PeopleDirectorySelector {
    /**
     * One page of Contacts whose name or email is like the pattern, by last name and then first
     * name.
     * @param pattern a LIKE pattern, with % and _ in the person's text already escaped
     * @param chapterId only this chapter's people, or null for every chapter the user can see
     * @param window how many rows to skip first, and the most to return
     * @return the Contacts, with their chapter's name
     */
    public List<Contact> selectMatching(String pattern, Id chapterId, Window window) {
        Integer maxRows = window.maxRows;
        Integer skipRows = window.skipRows;
        if (chapterId == null) {
            return [
                SELECT Id, Name, Email, PW_Volunteer_Status__c, PW_Chapter__r.Name
                FROM Contact
                WHERE Name LIKE :pattern OR Email LIKE :pattern
                WITH USER_MODE
                ORDER BY LastName, FirstName, Id
                LIMIT :maxRows
                OFFSET :skipRows
            ];
        }
        return [
            SELECT Id, Name, Email, PW_Volunteer_Status__c, PW_Chapter__r.Name
            FROM Contact
            WHERE (Name LIKE :pattern OR Email LIKE :pattern) AND PW_Chapter__c = :chapterId
            WITH USER_MODE
            ORDER BY LastName, FirstName, Id
            LIMIT :maxRows
            OFFSET :skipRows
        ];
    }

    /**
     * Which rows of the answer to read: skip some, then read at most so many.
     */
    public class Window {
        /** The most rows to return. */
        public Integer maxRows;
        /** How many rows to skip first. */
        public Integer skipRows;

        /**
         * A window of rows.
         * @param maxRows the most rows to return
         * @param skipRows how many rows to skip first
         */
        public Window(Integer maxRows, Integer skipRows) {
            this.maxRows = maxRows;
            this.skipRows = skipRows;
        }
    }
}
