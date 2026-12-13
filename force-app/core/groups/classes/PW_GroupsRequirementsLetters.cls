/**
 * Verification letters for service requirements. The letter comes from the class named in
 * Portwood Settings, Document Provider. Until the shared PW_DocumentProvider interface exists, that
 * class implements System.Callable and answers the action `verificationLetter` with the PDF as a
 * Blob; a blank setting, or a class that cannot make letters, means letters are off.
 */
public inherited sharing class PW_GroupsRequirementsLetters {
    /** The action a document provider answers with the letter PDF. */
    public static final String LETTER_ACTION = 'verificationLetter';
    private static final String PDF = 'application/pdf';

    @TestVisible
    private static String providerOverride;

    /**
     * Asks the document provider for a requirement's letter, without saving it.
     * @param record the requirement, with its Contact's name
     * @param hoursDone the Approved hours tied to it
     * @return the unsaved file, published to the requirement
     */
    public static ContentVersion makeLetter(PW_Service_Requirement__c record, Decimal hoursDone) {
        Blob pdf = (Blob) provider()
            .call(
                LETTER_ACTION,
                new Map<String, Object>{
                    'requirementId' => record.Id,
                    'contactId' => record.PW_Contact__c,
                    'contactName' => record.PW_Contact__r?.Name,
                    'kind' => record.PW_Requirement_Type__c,
                    'targetHours' => record.PW_Target_Hours__c,
                    'hoursDone' => hoursDone,
                    'dueDate' => record.PW_Due_Date__c,
                    'supervisorName' => record.PW_Supervisor_Name__c
                }
            );
        String fileName = 'Verification Letter ' + record.Id + '.pdf';
        return new ContentVersion(
            Title = fileName.removeEnd('.pdf'),
            PathOnClient = fileName,
            VersionData = pdf,
            FirstPublishLocationId = record.Id
        );
    }

    /**
     * The answer to a letter request: the requirement and the PDF as base64.
     * @param view the requirement's answer
     * @param letter the letter file, with its content
     * @return the result
     */
    public static PW_LetterResultDto result(PW_ServiceRequirementViewDto view, ContentVersion letter) {
        PW_LetterResultDto result = new PW_LetterResultDto();
        result.requirement = view;
        result.letter = new PW_LetterFileDto();
        result.letter.fileName = letter.PathOnClient;
        result.letter.mimeType = PDF;
        result.letter.contentBase64 = EncodingUtil.base64Encode(letter.VersionData);
        return result;
    }

    private static System.Callable provider() {
        String className = providerOverride != null
            ? providerOverride
            : PW_Settings__mdt.getInstance('Default')?.PW_Document_Provider__c;
        Type providerType = String.isBlank(className) ? null : Type.forName(className.trim());
        Object instance = providerType == null ? null : providerType.newInstance();
        if (!(instance instanceof System.Callable)) {
            throw PW_Exception.validation(
                'PW_Error_Rec_No_Document_Provider',
                'No document provider is set or it cannot make letters'
            );
        }
        return (System.Callable) instance;
    }
}
