/**
 * Turns spreadsheet text into field values for the spreadsheet importer (PW_ImportSheetsService):
 * emails, dates, date-times, and numbers, the defaults an imported record gets, and the record an
 * undo puts back from a row's old values.
 */
public inherited sharing class PW_ImportSheetsValues {
    private static final Pattern EMAIL_FORMAT = Pattern.compile('^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$');
    private static final Map<String, Schema.DisplayType> TYPE_OF = new Map<String, Schema.DisplayType>();

    /**
     * Whether text is a usable email address.
     * @param value the text, already trimmed
     * @return true for an address of at most 80 characters
     */
    public static Boolean isEmail(String value) {
        return value != null && value.length() <= 80 && EMAIL_FORMAT.matcher(value).matches();
    }

    /**
     * Turns text from a file into a field's type: dates as 2026-03-01 or the user's own format,
     * date-times as ISO or the user's own format, and numbers.
     * @param objectType the object
     * @param field the field API name
     * @param value the text, or blank
     * @return the typed value, or null for blank
     */
    public static Object coerce(Schema.SObjectType objectType, String field, String value) {
        if (String.isBlank(value)) {
            return null;
        }
        String text = value.trim();
        switch on typeOf(objectType, field) {
            when DATE {
                return text.contains('/') ? Date.parse(text) : Date.valueOf(text);
            }
            when DATETIME {
                return text.contains('/')
                    ? Datetime.parse(text)
                    : Datetime.valueOf(text.replace('T', ' ').removeEnd('Z'));
            }
            when DOUBLE, INTEGER, CURRENCY, PERCENT {
                return Decimal.valueOf(text);
            }
            when else {
                return text;
            }
        }
    }

    private static Schema.DisplayType typeOf(Schema.SObjectType objectType, String field) {
        String key = objectType + '.' + field;
        if (!TYPE_OF.containsKey(key)) {
            Schema.DescribeSObjectResult objectDescribe = objectType.getDescribe(SObjectDescribeOptions.DEFERRED);
            TYPE_OF.put(key, objectDescribe.fields.getMap().get(field).getDescribe().getType());
        }
        return TYPE_OF.get(key);
    }

    /**
     * Fills what an imported record needs and a file does not give: imported hours are Approved,
     * and a shift with no name is named for its start.
     * @param record the record to save
     */
    public static void fillDefaults(SObject record) {
        Schema.SObjectType objectType = record.getSObjectType();
        if (objectType == PW_Time_Entry__c.SObjectType) {
            record.put('PW_Status__c', 'Approved');
        }
        if (objectType == PW_Shift__c.SObjectType && record.get('Name') == null) {
            record.put('Name', String.valueOf(record.get('PW_Start__c')));
        }
    }

    /**
     * The record an undo saves to put back the fields an import changed.
     * @param recordId the changed record
     * @param beforeJson the row's Before Values
     * @return the record with its old values
     */
    public static SObject restored(Id recordId, String beforeJson) {
        SObject record = recordId.getSObjectType().newSObject(recordId);
        Map<String, Object> before = (Map<String, Object>) JSON.deserializeUntyped(beforeJson);
        for (String field : before.keySet()) {
            Object old = before.get(field);
            record.put(field, coerce(record.getSObjectType(), field, old == null ? null : String.valueOf(old)));
        }
        return record;
    }
}
