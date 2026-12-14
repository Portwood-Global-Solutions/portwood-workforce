/**
 * Turns applications read in user mode into the queue rows and the review detail. Answers come
 * back in Form Question order, answers to deleted questions last; a file answer links to its
 * newest version.
 */
public inherited sharing class PW_IntakeApplicationsViews {
    private static final String DOWNLOAD_PATH = '/sfc/servlet.shepherd/version/download/';
    private final PW_IntakeApplicationsSelector selector;

    /**
     * Builds the views with a selector.
     * @param selector the reads
     */
    public PW_IntakeApplicationsViews(PW_IntakeApplicationsSelector selector) {
        this.selector = selector;
    }

    /**
     * Queue rows, each with how many Contacts may be the same person.
     * @param applications the applications, in order
     * @return one row per application
     */
    public List<PW_ApplicationSummaryDto> summaries(List<PW_Application__c> applications) {
        List<Contact> applicants = applicantsOf(applications);
        List<PW_ApplicationSummaryDto> rows = new List<PW_ApplicationSummaryDto>();
        if (applicants.isEmpty()) {
            return rows;
        }
        List<Contact> candidates = selector.candidatesFor(applicants);
        Set<Id> applicantIds = new Set<Id>();
        for (Contact applicant : applicants) {
            applicantIds.add(applicant.Id);
        }
        Set<Id> visible = selector.visibleContactIds(applicantIds);
        for (Integer i = 0; i < applications.size(); i++) {
            Integer duplicates = PW_IntakeApplicationsMatches.duplicatesOf(applicants[i], candidates).size();
            rows.add(summary(applications[i], duplicates, visible));
        }
        return rows;
    }

    /**
     * Everything a reviewer sees for one application.
     * @param application the application with its answers
     * @return the detail
     */
    public PW_ApplicationDetailDto detail(PW_Application__c application) {
        return detail(application, selector.visibleContactIds(new Set<Id>{ application.PW_Contact__c }));
    }

    /**
     * One application with its answers, when the Contacts the user can open are already known.
     * @param application the application, with its answers
     * @param visible the Contacts the user can open, the applicant among those checked
     * @return the detail
     */
    public PW_ApplicationDetailDto detail(PW_Application__c application, Set<Id> visible) {
        Contact applicant = applicantsOf(new List<PW_Application__c>{ application })[0];
        PW_ApplicationDetailDto detail = new PW_ApplicationDetailDto();
        detail.duplicates = PW_IntakeApplicationsMatches.duplicatesOf(
            applicant,
            selector.candidatesFor(new List<Contact>{ applicant })
        );
        detail.summary = summary(application, detail.duplicates.size(), visible);
        detail.answers = answers(application.PW_Answers__r);
        return detail;
    }

    private List<PW_AnswerViewDto> answers(List<PW_Application_Answer__c> records) {
        List<OrderedAnswer> ordered = new List<OrderedAnswer>();
        Set<Id> documentIds = new Set<Id>();
        for (PW_Application_Answer__c record : records) {
            ordered.add(new OrderedAnswer(record));
            if (String.isNotBlank(record.PW_File_Id__c)) {
                documentIds.add(record.PW_File_Id__c);
            }
        }
        ordered.sort();
        Map<Id, ContentVersion> fileByDocument = new Map<Id, ContentVersion>();
        if (!documentIds.isEmpty()) {
            for (ContentVersion version : selector.latestFiles(documentIds)) {
                fileByDocument.put(version.ContentDocumentId, version);
            }
        }
        List<PW_AnswerViewDto> views = new List<PW_AnswerViewDto>();
        for (OrderedAnswer answer : ordered) {
            views.add(answer.toView(fileByDocument));
        }
        return views;
    }

    private static List<Contact> applicantsOf(List<PW_Application__c> applications) {
        List<Contact> applicants = new List<Contact>();
        for (PW_Application__c application : applications) {
            Contact applicant = application.PW_Contact__r;
            applicants.add(
                new Contact(
                    Id = application.PW_Contact__c,
                    FirstName = applicant?.FirstName,
                    LastName = applicant?.LastName,
                    Email = applicant?.Email,
                    Phone = applicant?.Phone
                )
            );
        }
        return applicants;
    }

    private static PW_ApplicationSummaryDto summary(
        PW_Application__c application,
        Integer duplicates,
        Set<Id> visible
    ) {
        PW_ApplicationSummaryDto row = new PW_ApplicationSummaryDto();
        row.applicationId = application.Id;
        row.contactId = application.PW_Contact__c;
        row.contactHidden = application.PW_Contact__c != null && !visible.contains(application.PW_Contact__c);
        row.contactName = row.contactHidden ? null : application.PW_Contact__r?.Name;
        row.formName = application.PW_Intake_Form__r?.Name;
        row.status = application.PW_Status__c;
        row.submittedOn = application.PW_Submitted_On__c;
        row.possibleDuplicates = duplicates;
        row.matchedExisting = application.PW_Matched_Existing__c;
        row.reviewerName = application.PW_Reviewer__r?.Name;
        return row;
    }

    private class OrderedAnswer implements Comparable {
        private final PW_Application_Answer__c record;
        private final Decimal position;

        OrderedAnswer(PW_Application_Answer__c record) {
            this.record = record;
            this.position = record.PW_Form_Question__r?.PW_Order__c;
        }

        /**
         * Orders by Form Question order, answers to deleted questions last.
         * @param other another answer
         * @return negative when this answer comes first
         */
        public Integer compareTo(Object other) {
            Decimal theirs = ((OrderedAnswer) other).position;
            if (position == theirs) {
                return 0;
            }
            if (position == null || (theirs != null && position > theirs)) {
                return 1;
            }
            return -1;
        }

        PW_AnswerViewDto toView(Map<Id, ContentVersion> fileByDocument) {
            PW_AnswerViewDto view = new PW_AnswerViewDto();
            view.questionLabel = record.PW_Question_Text__c;
            view.value = record.PW_Answer_Text__c;
            ContentVersion version = String.isBlank(record.PW_File_Id__c)
                ? null
                : fileByDocument.get(record.PW_File_Id__c);
            if (version != null) {
                view.file = new PW_FileLinkDto();
                view.file.contentVersionId = version.Id;
                view.file.fileName = version.Title;
                view.file.downloadUrl = DOWNLOAD_PATH + version.Id;
            }
            return view;
        }
    }
}
