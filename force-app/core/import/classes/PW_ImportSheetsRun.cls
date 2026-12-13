/**
 * Imports some rows of a spreadsheet batch: builds one record per row, matches people by email and
 * programs and roles by name, saves in user mode with the target object's triggers bypassed, and
 * marks each row Imported, Skipped, or Problem. Part of the spreadsheet importer
 * (PW_ImportSheetsService).
 */
public inherited sharing class PW_ImportSheetsRun {
    public static final String PENDING = 'Pending';
    public static final String IMPORTED = 'Imported';
    public static final String CREATED = 'Created';
    public static final String UPDATED = 'Updated';
    private static final String LABEL_EMAIL_FORMAT = 'PW_Error_Email_Format';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final Integer TEXT_MAX = 255;
    private static final String EMAIL = PW_ImportSheetsMapping.EMAIL;
    private static final Set<String> LOOKUP_FIELDS = new Set<String>{ 'PW_Program__c', 'PW_Role__c' };

    /** The object each kind fills. */
    public static final Map<String, Schema.SObjectType> TARGET_OF = new Map<String, Schema.SObjectType>{
        PW_ImportSheetsMapping.KIND_VOLUNTEERS => Contact.SObjectType,
        PW_ImportSheetsMapping.KIND_HOURS => PW_Time_Entry__c.SObjectType,
        PW_ImportSheetsMapping.KIND_SHIFTS => PW_Shift__c.SObjectType
    };

    private final PW_ImportSheetsSelector selector;
    private final PW_ImportSheetsMapping mapping;
    private final Schema.SObjectType target;
    private final Boolean fillsPeople;
    private final Map<String, Contact> people = new Map<String, Contact>();
    private final Map<String, Id> lookups = new Map<String, Id>();
    private final PW_ImportRunResultDto counts;

    /**
     * Builds a run for one batch with its saved column matches.
     * @param batch the Import Batch
     * @param selector the importer's selector
     */
    public PW_ImportSheetsRun(PW_Import_Batch__c batch, PW_ImportSheetsSelector selector) {
        this.selector = selector;
        String saved = new PW_ImportJob.MappingStore().read(batch.Id);
        this.mapping = (PW_ImportSheetsMapping) JSON.deserialize(saved ?? '{}', PW_ImportSheetsMapping.class);
        this.target = TARGET_OF.get(batch.PW_Kind__c);
        this.fillsPeople = target == Contact.SObjectType;
        this.counts = PW_ImportSheetsResults.result(batch.Id, batch.PW_Status__c);
    }

    /**
     * Imports the rows and saves what each one did.
     * @param rows pending rows of the batch
     * @return what the rows did
     */
    public PW_ImportRunResultDto importRows(List<PW_Import_Row__c> rows) {
        List<Map<String, String>> values = new List<Map<String, String>>();
        for (PW_Import_Row__c row : rows) {
            values.add((Map<String, String>) JSON.deserialize(row.PW_Raw_Json__c ?? '{}', Map<String, String>.class));
        }
        findMatches(values);
        Map<Boolean, List<SObject>> records = new Map<Boolean, List<SObject>>{
            true => new List<SObject>(),
            false => new List<SObject>()
        };
        Map<Boolean, List<PW_Import_Row__c>> sources = new Map<Boolean, List<PW_Import_Row__c>>{
            true => new List<PW_Import_Row__c>(),
            false => new List<PW_Import_Row__c>()
        };
        for (Integer i = 0; i < rows.size(); i++) {
            SObject record = build(rows[i], values[i]);
            if (record != null) {
                records.get(record.Id == null).add(record);
                sources.get(record.Id == null).add(rows[i]);
            }
        }
        String objectName = String.valueOf(target);
        PW_TriggerHandler.bypass(objectName);
        recordSaves(sources.get(true), Database.insert(records.get(true), false, AccessLevel.USER_MODE));
        recordSaves(sources.get(false), Database.update(records.get(false), false, AccessLevel.USER_MODE));
        PW_TriggerHandler.clearBypass(objectName);
        Database.update(rows, AccessLevel.USER_MODE);
        return counts;
    }

    private void findMatches(List<Map<String, String>> values) {
        Set<String> fields = new Set<String>(mapping.fieldOf.values());
        fields.retainAll(PW_ImportSheetsMapping.FIELDS_OF.get(PW_ImportSheetsMapping.KIND_VOLUNTEERS).keySet());
        people.putAll(selector.contactsByEmail(mapping.valuesOf(values, EMAIL), fields));
        lookups.putAll(
            selector.idsByName(mapping.valuesOf(values, 'PW_Program__c'), mapping.valuesOf(values, 'PW_Role__c'))
        );
    }

    private SObject build(PW_Import_Row__c row, Map<String, String> values) {
        String emailColumn = mapping.columnFor(EMAIL);
        String email = values.get(emailColumn)?.trim().toLowerCase();
        Contact person = people.get(email);
        String problem = problemWith(emailColumn, email, person);
        if (problem != null) {
            return markProblem(row, PW_Exception.labelText(problem));
        }
        Boolean known = fillsPeople && person != null;
        if (known && mapping.duplicateAction == PW_ImportSheetsMapping.SKIP) {
            row.PW_Status__c = 'Skipped';
            row.PW_Matched_Contact__c = person.Id;
            counts.skipped++;
            return null;
        }
        row.PW_Matched_Contact__c = person?.Id;
        Boolean updates = known && mapping.duplicateAction == PW_ImportSheetsMapping.UPDATE_EXISTING;
        try {
            return fill(row, values, updates ? person : null);
        } catch (Exception error) {
            return markProblem(row, PW_Exception.labelText(PW_Exception.LABEL_VALIDATION));
        }
    }

    private String problemWith(String emailColumn, String email, Contact person) {
        if (emailColumn != null && !PW_ImportSheetsValues.isEmail(email)) {
            return LABEL_EMAIL_FORMAT;
        }
        return !fillsPeople && emailColumn != null && person == null ? LABEL_NOT_FOUND : null;
    }

    private SObject fill(PW_Import_Row__c row, Map<String, String> values, Contact existing) {
        SObject record = existing == null ? target.newSObject() : target.newSObject(existing.Id);
        Map<String, Object> before = new Map<String, Object>();
        for (String column : mapping.fieldOf.keySet()) {
            String field = mapping.fieldOf.get(column);
            Object value = field == null ? null : valueFor(field, values.get(column), row);
            if (value != null && existing?.get(field) != value) {
                before.put(field, existing?.get(field));
                record.put(field == EMAIL && !fillsPeople ? 'PW_Contact__c' : field, value);
            }
        }
        row.PW_Before_Json__c = existing == null ? null : JSON.serialize(before);
        PW_ImportSheetsValues.fillDefaults(record);
        return record;
    }

    private Object valueFor(String field, String text, PW_Import_Row__c row) {
        if (field == EMAIL && !fillsPeople) {
            return row.PW_Matched_Contact__c;
        }
        if (LOOKUP_FIELDS.contains(field)) {
            return String.isBlank(text) ? null : lookups.get(field + text.trim().toLowerCase());
        }
        return PW_ImportSheetsValues.coerce(target, field, text);
    }

    private SObject markProblem(PW_Import_Row__c row, String message) {
        row.PW_Status__c = 'Problem';
        row.PW_Problem__c = message.left(TEXT_MAX);
        counts.failed++;
        return null;
    }

    private void recordSaves(List<PW_Import_Row__c> rows, List<Database.SaveResult> saves) {
        for (Integer i = 0; i < saves.size(); i++) {
            PW_Import_Row__c row = rows[i];
            if (!saves[i].isSuccess()) {
                markProblem(row, saves[i].getErrors()[0].getMessage());
                continue;
            }
            Boolean isUpdate = row.PW_Before_Json__c != null;
            row.PW_Status__c = IMPORTED;
            row.PW_Record_Id__c = saves[i].getId();
            row.PW_Change__c = isUpdate ? UPDATED : CREATED;
            counts.created += isUpdate ? 0 : 1;
            counts.updated += isUpdate ? 1 : 0;
        }
    }
}
