/**
 * The Core part of the Chapters service (score/contracts/chapters.yaml): chapters and their
 * scorecards, moving programs and volunteers into a chapter, and the chapters volunteers follow.
 *
 * Every operation answers PW_Error_Feature_Off while Chapters On is cleared in Portwood Settings,
 * except listPublicChapters, which answers an empty list (the rule is in PW_ChaptersCoreViews, the
 * portal operations in PW_ChaptersCoreFollows). Staff operations run in user mode through
 * PW_ChaptersCoreSelector. National staff (users with an org-wide staff permission set group, the same
 * rule as the all-staff group, A29) see every chapter's scorecard; anyone else, such as a Chapter
 * Coordinator, sees only the chapters they coordinate or are on the Chapter Staff of, and counts only the
 * records chapter sharing gives them. Public and portal operations go through PW_ChaptersCoreSystem, filtered
 * to active chapters and the signed-in volunteer's own follows. Sharing is left to the Sharing part:
 * saveChapter calls recalculateSharing and assignToChapter calls shareChapterRecords.
 */
public with sharing class PW_ChaptersCoreService implements PW_IChaptersCoreService {
    private final PW_ChaptersCoreSelector selector = new PW_ChaptersCoreSelector();

    /**
     * Saves a chapter and its coordinator, then brings its sharing group in step.
     * @param draft the chapter
     * @return the chapter's scorecard header
     */
    public PW_ChapterViewDto saveChapter(PW_ChapterDraftDto draft) {
        PW_ChaptersCoreViews.requireChaptersOn();
        PW_ChaptersCoreViews.checkDraft(draft);
        User coordinator = activeCoordinator(draft.coordinatorUserId);
        PW_Chapter__c chapter = new PW_Chapter__c(
            Id = draft.chapterId,
            Name = draft.name.trim(),
            PW_Region__c = String.isBlank(draft.region) ? null : draft.region.trim(),
            PW_Coordinator__c = coordinator?.Id
        );
        if (draft.chapterId != null && selector.chaptersById(new Set<Id>{ draft.chapterId }).isEmpty()) {
            throw PW_ChaptersCoreViews.invalid('The chapter is not one the user can see');
        }
        try {
            Database.upsert(chapter, AccessLevel.USER_MODE);
        } catch (DmlException error) {
            throw PW_ChaptersCoreViews.invalid('The chapter could not be saved: ' + error.getDmlType(0));
        }
        PW_ChaptersServices.sharing().recalculateSharing(new List<Id>{ chapter.Id });
        chapter.putSObject('PW_Coordinator__r', coordinator);
        return PW_ChaptersCoreViews.scorecard(chapter, new Map<String, Decimal>());
    }

    /**
     * Chapters with their scorecards for a date range.
     * @param range the range; a missing range is this calendar year
     * @return one scorecard per chapter, by name
     */
    public List<PW_ChapterViewDto> listChapters(PW_DateRangeDto range) {
        PW_ChaptersCoreViews.requireChaptersOn();
        List<Datetime> window = PW_ChaptersCoreViews.window(range);
        Boolean national = PW_ChaptersCoreSystem.isNationalStaff();
        List<PW_Chapter__c> chapters = selector.scorecardChapters(national ? null : UserInfo.getUserId());
        Set<Id> chapterIds = new Map<Id, PW_Chapter__c>(chapters).keySet();
        Map<String, Map<Id, Decimal>> totals = new Map<String, Map<Id, Decimal>>{
            'volunteers' => selector.volunteerCounts(chapterIds),
            'programs' => selector.programCounts(chapterIds),
            'hours' => selector.approvedHours(chapterIds, window),
            'filled' => new Map<Id, Decimal>(),
            'needed' => new Map<Id, Decimal>()
        };
        for (AggregateResult row : selector.shiftFill(chapterIds, window)) {
            totals.get('filled').put((Id) row.get('chapterId'), (Decimal) row.get('filled'));
            totals.get('needed').put((Id) row.get('chapterId'), (Decimal) row.get('needed'));
        }
        List<PW_ChapterViewDto> answer = new List<PW_ChapterViewDto>();
        for (PW_Chapter__c chapter : chapters) {
            Map<String, Decimal> numbers = new Map<String, Decimal>();
            for (String name : totals.keySet()) {
                numbers.put(name, totals.get(name).get(chapter.Id));
            }
            answer.add(PW_ChaptersCoreViews.scorecard(chapter, numbers));
        }
        return answer;
    }

    /**
     * Puts programs or volunteers into a chapter, then shares them with the chapter's group.
     * @param request the chapter and up to 200 Program or Contact Ids
     * @return one result per record
     */
    public List<PW_RecordResultDto> assignToChapter(PW_ChapterAssignmentDto request) {
        PW_ChaptersCoreViews.requireChaptersOn();
        List<SObject> records = PW_ChaptersCoreViews.recordsToMove(request);
        if (selector.chaptersById(new Set<Id>{ request.chapterId }).isEmpty()) {
            throw PW_ChaptersCoreViews.invalid('The chapter is not one the user can see');
        }
        List<Database.SaveResult> saved = Database.update(records, false, AccessLevel.USER_MODE);
        List<PW_RecordResultDto> answer = new List<PW_RecordResultDto>();
        List<Id> moved = new List<Id>();
        for (Integer index = 0; index < records.size(); index++) {
            PW_RecordResultDto result = new PW_RecordResultDto();
            result.recordId = records[index].Id;
            result.success = saved[index].isSuccess();
            result.errorKey = result.success ? null : PW_Exception.LABEL_NOT_AUTHORIZED;
            answer.add(result);
            if (result.success) {
                moved.add(result.recordId);
            }
        }
        if (!moved.isEmpty()) {
            PW_ChaptersServices.sharing().shareChapterRecords(moved);
        }
        return answer;
    }

    /**
     * The active chapters anyone may see and follow; an empty list while chapters are off.
     * @return the chapters, by name
     */
    public List<PW_PublicChapterDto> listPublicChapters() {
        return PW_ChaptersCoreFollows.publicChapters();
    }

    /**
     * The active chapters the signed-in volunteer follows.
     * @param identity the resolved portal identity
     * @return the chapters, by name
     */
    public List<PW_PublicChapterDto> listMyChapters(PW_Identity identity) {
        return PW_ChaptersCoreFollows.chaptersOf(identity);
    }

    /**
     * Replaces the set of chapters the signed-in volunteer follows.
     * @param identity the resolved portal identity
     * @param chapterIds up to 20 active chapters; an empty list follows none
     * @return the chapters now followed, by name
     */
    public List<PW_PublicChapterDto> followChapters(PW_Identity identity, List<Id> chapterIds) {
        return PW_ChaptersCoreFollows.follow(identity, chapterIds);
    }

    private User activeCoordinator(Id userId) {
        if (userId == null) {
            return null;
        }
        User coordinator = PW_ChaptersCoreViews.isIdOf(userId, User.SObjectType)
            ? selector.usersById(new Set<Id>{ userId }).get(userId)
            : null;
        if (coordinator == null || !coordinator.IsActive) {
            throw PW_ChaptersCoreViews.refused(
                'PW_Error_Chp_Not_Coordinator_User',
                'The coordinator is not an active Salesforce user'
            );
        }
        return coordinator;
    }
}
