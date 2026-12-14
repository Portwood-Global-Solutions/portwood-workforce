/**
 * The Notes part of the Retention service: private staff notes on a volunteer, and tags on
 * volunteers, programs, roles, and shifts. Everything runs in user mode, so staff see and change
 * only what their Portwood permission sets allow. Reached through PW_RetentionServices.notes().
 */
public with sharing class PW_RetentionNotesService implements PW_IRetentionNotesService {
    /** Tag names must be shorter than this many letters. */
    public static final Integer TAG_NAME_LIMIT = 40;
    /** The most records one tagRecords call takes. */
    public static final Integer MAX_RECORDS = 200;
    /** The most tag names one tagRecords call takes. */
    public static final Integer MAX_TAG_NAMES = 10;

    private static final Integer MAX_USES = 999999999;
    private static final Map<Boolean, String> ERROR_KEY = new Map<Boolean, String>{
        true => null,
        false => PW_Exception.LABEL_VALIDATION
    };
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String LABEL_TAG_TOO_LONG = 'PW_Error_Ret_Tag_Too_Long';
    private static final String LABEL_UNTAGGABLE = 'PW_Error_Ret_Untaggable_Record';
    private static final Map<Schema.SObjectType, Schema.SObjectField> LINK_FIELD = new Map<Schema.SObjectType, Schema.SObjectField>{
        Contact.SObjectType => PW_Tag_Link__c.PW_Contact__c,
        PW_Program__c.SObjectType => PW_Tag_Link__c.PW_Program__c,
        PW_Role__c.SObjectType => PW_Tag_Link__c.PW_Role__c,
        PW_Shift__c.SObjectType => PW_Tag_Link__c.PW_Shift__c
    };

    private final PW_RetentionNotesSelector selector = new PW_RetentionNotesSelector();

    /**
     * Adds a private staff note to a volunteer.
     * @param input the person and the note
     * @return the saved note
     */
    public PW_StaffNoteViewDto addStaffNote(PW_StaffNoteInputDto input) {
        if (input?.contactId?.getSObjectType() != Contact.SObjectType || String.isBlank(input.body)) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'A person and a note are needed');
        }
        PW_Staff_Note__c note = new PW_Staff_Note__c(PW_Contact__c = input.contactId, PW_Body__c = input.body);
        try {
            // Salesforce refuses a note that is too long, or a person who is gone or out of reach.
            Database.insert(note, AccessLevel.USER_MODE);
        } catch (DmlException error) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, error.getMessage());
        }
        PW_StaffNoteViewDto view = new PW_StaffNoteViewDto();
        view.noteId = note.Id;
        view.body = note.PW_Body__c;
        view.authorName = UserInfo.getName();
        view.createdAt = Datetime.now();
        return view;
    }

    /**
     * A volunteer's private staff notes, newest first.
     * @param contactId the person
     * @return the notes
     */
    public List<PW_StaffNoteViewDto> listStaffNotes(Id contactId) {
        Contact person = selector.contactWithNotes(contactId);
        if (person == null) {
            throw new PW_Exception('No such person, or no access to them').withLabelKey(LABEL_NOT_FOUND);
        }
        List<PW_StaffNoteViewDto> result = new List<PW_StaffNoteViewDto>();
        for (PW_Staff_Note__c note : person.PW_Staff_Notes__r) {
            PW_StaffNoteViewDto view = new PW_StaffNoteViewDto();
            view.noteId = note.Id;
            view.body = note.PW_Body__c;
            view.authorName = note.CreatedBy.Name;
            view.createdAt = note.CreatedDate;
            result.add(view);
        }
        return result;
    }

    /**
     * Puts tags on volunteers, programs, roles, or shifts. Tags that do not exist yet are made, and
     * a record that already carries a tag does not get a second link. Every input is checked before
     * anything is saved.
     * @param request the records and the tag names
     * @return one result per record, in the order given
     */
    public List<PW_RecordResultDto> tagRecords(PW_TagRequestDto request) {
        List<Id> recordIds = request?.recordIds ?? new List<Id>();
        Set<String> names = tagNames(request?.tagNames);
        checkRecords(recordIds, names.size());
        Map<String, Id> tagIds = saveTags(names);
        List<Id> linkedRecords = new List<Id>();
        List<PW_Tag_Link__c> links = newLinks(new Set<Id>(recordIds), tagIds.values(), linkedRecords);
        Set<Id> failed = new Set<Id>();
        List<Database.SaveResult> saved = Database.insert(links, false, AccessLevel.USER_MODE);
        for (Integer index = 0; index < saved.size(); index++) {
            if (!saved[index].isSuccess()) {
                failed.add(linkedRecords[index]);
            }
        }
        return results(recordIds, failed);
    }

    /**
     * Every tag, with how many records carry it, most used first, then by name.
     * @return the tags
     */
    public List<PW_TagViewDto> listTags() {
        List<PW_Tag__c> tags = selector.allTags();
        Map<Id, Integer> counts = selector.linkCounts(new Map<Id, PW_Tag__c>(tags).keySet());
        Map<String, PW_TagViewDto> byOrder = new Map<String, PW_TagViewDto>();
        for (PW_Tag__c tag : tags) {
            PW_TagViewDto view = new PW_TagViewDto();
            view.tagId = tag.Id;
            view.name = tag.Name;
            view.uses = counts.get(tag.Id);
            byOrder.put(String.valueOf(MAX_USES - view.uses).leftPad(10, '0') + tag.Name.toLowerCase() + tag.Id, view);
        }
        List<String> order = new List<String>(byOrder.keySet());
        order.sort();
        List<PW_TagViewDto> result = new List<PW_TagViewDto>();
        for (String key : order) {
            result.add(byOrder.get(key));
        }
        return result;
    }

    // Refuses too many records or tags, and any record that cannot carry a tag.
    private static void checkRecords(List<Id> recordIds, Integer tagCount) {
        if (recordIds.size() > MAX_RECORDS || tagCount > MAX_TAG_NAMES) {
            throw new PW_Exception('Too many records or tags').withLabelKey(LABEL_TOO_MANY);
        }
        for (Id recordId : recordIds) {
            if (!LINK_FIELD.containsKey(recordId?.getSObjectType())) {
                throw new PW_Exception('Not a person, program, role, or shift').withLabelKey(LABEL_UNTAGGABLE);
            }
        }
    }

    // Makes a link for each record and tag not already joined; notes each link's record in order.
    private List<PW_Tag_Link__c> newLinks(Set<Id> records, List<Id> tagIds, List<Id> linkedRecords) {
        Set<String> existing = selector.linkKeys(new Set<Id>(tagIds), records);
        List<PW_Tag_Link__c> links = new List<PW_Tag_Link__c>();
        for (Id recordId : records) {
            for (Id tagId : tagIds) {
                if (existing.add(String.valueOf(tagId) + recordId)) {
                    PW_Tag_Link__c link = new PW_Tag_Link__c(PW_Tag__c = tagId);
                    link.put(LINK_FIELD.get(recordId.getSObjectType()), recordId);
                    links.add(link);
                    linkedRecords.add(recordId);
                }
            }
        }
        return links;
    }

    // Trims the names, drops blanks and repeats (in any case), and refuses a name that is too long.
    private static Set<String> tagNames(List<String> requested) {
        Map<String, String> byKey = new Map<String, String>();
        List<String> given = requested ?? new List<String>();
        for (String name : given) {
            String trimmed = String.isBlank(name) ? '' : name.normalizeSpace();
            if (trimmed.length() >= TAG_NAME_LIMIT) {
                throw new PW_Exception('A tag name is too long').withLabelKey(LABEL_TAG_TOO_LONG);
            }
            byKey.put(trimmed.toLowerCase(), trimmed);
        }
        byKey.remove('');
        return new Set<String>(byKey.values());
    }

    // Finds or makes a tag for each name; returns the tag Id by lowercase name.
    private Map<String, Id> saveTags(Set<String> names) {
        Map<String, Id> tagIds = new Map<String, Id>();
        if (names.isEmpty()) {
            return tagIds;
        }
        tagIds.putAll(selector.tagIdsByLowerName(names));
        List<PW_Tag__c> created = new List<PW_Tag__c>();
        for (String name : names) {
            if (!tagIds.containsKey(name.toLowerCase())) {
                created.add(new PW_Tag__c(Name = name, PW_Active__c = true));
            }
        }
        Database.insert(created, AccessLevel.USER_MODE);
        for (PW_Tag__c tag : created) {
            tagIds.put(tag.Name.toLowerCase(), tag.Id);
        }
        return tagIds;
    }

    private static List<PW_RecordResultDto> results(List<Id> recordIds, Set<Id> failed) {
        List<PW_RecordResultDto> result = new List<PW_RecordResultDto>();
        for (Id recordId : recordIds) {
            PW_RecordResultDto item = new PW_RecordResultDto();
            item.recordId = recordId;
            item.success = !failed.contains(recordId);
            item.errorKey = ERROR_KEY.get(item.success);
            result.add(item);
        }
        return result;
    }
}
