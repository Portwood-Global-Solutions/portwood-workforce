/**
 * Saves the files an application brings (A41, RT-31): each is named from its question and the
 * application number, with the extension of the type found in its first bytes, and the uploaded
 * name is never used. Split from PW_IntakeApplicationsSubmission.
 *
 * INT-013 fix: the site guest cannot read back a ContentVersion it has just inserted, even in system
 * mode, so each file's ContentDocument is found through the application's ContentDocumentLinks, which
 * the writer reads in its own mode. A file that cannot be found again stops the save with a named
 * failure, never a null.
 */
public inherited sharing class PW_IntakeApplicationsFiles {
    private static final Integer MAX_TITLE = 255;
    private static final Integer MAX_FILE_NAME = 255;
    private static final Integer MAX_FILE_BASE64 = 2796204;
    /** The status a save fails with when a saved file cannot be found again. */
    public static final String FILE_NOT_LINKED = 'FILE_NOT_LINKED';

    private final Id applicationId;
    private final AccessLevel mode;

    /**
     * Files for one saved application.
     * @param applicationId the saved application the files are published to
     * @param mode the access level the application number is read in
     */
    public PW_IntakeApplicationsFiles(Id applicationId, AccessLevel mode) {
        this.applicationId = applicationId;
        this.mode = mode;
    }

    /**
     * True when a file sent with an answer has a name, fits, and is a PDF, PNG, JPEG, GIF, or HEIC
     * by its first bytes, whatever its name says (A41, RT-31).
     * @param file the file
     * @return whether to accept it
     */
    public static Boolean fileFits(PW_FileInputDto file) {
        return file == null ||
            (fits(file.fileName, MAX_FILE_NAME) &&
            fits(file.fileBase64, MAX_FILE_BASE64) &&
            PW_FileTypes.ofBase64(file.fileBase64) != null &&
            decodes(file.fileBase64));
    }

    /**
     * Saves the answers' files on the application.
     * @param answers the answers sent; only those with a file are saved here
     * @param questionById the form's questions
     * @param writer the writer for the caller: system mode for the public form, user mode for staff
     * @return each file's ContentDocument Id by its question's Id
     */
    public Map<Id, Id> save(
        List<PW_AnswerInputDto> answers,
        Map<Id, PW_Form_Question__c> questionById,
        PW_IntakeApplicationsSubmission.Writer writer
    ) {
        Map<Id, ContentVersion> fileByQuestion = new Map<Id, ContentVersion>();
        String applicationNumber;
        for (PW_AnswerInputDto answer : answers) {
            if (answer.file == null) {
                continue;
            }
            applicationNumber = applicationNumber ?? numberOf();
            String title = (questionById.get(answer.questionId).PW_Question_Text__c +
                ' ' +
                applicationNumber)
                .left(MAX_TITLE);
            fileByQuestion.put(
                answer.questionId,
                new ContentVersion(
                    Title = title,
                    PathOnClient = title + '.' + PW_FileTypes.ofBase64(answer.file.fileBase64),
                    VersionData = EncodingUtil.base64Decode(answer.file.fileBase64),
                    FirstPublishLocationId = applicationId
                )
            );
        }
        if (fileByQuestion.isEmpty()) {
            return new Map<Id, Id>();
        }
        writer.insertAll(fileByQuestion.values());
        return documentsByQuestion(fileByQuestion, writer.documentsByVersion(applicationId));
    }

    /**
     * Maps an application's file links to each file's ContentDocument Id by its latest version's Id.
     * @param links the application's ContentDocumentLinks, with ContentDocument.LatestPublishedVersionId
     * @return the document Ids by version Id
     */
    public static Map<Id, Id> documentsByVersion(List<ContentDocumentLink> links) {
        Map<Id, Id> documentByVersion = new Map<Id, Id>();
        for (ContentDocumentLink link : links) {
            documentByVersion.put(link.ContentDocument.LatestPublishedVersionId, link.ContentDocumentId);
        }
        return documentByVersion;
    }

    private static Map<Id, Id> documentsByQuestion(
        Map<Id, ContentVersion> fileByQuestion,
        Map<Id, Id> documentByVersion
    ) {
        Map<Id, Id> documentByQuestion = new Map<Id, Id>();
        for (Id questionId : fileByQuestion.keySet()) {
            Id documentId = documentByVersion.get(fileByQuestion.get(questionId).Id);
            if (documentId == null) {
                throw new PW_IntakeApplicationsNewPerson.SaveFailedException(FILE_NOT_LINKED);
            }
            documentByQuestion.put(questionId, documentId);
        }
        return documentByQuestion;
    }

    private static Boolean decodes(String base64) {
        try {
            return EncodingUtil.base64Decode(base64).size() > 0;
        } catch (Exception error) {
            return false;
        }
    }

    private static Boolean fits(String value, Integer maxLength) {
        return String.isNotBlank(value) && value.length() <= maxLength;
    }

    private String numberOf() {
        List<PW_Application__c> saved = Database.queryWithBinds(
            'SELECT Name FROM PW_Application__c WHERE Id = :applicationId LIMIT 1',
            new Map<String, Object>{ 'applicationId' => applicationId },
            mode
        );
        return saved.isEmpty() ? '' : saved[0].Name;
    }
}
