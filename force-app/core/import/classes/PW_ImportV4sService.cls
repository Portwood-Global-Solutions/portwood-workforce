/**
 * The V4s part of the Import service: finds Volunteers for Salesforce (V4S) and stages its jobs,
 * shifts, and hours as Import Rows for a later move into Portwood objects.
 *
 * Portwood never depends on V4S. This class names V4S objects and fields only as strings, checks
 * each one exists with a describe call before using it, and reads them through dynamic queries in
 * PW_ImportV4sSelector, so the package installs and runs in orgs with or without V4S. Every read
 * and write runs in user mode: a user who cannot see V4S records sees counts of 0.
 */
public with sharing class PW_ImportV4sService implements PW_IImportV4sService {
    @TestVisible
    private static final String LABEL_NO_V4S = 'PW_Error_Mig_No_V4s';
    @TestVisible
    private static final String KIND_V4S = 'Volunteers for Salesforce';
    /** The most V4S records of each kind one batch stages; the rows stay under the DML row limit. */
    @TestVisible
    private static final Integer MAX_PER_KIND = 3000;

    @TestVisible
    private static final String JOB = 'GW_Volunteers__Volunteer_Job__c';
    @TestVisible
    private static final String SHIFT = 'GW_Volunteers__Volunteer_Shift__c';
    @TestVisible
    private static final String HOURS = 'GW_Volunteers__Volunteer_Hours__c';
    private static final String VOLUNTEER_STATUS = 'GW_Volunteers__Volunteer_Status__c';
    private static final String HOURS_CONTACT = 'GW_Volunteers__Contact__c';

    /** The V4S fields copied into each row, by object; a field missing from the org is left out. */
    @TestVisible
    private static final Map<String, List<String>> FIELDS_OF = new Map<String, List<String>>{
        JOB => new List<String>{
            'Name',
            'GW_Volunteers__Campaign__c',
            'GW_Volunteers__Description__c',
            'GW_Volunteers__Inactive__c',
            'GW_Volunteers__Display_on_Website__c'
        },
        SHIFT => new List<String>{
            'Name',
            'GW_Volunteers__Volunteer_Job__c',
            'GW_Volunteers__Start_Date_Time__c',
            'GW_Volunteers__Duration__c',
            'GW_Volunteers__Desired_Number_of_Volunteers__c',
            'GW_Volunteers__Description__c'
        },
        HOURS => new List<String>{
            HOURS_CONTACT,
            'GW_Volunteers__Volunteer_Job__c',
            'GW_Volunteers__Volunteer_Shift__c',
            'GW_Volunteers__Start_Date__c',
            'GW_Volunteers__Hours_Worked__c',
            'GW_Volunteers__Status__c',
            'GW_Volunteers__Number_of_Volunteers__c'
        }
    };

    private final PW_ImportV4sSelector selector;
    /** The objects and the Contact field this instance looks for; tests point them at standard ones. */
    @TestVisible
    private List<String> objectNames = new List<String>{ JOB, SHIFT, HOURS };
    @TestVisible
    private String statusField = VOLUNTEER_STATUS;

    /** Builds the service with its selector. */
    public PW_ImportV4sService() {
        this.selector = new PW_ImportV4sSelector();
    }

    /**
     * Whether V4S is installed, and how many of its records the running user can see.
     * @return installed false and every count 0 when V4S is not in the org
     */
    public PW_V4sDetectionDto detectV4s() {
        PW_V4sDetectionDto detection = new PW_V4sDetectionDto();
        Map<String, Schema.DescribeSObjectResult> found = describe();
        detection.installed = found != null;
        detection.jobs = count(found, objectNames[0]);
        detection.shifts = count(found, objectNames[1]);
        detection.hours = count(found, objectNames[2]);
        detection.volunteers = countVolunteers(detection.installed);
        return detection;
    }

    /**
     * Stages every V4S job, shift, and hours record the user can see as a Pending Import Row under
     * one new Import Batch. Nothing is moved into Portwood objects yet.
     * @return the staged batch
     */
    public PW_ImportPreviewDto stageV4sMigration() {
        Map<String, Schema.DescribeSObjectResult> found = describe();
        if (found == null) {
            throw PW_Exception.validation(LABEL_NO_V4S, 'Volunteers for Salesforce is not installed');
        }
        List<PW_Import_Row__c> rows = new List<PW_Import_Row__c>();
        for (String objectName : objectNames) {
            rows.addAll(toRows(objectName, read(found.get(objectName)), rows.size()));
        }
        PW_Import_Batch__c batch = new PW_Import_Batch__c(
            Name = KIND_V4S,
            PW_Source__c = KIND_V4S,
            PW_Kind__c = KIND_V4S,
            PW_Status__c = 'Draft'
        );
        Database.insert(batch, AccessLevel.USER_MODE);
        for (PW_Import_Row__c row : rows) {
            row.PW_Import_Batch__c = batch.Id;
        }
        Database.insert(rows, AccessLevel.USER_MODE);

        PW_ImportPreviewDto preview = new PW_ImportPreviewDto();
        preview.batchId = batch.Id;
        preview.kind = KIND_V4S;
        preview.status = batch.PW_Status__c;
        preview.rowCount = rows.size();
        preview.columns = new List<PW_ColumnMappingDto>();
        preview.likelyDuplicates = 0;
        preview.issues = new List<PW_ImportRowIssueDto>();
        return preview;
    }

    /**
     * Describes the three V4S objects with no compile-time reference to them.
     * @return the describes by object name, or null when any of them is missing
     */
    private Map<String, Schema.DescribeSObjectResult> describe() {
        Map<String, Schema.DescribeSObjectResult> found = new Map<String, Schema.DescribeSObjectResult>();
        try {
            for (
                Schema.DescribeSObjectResult each : Schema.describeSObjects(
                    objectNames,
                    SObjectDescribeOptions.DEFERRED
                )
            ) {
                found.put(each.getName().toLowerCase(), each);
            }
        } catch (InvalidParameterValueException missing) {
            return null;
        }
        Map<String, Schema.DescribeSObjectResult> byName = new Map<String, Schema.DescribeSObjectResult>();
        for (String objectName : objectNames) {
            byName.put(objectName, found.get(objectName.toLowerCase()));
        }
        return byName;
    }

    private Integer count(Map<String, Schema.DescribeSObjectResult> found, String objectName) {
        Schema.DescribeSObjectResult objectDescribe = found?.get(objectName);
        if (objectDescribe == null || !objectDescribe.isAccessible()) {
            return 0;
        }
        return selector.countRecords(objectDescribe.getName(), null);
    }

    private Integer countVolunteers(Boolean installed) {
        Schema.DescribeSObjectResult contacts = Contact.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED);
        Schema.SObjectField status = installed ? contacts.fields.getMap().get(statusField) : null;
        if (status == null || !status.getDescribe().isAccessible() || !contacts.isAccessible()) {
            return 0;
        }
        return selector.countRecords('Contact', status.getDescribe().getName());
    }

    private List<SObject> read(Schema.DescribeSObjectResult objectDescribe) {
        if (!objectDescribe.isAccessible()) {
            return new List<SObject>();
        }
        List<SObject> records = selector.selectRecords(
            objectDescribe.getName(),
            presentFields(objectDescribe),
            MAX_PER_KIND + 1
        );
        if (records.size() > MAX_PER_KIND) {
            throw PW_Exception.validation(
                'PW_Error_Too_Many',
                objectDescribe.getName() + ' has more than ' + MAX_PER_KIND + ' records'
            );
        }
        return records;
    }

    /**
     * The object's copied fields that exist in this org and the user can read.
     * @param objectDescribe the object
     * @return the field API names
     */
    @TestVisible
    private static List<String> presentFields(Schema.DescribeSObjectResult objectDescribe) {
        Map<String, Schema.SObjectField> fields = objectDescribe.fields.getMap();
        List<String> present = new List<String>();
        List<String> wanted = FIELDS_OF.get(objectDescribe.getName()) ?? new List<String>();
        for (String field : wanted) {
            Schema.SObjectField token = fields.get(field);
            if (token != null && token.getDescribe().isAccessible()) {
                present.add(token.getDescribe().getName());
            }
        }
        return present;
    }

    /**
     * One Pending row per record, holding the record's object, Id, and copied values as JSON.
     * @param objectName the V4S object
     * @param records the records
     * @param offset the rows already built, so row numbers run on across kinds
     * @return the rows, not yet saved
     */
    @TestVisible
    private static List<PW_Import_Row__c> toRows(String objectName, List<SObject> records, Integer offset) {
        List<PW_Import_Row__c> rows = new List<PW_Import_Row__c>();
        for (SObject record : records) {
            Map<String, Object> values = new Map<String, Object>(record.getPopulatedFieldsAsMap());
            values.put('sourceObject', objectName);
            Object contactId = values.get(HOURS_CONTACT);
            rows.add(
                new PW_Import_Row__c(
                    PW_Row_Index__c = offset + rows.size() + 1,
                    PW_Status__c = 'Pending',
                    PW_Raw_Json__c = JSON.serialize(values),
                    PW_Matched_Contact__c = (Id) contactId
                )
            );
        }
        return rows;
    }
}
