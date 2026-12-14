/**
 * Which spreadsheet column fills which Portwood field, and what to do with people already in the
 * org. Saved on the Import Batch as JSON. Part of the spreadsheet importer
 * (PW_ImportSheetsService); the field lists here are the only fields an import may fill.
 */
public inherited sharing class PW_ImportSheetsMapping {
    public static final String KIND_VOLUNTEERS = 'Volunteers';
    public static final String KIND_HOURS = 'Hours';
    public static final String KIND_SHIFTS = 'Shifts';
    public static final String EMAIL = 'Email';
    public static final String UPDATE_EXISTING = 'Update Existing';
    public static final String SKIP = 'Skip';
    private static final String CREATE_NEW = 'Create New';
    private static final String LABEL_NO_EMAIL = 'PW_Error_Mig_No_Email_Column';
    private static final Integer SAMPLE_COUNT = 3;

    /** The fields each kind may fill, and the column names that suggest each one. */
    public static final Map<String, Map<String, List<String>>> FIELDS_OF = new Map<String, Map<String, List<String>>>{
        KIND_VOLUNTEERS => new Map<String, List<String>>{
            'FirstName' => new List<String>{ 'firstname', 'first', 'givenname' },
            'LastName' => new List<String>{ 'lastname', 'last', 'surname', 'familyname' },
            EMAIL => new List<String>{ 'email', 'emailaddress', 'e-mail' },
            'MobilePhone' => new List<String>{ 'mobile', 'mobilephone', 'cell', 'cellphone' },
            'Phone' => new List<String>{ 'phone', 'homephone', 'telephone' },
            'MailingStreet' => new List<String>{ 'street', 'address', 'mailingstreet' },
            'MailingCity' => new List<String>{ 'city', 'mailingcity' },
            'MailingState' => new List<String>{ 'state', 'province', 'mailingstate' },
            'MailingPostalCode' => new List<String>{ 'zip', 'zipcode', 'postalcode', 'postcode' },
            'Birthdate' => new List<String>{ 'birthdate', 'birthday', 'dateofbirth', 'dob' }
        },
        KIND_HOURS => new Map<String, List<String>>{
            EMAIL => new List<String>{ 'email', 'emailaddress', 'e-mail' },
            'PW_Date__c' => new List<String>{ 'date', 'day', 'servicedate' },
            'PW_Hours__c' => new List<String>{ 'hours', 'hoursworked', 'time' },
            'PW_Program__c' => new List<String>{ 'program', 'programname' },
            'PW_Description__c' => new List<String>{ 'description', 'notes', 'note', 'what' }
        },
        KIND_SHIFTS => new Map<String, List<String>>{
            'Name' => new List<String>{ 'name', 'shift', 'shiftname' },
            'PW_Role__c' => new List<String>{ 'role', 'rolename', 'job' },
            'PW_Start__c' => new List<String>{ 'start', 'starts', 'starttime' },
            'PW_End__c' => new List<String>{ 'end', 'ends', 'endtime' },
            'PW_Capacity__c' => new List<String>{ 'capacity', 'peopleneeded', 'spots' },
            'PW_Notes__c' => new List<String>{ 'notes', 'whattoknow' }
        }
    };
    /** Fields a kind must have matched before it can be saved. */
    private static final Map<String, List<String>> REQUIRED_OF = new Map<String, List<String>>{
        KIND_VOLUNTEERS => new List<String>{ EMAIL },
        KIND_HOURS => new List<String>{ EMAIL },
        KIND_SHIFTS => new List<String>{ 'PW_Role__c', 'PW_Start__c', 'PW_End__c' }
    };

    public String kind;
    public String duplicateAction = UPDATE_EXISTING;
    public Map<String, String> fieldOf = new Map<String, String>();
    public List<String> columns = new List<String>();

    /**
     * Guesses each column's field from its name.
     * @param kind the import kind
     * @param header the file's columns
     * @return this mapping
     */
    public PW_ImportSheetsMapping guess(String kind, List<String> header) {
        this.kind = kind;
        Map<String, List<String>> fields = FIELDS_OF.get(kind);
        for (String column : header) {
            String key = column.toLowerCase().replaceAll('[^a-z\\-]', '');
            columns.add(column);
            fieldOf.put(column, null);
            for (String field : fields.keySet()) {
                if (fields.get(field).contains(key) && !fieldOf.values().contains(field)) {
                    fieldOf.put(column, field);
                }
            }
        }
        return this;
    }

    /**
     * Checks and keeps the admin's matches.
     * @param kind the batch's kind
     * @param input the answers
     * @return this mapping
     */
    public PW_ImportSheetsMapping fromInput(String kind, PW_MappingInputDto input) {
        this.kind = kind;
        this.duplicateAction = input.duplicateAction ?? UPDATE_EXISTING;
        Boolean bad =
            input.columns == null || !new Set<String>{ UPDATE_EXISTING, SKIP, CREATE_NEW }.contains(duplicateAction);
        Set<String> allowed = FIELDS_OF.get(kind).keySet();
        List<String> targets = new List<String>();
        List<PW_ColumnMappingDto> answers = input.columns ?? new List<PW_ColumnMappingDto>();
        for (PW_ColumnMappingDto column : answers) {
            String field = column?.targetField;
            bad = bad || String.isBlank(column?.column) || (field != null && !allowed.contains(field));
            columns.add(column?.column);
            fieldOf.put(column?.column, field);
            targets.addAll(field == null ? new List<String>() : new List<String>{ field });
        }
        if (bad || targets.size() != new Set<String>(targets).size()) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'A column or field is not allowed or is used twice'
            );
        }
        if (!new Set<String>(targets).containsAll(REQUIRED_OF.get(kind))) {
            String key = kind == KIND_SHIFTS ? PW_Exception.LABEL_VALIDATION : LABEL_NO_EMAIL;
            throw PW_Exception.validation(key, 'A needed field has no column');
        }
        return this;
    }

    /**
     * The column a field is filled from.
     * @param field the field
     * @return the column, or null
     */
    public String columnFor(String field) {
        for (String column : fieldOf.keySet()) {
            if (fieldOf.get(column) == field) {
                return column;
            }
        }
        return null;
    }

    /**
     * The values of a field's column, trimmed, with blanks left out.
     * @param values the rows
     * @param field the field
     * @return the distinct values, lower-cased for emails
     */
    public Set<String> valuesOf(List<Map<String, String>> values, String field) {
        String column = columnFor(field);
        Set<String> found = new Set<String>();
        for (Map<String, String> row : column == null ? new List<Map<String, String>>() : values) {
            String value = row.get(column)?.trim();
            found.add(field == EMAIL ? value?.toLowerCase() : value);
        }
        found.remove(null);
        found.remove('');
        return found;
    }

    /**
     * The columns with their fields and up to three sample values.
     * @param rows the file's rows
     * @return the column matches
     */
    public List<PW_ColumnMappingDto> toColumns(List<Map<String, String>> rows) {
        List<PW_ColumnMappingDto> result = new List<PW_ColumnMappingDto>();
        for (String column : columns) {
            PW_ColumnMappingDto dto = new PW_ColumnMappingDto();
            dto.column = column;
            dto.targetField = fieldOf.get(column);
            dto.sampleValues = new List<String>();
            for (Integer i = 0; i < rows.size() && dto.sampleValues.size() < SAMPLE_COUNT; i++) {
                String value = rows[i].get(column);
                if (String.isNotBlank(value)) {
                    dto.sampleValues.add(value);
                }
            }
            result.add(dto);
        }
        return result;
    }
}
