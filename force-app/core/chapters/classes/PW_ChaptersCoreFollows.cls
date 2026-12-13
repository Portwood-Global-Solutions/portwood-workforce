/**
 * The portal and public operations of the Chapters service's Core part: the chapters anyone may
 * follow, and the signed-in volunteer's own follows. Records are read and written through
 * PW_ChaptersCoreSystem, filtered to active chapters and the Contact PW_IdentityResolver resolved.
 */
public inherited sharing class PW_ChaptersCoreFollows {
    private static final Integer MAX_FOLLOWS = 20;

    /**
     * The active chapters anyone may see and follow; an empty list while chapters are off.
     * @return the chapters, by name
     */
    public static List<PW_PublicChapterDto> publicChapters() {
        return PW_ChaptersCoreViews.chaptersOn()
            ? views(PW_ChaptersCoreSystem.activeChapters())
            : new List<PW_PublicChapterDto>();
    }

    /**
     * The active chapters the signed-in volunteer follows.
     * @param identity the resolved portal identity
     * @return the chapters, by name
     */
    public static List<PW_PublicChapterDto> chaptersOf(PW_Identity identity) {
        requireVolunteer(identity);
        List<PW_Chapter__c> chapters = new List<PW_Chapter__c>();
        for (PW_Chapter_Follow__c follow : PW_ChaptersCoreSystem.followsOf(identity.contactId)) {
            if (follow.PW_Chapter__r.PW_Active__c) {
                chapters.add(follow.PW_Chapter__r);
            }
        }
        return views(chapters);
    }

    /**
     * Replaces the set of chapters the signed-in volunteer follows.
     * @param identity the resolved portal identity
     * @param chapterIds up to 20 active chapters; an empty list follows none
     * @return the chapters now followed, by name
     */
    public static List<PW_PublicChapterDto> follow(PW_Identity identity, List<Id> chapterIds) {
        requireVolunteer(identity);
        Set<Id> wanted = checkedIds(chapterIds);
        Map<Id, PW_Chapter__c> chapters = PW_ChaptersCoreSystem.activeChaptersById(wanted);
        if (!chapters.keySet().containsAll(wanted)) {
            throw PW_Exception.notAuthorized('An Id is not an active chapter');
        }
        List<PW_Chapter_Follow__c> stale = new List<PW_Chapter_Follow__c>();
        for (PW_Chapter_Follow__c follow : PW_ChaptersCoreSystem.followsOf(identity.contactId)) {
            if (!wanted.remove(follow.PW_Chapter__c)) {
                stale.add(follow);
            }
        }
        List<PW_Chapter_Follow__c> added = new List<PW_Chapter_Follow__c>();
        for (Id chapterId : wanted) {
            added.add(new PW_Chapter_Follow__c(PW_Chapter__c = chapterId, PW_Contact__c = identity.contactId));
        }
        PW_ChaptersCoreSystem.replaceFollows(stale, added);
        return views(sortedByName(chapters.values()));
    }

    private static Set<Id> checkedIds(List<Id> chapterIds) {
        Set<Id> wanted = chapterIds == null ? null : new Set<Id>(chapterIds);
        if (wanted == null || wanted.size() > MAX_FOLLOWS || wanted.contains(null)) {
            throw PW_ChaptersCoreViews.invalid('Pick 20 chapters or fewer');
        }
        return wanted;
    }

    private static void requireVolunteer(PW_Identity identity) {
        PW_ChaptersCoreViews.requireChaptersOn();
        if (identity == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('No signed-in volunteer');
        }
    }

    private static List<PW_PublicChapterDto> views(List<PW_Chapter__c> chapters) {
        List<PW_PublicChapterDto> answer = new List<PW_PublicChapterDto>();
        for (PW_Chapter__c chapter : chapters) {
            answer.add(PW_ChaptersCoreViews.publicChapter(chapter));
        }
        return answer;
    }

    private static List<PW_Chapter__c> sortedByName(List<PW_Chapter__c> chapters) {
        Map<String, PW_Chapter__c> byName = new Map<String, PW_Chapter__c>();
        for (PW_Chapter__c chapter : chapters) {
            byName.put(chapter.Name + chapter.Id, chapter);
        }
        List<String> names = new List<String>(byName.keySet());
        names.sort();
        List<PW_Chapter__c> sorted = new List<PW_Chapter__c>();
        for (String name : names) {
            sorted.add(byName.get(name));
        }
        return sorted;
    }
}
