/**
 * The Directory part of the People service: staff search people by part of a name or an email, a
 * page at a time (People.listPeople). Runs in user mode through PW_PeopleDirectorySelector, so a
 * Chapter Coordinator finds only the people their chapter's sharing shows them, and a user who may
 * not read Contacts finds no one.
 */
public with sharing class PW_PeopleDirectoryService implements PW_IPeopleDirectoryService {
    private static final Integer MIN_TEXT = 2;
    private static final Integer MAX_TEXT = 80;
    private static final Integer DEFAULT_PAGE_SIZE = 25;
    private static final Integer MAX_PAGE_SIZE = 50;
    private static final Integer MAX_OFFSET = 2000;

    /**
     * Search people by part of a name or an email, a page at a time, sorted by last name and then
     * first name.
     * @param query the text (at least 2 letters), an optional chapter, and the page
     * @return one page of people, and whether another page exists
     */
    public PW_PeoplePageDto listPeople(PW_PeopleQueryDto query) {
        String text = requireText(query);
        Integer pageSize = requirePageSize(query.pageSize);
        Integer pageNumber = query.pageNumber == null ? 1 : query.pageNumber;
        Integer skipRows = requireSkip(pageNumber, pageSize);
        PW_PeoplePageDto page = new PW_PeoplePageDto();
        page.pageNumber = pageNumber;
        page.people = new List<PW_PersonSummaryDto>();
        page.hasMore = false;
        if (!Schema.SObjectType.Contact.isAccessible()) {
            return page;
        }
        List<Contact> found = new PW_PeopleDirectorySelector()
            .selectMatching(
                '%' + escapeLike(text) + '%',
                query.chapterId,
                new PW_PeopleDirectorySelector.Window(pageSize + 1, skipRows)
            );
        page.hasMore = found.size() > pageSize;
        for (Integer i = 0; i < found.size() && i < pageSize; i++) {
            page.people.add(summary(found[i]));
        }
        return page;
    }

    private static String requireText(PW_PeopleQueryDto query) {
        String text = query == null || query.text == null ? '' : query.text.trim();
        if (text.length() < MIN_TEXT || text.length() > MAX_TEXT) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The search text is 2 to 80 characters');
        }
        return text;
    }

    private static Integer requirePageSize(Integer requested) {
        Integer pageSize = requested == null ? DEFAULT_PAGE_SIZE : requested;
        if (pageSize < 1 || pageSize > MAX_PAGE_SIZE) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'pageSize is 1 to 50');
        }
        return pageSize;
    }

    // SOQL refuses an OFFSET above 2000, so a page that starts past it is refused.
    private static Integer requireSkip(Integer pageNumber, Integer pageSize) {
        Integer skipRows = (pageNumber - 1) * pageSize;
        if (pageNumber < 1 || skipRows > MAX_OFFSET) {
            throw PW_Exception.validation(
                PW_Exception.LABEL_VALIDATION,
                'pageNumber is 1 or more, within the first 2000 people'
            );
        }
        return skipRows;
    }

    // Matches %, _, and \ as themselves, not as LIKE wildcards.
    @TestVisible
    private static String escapeLike(String text) {
        return text.replace('\\', '\\\\').replace('%', '\\%').replace('_', '\\_');
    }

    private static PW_PersonSummaryDto summary(Contact person) {
        PW_PersonSummaryDto dto = new PW_PersonSummaryDto();
        dto.contactId = person.Id;
        dto.name = person.Name;
        dto.email = person.Email;
        dto.volunteerStatus = person.PW_Volunteer_Status__c;
        dto.chapterName = person.PW_Chapter__r?.Name;
        return dto;
    }

    /**
     * Stand-in until its card builds it (PLT-017): active staff users for the supervisor and chapter lead pickers (PPL-005).
     * @param searchText at least 2 characters
     * @return never returns; throws PW_Error_Not_Implemented
     */
    public List<PW_StaffPickDto> findStaffUsers(String searchText) {
        throw PW_ContractSupport.notImplemented('People.findStaffUsers');
    }
}
