/**
 * Reads for the spreadsheet importer: Import Batches and their Rows, and the Contacts, Programs,
 * and Roles a row is matched to. Every query runs in user mode with bind variables. Field lists
 * for Contacts come from the importer's fixed allow-list, never from the file.
 */
public inherited sharing class PW_ImportSheetsSelector extends PW_Selector {
    private static final Integer MAX_ROWS = 10000;

    /**
     * The Import Batch object.
     * @return PW_Import_Batch__c
     */
    protected override Schema.SObjectType getSObjectType() {
        return PW_Import_Batch__c.SObjectType;
    }

    /**
     * The batch fields the importer needs.
     * @return the fields
     */
    protected override List<Schema.SObjectField> getFields() {
        return new List<Schema.SObjectField>{
            PW_Import_Batch__c.Name,
            PW_Import_Batch__c.PW_Kind__c,
            PW_Import_Batch__c.PW_Source__c,
            PW_Import_Batch__c.PW_Status__c,
            PW_Import_Batch__c.PW_Target_Object__c,
            PW_Import_Batch__c.PW_File_Id__c,
            PW_Import_Batch__c.PW_Started_At__c,
            PW_Import_Batch__c.PW_Completed_At__c
        };
    }

    /**
     * Rows of a batch with some statuses, in file order.
     * @param batchId the batch
     * @param statuses the row statuses to read
     * @param maxRows the most rows to read
     * @return the rows
     */
    public List<PW_Import_Row__c> selectRows(Id batchId, Set<String> statuses, Integer maxRows) {
        Integer rowLimit = Math.min(maxRows, MAX_ROWS);
        return [
            SELECT Id, PW_Row_Index__c, PW_Raw_Json__c, PW_Status__c, PW_Record_Id__c, PW_Change__c, PW_Before_Json__c
            FROM PW_Import_Row__c
            WHERE PW_Import_Batch__c = :batchId AND PW_Status__c IN :statuses
            WITH USER_MODE
            ORDER BY PW_Row_Index__c ASC, Id ASC
            LIMIT :rowLimit
        ];
    }

    /**
     * Some rows of a batch with some statuses, in file order.
     * @param batchId the batch
     * @param rowIds the rows
     * @param statuses the row statuses to read
     * @return the rows
     */
    public List<PW_Import_Row__c> selectRowsById(Id batchId, Set<Id> rowIds, Set<String> statuses) {
        return [
            SELECT Id, PW_Row_Index__c, PW_Raw_Json__c, PW_Status__c, PW_Record_Id__c, PW_Change__c, PW_Before_Json__c
            FROM PW_Import_Row__c
            WHERE PW_Import_Batch__c = :batchId AND Id IN :rowIds AND PW_Status__c IN :statuses
            WITH USER_MODE
            ORDER BY PW_Row_Index__c ASC, Id ASC
        ];
    }

    /**
     * A batch's pending rows, for the import job.
     * @param batchId the batch
     * @return the query locator
     */
    public Database.QueryLocator pendingRowsLocator(Id batchId) {
        return Database.getQueryLocatorWithBinds(
            'SELECT Id FROM PW_Import_Row__c WHERE PW_Import_Batch__c = :batchId AND PW_Status__c = \'Pending\' ORDER BY PW_Row_Index__c ASC',
            new Map<String, Object>{ 'batchId' => batchId },
            AccessLevel.USER_MODE
        );
    }

    /**
     * How many rows of a batch have each status.
     * @param batchId the batch
     * @return rows with status and total
     */
    public List<AggregateResult> countRowsByStatus(Id batchId) {
        return [
            SELECT PW_Status__c status, PW_Change__c change, COUNT(Id) total
            FROM PW_Import_Row__c
            WHERE PW_Import_Batch__c = :batchId
            WITH USER_MODE
            GROUP BY PW_Status__c, PW_Change__c
        ];
    }

    /**
     * Contacts by email, with the importer's Contact fields. When two Contacts share an email, the
     * older one is the match.
     * @param emails the emails, lower case
     * @param fields Contact field API names from the importer's allow-list
     * @return the Contacts the running user can see, by lower-case email
     */
    public Map<String, Contact> contactsByEmail(Set<String> emails, Set<String> fields) {
        Map<String, Contact> people = new Map<String, Contact>();
        if (emails.isEmpty()) {
            return people;
        }
        Set<String> names = new Set<String>{ 'Id', 'Email' };
        names.addAll(fields);
        List<Contact> found = Database.queryWithBinds(
            'SELECT ' +
                String.join(new List<String>(names), ', ') +
                ' FROM Contact WHERE Email IN :emails ORDER BY CreatedDate ASC, Id ASC',
            new Map<String, Object>{ 'emails' => emails },
            AccessLevel.USER_MODE
        );
        for (Contact person : found) {
            String email = person.Email.toLowerCase();
            people.put(email, people.get(email) ?? person);
        }
        return people;
    }

    /**
     * Program and Role Ids by name, for the lookup columns of an import.
     * @param programs Program names
     * @param roles Role names
     * @return the Ids the running user can see, keyed by field API name plus lower-case name
     */
    public Map<String, Id> idsByName(Set<String> programs, Set<String> roles) {
        List<SObject> found = new List<SObject>();
        if (!programs.isEmpty()) {
            found.addAll(
                [SELECT Id, Name FROM PW_Program__c WHERE Name IN :programs WITH USER_MODE ORDER BY CreatedDate DESC]
            );
        }
        if (!roles.isEmpty()) {
            found.addAll(
                [SELECT Id, Name FROM PW_Role__c WHERE Name IN :roles WITH USER_MODE ORDER BY CreatedDate DESC]
            );
        }
        Map<String, Id> ids = new Map<String, Id>();
        for (SObject record : found) {
            String field = record.getSObjectType() == PW_Program__c.SObjectType ? 'PW_Program__c' : 'PW_Role__c';
            ids.put(field + ((String) record.get('Name')).toLowerCase(), record.Id);
        }
        return ids;
    }
}
