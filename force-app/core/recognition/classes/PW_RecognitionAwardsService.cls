/**
 * Recognition Awards (REC-001): milestones, badges, certificates, and the award pass. Every read
 * goes through PW_RecognitionAwardsSelector in user mode and every write is user-mode DML, except
 * the Thanked stamp, which PW_RecognitionAwardsSystem sets because no permission set may edit it.
 */
public inherited sharing class PW_RecognitionAwardsService implements PW_IRecognitionAwardsService {
    private static final Integer MAX_BATCH = 200;
    private static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    private static final String LABEL_NOT_FOUND = 'PW_Error_Not_Found';
    private static final String LABEL_VALIDATION = 'PW_Error_Validation';
    private static final String LABEL_NO_PROVIDER = 'PW_Error_Rec_No_Document_Provider';
    private static final String SETTINGS_RECORD = 'Default';

    /** Lets a test name a document provider, because tests cannot insert custom metadata. */
    @TestVisible
    private static PW_Settings__mdt settingsOverride;

    private final PW_RecognitionAwardsSelector selector = new PW_RecognitionAwardsSelector();

    /**
     * Gives any milestones and badges these people have newly earned, sends a thank-you for each
     * new milestone, and marks it Thanked when the send was accepted.
     * @param contactIds the people, at most 200
     * @return one result per person the user can see, listing what was newly given
     * @throws PW_Exception PW_Error_Too_Many for more than 200 people
     */
    public List<PW_AwardResultDto> evaluateAwards(List<Id> contactIds) {
        Set<Id> ids = distinct(contactIds);
        if (ids.isEmpty()) {
            return new List<PW_AwardResultDto>();
        }
        PW_RecognitionAwardsPass pass = new PW_RecognitionAwardsPass(selector.people(ids));
        pass.know(
            PW_HoursServices.entry().getHoursTotals(new List<Id>(pass.people.keySet())),
            selector.reachedBy(ids),
            selector.earnedBy(ids)
        );
        pass.consider(selector.activeMilestones());
        pass.save();
        return pass.results.values();
    }

    /**
     * Saves a milestone counted in hours, shifts, or years.
     * @param draft the milestone; exactly one threshold is set
     * @return the saved milestone
     * @throws PW_Exception PW_Error_Validation for a bad name or number, PW_Error_Rec_No_Threshold
     *   unless exactly one threshold is set
     */
    public PW_MilestoneViewDto saveMilestone(PW_MilestoneDraftDto draft) {
        PW_Milestone__c milestone = PW_RecognitionAwardsMilestones.recordOf(draft);
        try {
            if (milestone.Id == null) {
                Database.insert(milestone, AccessLevel.USER_MODE);
            } else {
                Database.update(milestone, AccessLevel.USER_MODE);
            }
        } catch (DmlException error) {
            throw PW_Exception.validation(LABEL_VALIDATION, error.getMessage());
        } catch (SecurityException error) {
            throw PW_Exception.notAuthorized(error.getMessage());
        }
        return PW_RecognitionAwardsMilestones.viewOf(milestone);
    }

    /**
     * Lists the org's active milestones, by type and threshold.
     * @return the milestones; none has a reached date
     */
    public List<PW_MilestoneViewDto> listMilestones() {
        List<PW_MilestoneViewDto> views = new List<PW_MilestoneViewDto>();
        for (PW_Milestone__c milestone : selector.activeMilestones()) {
            views.add(PW_RecognitionAwardsMilestones.viewOf(milestone));
        }
        return views;
    }

    /**
     * Gives one badge to people by hand. Someone who already has it keeps the one they have.
     * @param badgeId the badge
     * @param contactIds the people, at most 200
     * @return one result per person asked, in the order asked
     * @throws PW_Exception PW_Error_Too_Many for more than 200 people, PW_Error_Not_Found when the
     *   badge is gone or retired
     */
    public List<PW_RecordResultDto> awardBadge(Id badgeId, List<Id> contactIds) {
        Set<Id> ids = distinct(contactIds);
        if (selector.activeBadge(badgeId) == null) {
            throw new PW_Exception('No such active badge').withLabelKey(LABEL_NOT_FOUND);
        }
        PW_RecognitionAwardsBadges gift = new PW_RecognitionAwardsBadges(badgeId);
        gift.give(ids.isEmpty() ? new List<Contact>() : selector.peopleWithBadge(ids, badgeId));
        List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
        for (Id contactId : ids) {
            results.add(gift.resultFor(contactId));
        }
        return results;
    }

    /**
     * Makes a certificate PDF for each Volunteer Milestone through the document provider, saves it as
     * a file on the Volunteer Milestone, and emails it.
     * @param volunteerMilestoneIds the Volunteer Milestones, at most 200
     * @return a link to each certificate made
     * @throws PW_Exception PW_Error_Rec_No_Document_Provider when no usable provider is set,
     *   PW_Error_Too_Many for more than 200
     */
    public List<PW_FileLinkDto> issueCertificates(List<Id> volunteerMilestoneIds) {
        Callable provider = documentProvider();
        Set<Id> ids = distinct(volunteerMilestoneIds);
        if (ids.isEmpty()) {
            return new List<PW_FileLinkDto>();
        }
        PW_RecognitionAwardsCertificates certificates = new PW_RecognitionAwardsCertificates(provider);
        certificates.render(selector.forCertificates(ids));
        return certificates.save();
    }

    // The ids without blanks or repeats, in the order given; more than 200 is refused.
    private static Set<Id> distinct(List<Id> ids) {
        Set<Id> result = new Set<Id>(ids ?? new List<Id>());
        result.remove(null);
        if (result.size() > MAX_BATCH) {
            throw new PW_Exception('More than 200 at once').withLabelKey(LABEL_TOO_MANY);
        }
        return result;
    }

    // The provider named in Portwood Settings. Interim until A22 adds the PW_DocumentProvider
    // interface: the class is resolved by name and called through System.Callable.
    private static Callable documentProvider() {
        PW_Settings__mdt settings = settingsOverride ?? PW_Settings__mdt.getInstance(SETTINGS_RECORD);
        String className = settings?.PW_Document_Provider__c;
        Type providerType = String.isBlank(className) ? null : Type.forName(className.trim());
        Object provider = providerType?.newInstance();
        if (!(provider instanceof Callable)) {
            throw new PW_Exception('No usable document provider').withLabelKey(LABEL_NO_PROVIDER);
        }
        return (Callable) provider;
    }
}
