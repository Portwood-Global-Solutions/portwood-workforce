/**
 * Certificates of Recognition.issueCertificates (REC-001): made by the document provider, saved as
 * files on each Volunteer Milestone in user mode, and emailed.
 */
public inherited sharing class PW_RecognitionAwardsCertificates {
    private static final String TEMPLATE_AWARD_PDF = 'PW_Milestone_Award_Pdf';
    private static final String DOWNLOAD_PATH = '/sfc/servlet.shepherd/version/download/';

    private final Callable provider;
    private final List<PW_Volunteer_Milestone__c> reached = new List<PW_Volunteer_Milestone__c>();
    private final List<ContentVersion> files = new List<ContentVersion>();

    /**
     * Certificates from one provider.
     * @param provider the document provider
     */
    public PW_RecognitionAwardsCertificates(Callable provider) {
        this.provider = provider;
    }

    /**
     * Asks the provider for each PDF. A milestone the provider makes no PDF for is skipped.
     * @param rows the Volunteer Milestones
     */
    public void render(List<PW_Volunteer_Milestone__c> rows) {
        for (PW_Volunteer_Milestone__c row : rows) {
            String fullName = (row.PW_Contact__r.FirstName + ' ' + row.PW_Contact__r.LastName).remove('null ');
            Object pdf = provider.call(
                'renderPdf',
                new Map<String, Object>{
                    'templateKey' => TEMPLATE_AWARD_PDF,
                    'recordId' => row.Id,
                    'values' => new Map<String, String>{
                        'contactName' => fullName,
                        'milestoneName' => row.PW_Milestone__r.Name,
                        'reachedOn' => row.PW_Reached_On__c?.format() ?? ''
                    }
                }
            );
            if (pdf instanceof Blob) {
                String title = row.PW_Milestone__r.Name + ' - ' + fullName;
                reached.add(row);
                files.add(
                    new ContentVersion(
                        Title = title,
                        PathOnClient = title + '.pdf',
                        VersionData = (Blob) pdf,
                        FirstPublishLocationId = row.Id
                    )
                );
            }
        }
    }

    /**
     * Saves the files, points each Volunteer Milestone at its file, and emails each person.
     * @return a link to each file
     */
    public List<PW_FileLinkDto> save() {
        List<PW_FileLinkDto> links = new List<PW_FileLinkDto>();
        if (files.isEmpty()) {
            return links;
        }
        Database.insert(files, AccessLevel.USER_MODE);
        List<PW_Volunteer_Milestone__c> stamped = new List<PW_Volunteer_Milestone__c>();
        List<PW_TemplatedSendDto> sends = new List<PW_TemplatedSendDto>();
        for (Integer index = 0; index < files.size(); index++) {
            PW_Volunteer_Milestone__c row = reached[index];
            ContentVersion file = files[index];
            stamped.add(new PW_Volunteer_Milestone__c(Id = row.Id, PW_Award_File_Id__c = file.Id));
            PW_TemplatedSendDto send = sendTo(row.PW_Contact__c, TEMPLATE_AWARD_PDF, row.Id);
            send.mergeValues.put('milestoneName', row.PW_Milestone__r.Name);
            sends.add(send);
            PW_FileLinkDto link = new PW_FileLinkDto();
            link.contentVersionId = file.Id;
            link.fileName = file.PathOnClient;
            link.downloadUrl = DOWNLOAD_PATH + file.Id;
            links.add(link);
        }
        Database.update(stamped, AccessLevel.USER_MODE);
        PW_MessagingServices.sends().sendTemplated(sends);
        return links;
    }

    private static PW_TemplatedSendDto sendTo(Id contactId, String templateKey, Id relatedRecordId) {
        PW_TemplatedSendDto send = new PW_TemplatedSendDto();
        send.contactId = contactId;
        send.templateKey = templateKey;
        send.relatedRecordId = relatedRecordId;
        send.mergeValues = new Map<String, String>();
        return send;
    }
}
