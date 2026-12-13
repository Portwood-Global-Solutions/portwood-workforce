/**
 * Turns chapters into the Chapters service's answers: the staff scorecard (ChapterView) and the
 * public chapter (PublicChapter), plus the Chapters On check and the input rules the operations share.
 */
public inherited sharing class PW_ChaptersCoreViews {
    private static final Integer MAX_TEXT = 80;
    private static final Integer MAX_RECORDS = 200;

    @TestVisible
    private static Boolean chaptersOnOverride;

    /**
     * Says whether Chapters On is checked in Portwood Settings.
     * @return true when chapters are on
     */
    public static Boolean chaptersOn() {
        if (chaptersOnOverride != null) {
            return chaptersOnOverride;
        }
        return PW_Settings__mdt.getInstance('Default')?.PW_Chapters_Enabled__c == true;
    }

    /**
     * Refuses with PW_Error_Feature_Off while chapters are off.
     */
    public static void requireChaptersOn() {
        if (!chaptersOn()) {
            throw refused('PW_Error_Feature_Off', 'Chapters are off in Portwood Settings');
        }
    }

    /**
     * Turns a request into the Programs and Contacts to move, each with its new chapter. The whole
     * request is refused when any Id is not a Program or a Contact.
     * @param request the chapter and up to 200 record Ids
     * @return the records to update
     */
    public static List<SObject> recordsToMove(PW_ChapterAssignmentDto request) {
        Set<Id> recordIds = idsToMove(request);
        List<SObject> records = new List<SObject>();
        for (Id recordId : recordIds) {
            SObject record = recordId?.getSObjectType().newSObject(recordId);
            if (!(record instanceof PW_Program__c || record instanceof Contact)) {
                throw refused('PW_Error_Chp_Wrong_Object', 'Only programs and volunteers can belong to a chapter');
            }
            record.put('PW_Chapter__c', request.chapterId);
            records.add(record);
        }
        return records;
    }

    /**
     * A chapter's scorecard.
     * @param chapter the chapter, with its coordinator's name
     * @param numbers the chapter's totals: volunteers, programs, hours, filled, and needed
     * @return the answer
     */
    public static PW_ChapterViewDto scorecard(PW_Chapter__c chapter, Map<String, Decimal> numbers) {
        PW_ChapterViewDto view = new PW_ChapterViewDto();
        view.chapterId = chapter.Id;
        view.name = chapter.Name;
        view.region = chapter.PW_Region__c;
        view.coordinatorName = chapter.PW_Coordinator__r?.Name;
        view.volunteers = numberOf(numbers, 'volunteers').intValue();
        view.programs = numberOf(numbers, 'programs').intValue();
        view.hoursThisYear = numberOf(numbers, 'hours');
        Decimal needed = numberOf(numbers, 'needed');
        view.fillRate = needed > 0 ? (numberOf(numbers, 'filled') / needed).setScale(2) : 0;
        return view;
    }

    /**
     * A chapter anyone may see: its Id, name, and region only.
     * @param chapter the chapter
     * @return the answer
     */
    public static PW_PublicChapterDto publicChapter(PW_Chapter__c chapter) {
        PW_PublicChapterDto view = new PW_PublicChapterDto();
        view.chapterId = chapter.Id;
        view.name = chapter.Name;
        view.region = chapter.PW_Region__c;
        return view;
    }

    /**
     * The first and last moments of a date range; a missing range is this calendar year.
     * @param range the range, or null
     * @return the start and end
     */
    public static List<Datetime> window(PW_DateRangeDto range) {
        Date startDate = range?.startDate == null ? Date.newInstance(Date.today().year(), 1, 1) : range.startDate;
        Date endDate = range?.endDate == null ? Date.newInstance(startDate.year(), 12, 31) : range.endDate;
        if (endDate < startDate) {
            throw invalid('The range ends before it starts');
        }
        return new List<Datetime>{
            Datetime.newInstance(startDate, Time.newInstance(0, 0, 0, 0)),
            Datetime.newInstance(endDate, Time.newInstance(23, 59, 59, 999))
        };
    }

    /**
     * Refuses a chapter draft that is missing its name or has an answer that is not valid.
     * @param draft the draft
     */
    public static void checkDraft(PW_ChapterDraftDto draft) {
        Boolean valid =
            draft != null &&
            String.isNotBlank(draft.name) &&
            draft.name.trim().length() <= MAX_TEXT &&
            (String.isBlank(draft.region) || draft.region.trim().length() <= MAX_TEXT) &&
            (draft.chapterId == null || isIdOf(draft.chapterId, PW_Chapter__c.SObjectType));
        if (!valid) {
            throw invalid('The chapter needs a name of 80 characters or fewer');
        }
    }

    /**
     * Says whether an Id is one of the expected object.
     * @param value the Id
     * @param expected the object it must be
     * @return true when it is
     */
    public static Boolean isIdOf(Id value, Schema.SObjectType expected) {
        return value != null && value.getSObjectType() == expected;
    }

    /**
     * A labeled validation error.
     * @param detail what was wrong, for the log
     * @return the error to throw
     */
    public static PW_Exception invalid(String detail) {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, detail);
    }

    /**
     * A labeled error with its own key.
     * @param key the label key
     * @param detail what was wrong, for the log
     * @return the error to throw
     */
    public static PW_Exception refused(String key, String detail) {
        return new PW_Exception(detail).withLabelKey(key);
    }

    private static Set<Id> idsToMove(PW_ChapterAssignmentDto request) {
        if (request == null || !isIdOf(request.chapterId, PW_Chapter__c.SObjectType) || request.recordIds == null) {
            throw invalid('A chapter and a list of records are required');
        }
        Set<Id> recordIds = new Set<Id>(request.recordIds);
        if (recordIds.size() > MAX_RECORDS) {
            throw refused('PW_Error_Too_Many', 'More than 200 records');
        }
        return recordIds;
    }

    private static Decimal numberOf(Map<String, Decimal> numbers, String name) {
        Decimal value = numbers.get(name);
        return value == null ? 0 : value;
    }
}
