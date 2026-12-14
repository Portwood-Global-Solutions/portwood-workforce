/**
 * The Signing part of the Waiver service: staff list signed waivers and who still must sign;
 * volunteers (or a kiosk at the counter) list and sign the waivers they need and see what they
 * signed; Flow records signatures made elsewhere; and a nightly run expires old signatures. Staff
 * operations read through PW_WaiverSigningSelector in user mode. Portal, Flow, and nightly operations
 * check their input and the identity's scope here, then read and write through
 * PW_WaiverSigningSystem.
 */
public with sharing class PW_WaiverSigningService implements PW_IWaiverSigningService {
    /** The most items one call takes. */
    public static final Integer MAX_ITEMS = 200;
    /** Label key for a call over MAX_ITEMS. */
    public static final String LABEL_TOO_MANY = 'PW_Error_Too_Many';
    /** Label key for text that changed while the person read it. */
    public static final String LABEL_TEXT_CHANGED = 'PW_Error_Wvr_Text_Changed';
    /** Label key for a missing consent to sign online. */
    public static final String LABEL_CONSENT_MISSING = 'PW_Error_Wvr_Consent_Missing';
    /** Label key for a waiver not read to the end. */
    public static final String LABEL_NOT_SCROLLED = 'PW_Error_Wvr_Not_Scrolled';
    /** Label key for a minor signing a waiver a guardian must sign. */
    public static final String LABEL_GUARDIAN_REQUIRED = 'PW_Error_Wvr_Guardian_Required';

    private final PW_WaiverSigningSelector selector;

    /**
     * Builds the service. Touches no data.
     */
    public PW_WaiverSigningService() {
        this.selector = new PW_WaiverSigningSelector();
    }

    /**
     * Signed waivers for volunteers, newest first (the Volunteer 360 Waivers tab).
     * @param contactIds the volunteers, at most 200
     * @return one view per signature the user may see
     */
    public List<PW_SignedWaiverViewDto> listSignedWaivers(List<Id> contactIds) {
        refuseIf(contactIds == null, invalid());
        refuseIf(contactIds.size() > MAX_ITEMS, tooMany());
        if (contactIds.isEmpty() || !Schema.SObjectType.PW_Waiver_Acceptance__c.isAccessible()) {
            return new List<PW_SignedWaiverViewDto>();
        }
        List<PW_Waiver_Acceptance__c> signatures = selector.selectSignatures(new Set<Id>(contactIds));
        Set<Id> fileIds = PW_WaiverSigningViews.pdfIdsOf(signatures);
        // The PDFs of signatures the user can read, by their own file Ids. A staff user may not have
        // sharing on the file itself, so its name is read in system mode; the download still follows file sharing.
        Map<Id, ContentVersion> files = fileIds.isEmpty()
            ? new Map<Id, ContentVersion>()
            : PW_WaiverSigningSystem.files(fileIds);
        return PW_WaiverSigningViews.views(signatures, files);
    }

    /**
     * Who must sign which waiver, from their roles' Waiver requirements and their Confirmed
     * Assignments, with whether each has signed. At most 2000 rows, by next shift.
     * @param query the waiver, shift, range, and Not signed filter
     * @return one row per person and waiver
     */
    public List<PW_WaiverRosterRowDto> listWaiverRoster(PW_WaiverRosterQueryDto query) {
        return new PW_WaiverSigningRoster(selector, query ?? new PW_WaiverRosterQueryDto()).rows();
    }

    /**
     * The waivers the signed-in volunteer, or the minors they sign for, must sign now, and one
     * Background Check Form per check of theirs waiting for it; at a kiosk, the waivers of one person
     * booked there today.
     * @param identity the resolved portal identity
     * @param forContactId one person to list for, or null for the volunteer and their minors
     * @return one entry per person and waiver, the volunteer first
     */
    public List<PW_WaiverToSignDto> listWaiversToSign(PW_Identity identity, Id forContactId) {
        Boolean kiosk = PW_WaiverSigningPortal.isKiosk(identity);
        Id selfId = kiosk ? null : identity.contactId;
        Map<Id, Contact> listed = kiosk ? null : PW_WaiverSigningPortal.listedPeople(selfId, forContactId);
        List<PW_Assignment__c> bookings = kiosk
            ? PW_WaiverSigningPortal.kioskBookings(identity, forContactId)
            : PW_WaiverSigningPortal.bookingsOf(listed.keySet());
        PW_WaiverSigningNeeds needs = new PW_WaiverSigningNeeds(bookings);
        Set<String> series = needs.roleIds().isEmpty()
            ? new Set<String>()
            : needs.addRequirements(PW_WaiverSigningSystem.waiverRequirements(needs.roleIds()), null);
        // A38: one Background Check Form per check waiting for it; never at a kiosk.
        Set<String> wanted = needs.addChecks(
            kiosk ? new List<Contact>() : listed.values(),
            PW_WaiverSigningNeeds.checkFormSeries()
        );
        wanted.addAll(series);
        if (wanted.isEmpty()) {
            return new List<PW_WaiverToSignDto>();
        }
        needs.addTemplates(PW_WaiverSigningSystem.activeTemplates(wanted));
        if (!series.isEmpty()) {
            needs.addSignatures(PW_WaiverSigningSystem.currentSignatures(needs.contactIds(), series, Date.today()));
        }
        return PW_WaiverSigningPortal.toSign(needs.each(), selfId);
    }

    /**
     * Stores a signature with its audit fields, drawn mark, and signed PDF: for the signed-in
     * volunteer, for a minor whose Guardian they are, or, at a kiosk, for a person booked there today.
     * With backgroundCheckId it signs that check's Background Check Form and records it on the check.
     * @param identity the resolved portal identity
     * @param request the waiver, the person, and the evidence
     * @return the stored signature
     */
    public PW_SignWaiverResultDto signWaiver(PW_Identity identity, PW_SignWaiverRequestDto request) {
        Boolean kiosk = PW_WaiverSigningPortal.isKiosk(identity);
        Blob ink = PW_WaiverSigningPortal.checked(request);
        List<Contact> signer = kiosk
            ? new List<Contact>{ PW_WaiverSigningPortal.kioskPerson(identity, request.forContactId) }
            : PW_WaiverSigningPortal.personSigner(identity.contactId, request.forContactId);
        PW_Waiver_Template__c template = PW_WaiverSigningSystem.template(request.templateId);
        PW_WaiverSigningPortal.checkTemplate(template, request, signer);
        PW_CheckConsentDto consent = PW_WaiverSigningPortal.checkConsent(
            request,
            template,
            kiosk ? null : signer[0].Id
        );
        PW_SignWaiverResultDto saved = PW_WaiverSigningSystem.sign(
            new PW_WaiverSigningEvidence(template, signer, request).at(kiosk ? 'Kiosk' : 'Portal').withInk(ink)
        );
        // A38: the signed Background Check Form goes on its check in the same transaction.
        PW_WaiverSigningPortal.recordConsent(consent, saved);
        return saved;
    }

    /**
     * The signed-in volunteer's signatures, and those they signed as Guardian, newest first.
     * @param identity the resolved portal identity
     * @return one view per signature, with its PDF link
     */
    public List<PW_SignedWaiverViewDto> listMySignedWaivers(PW_Identity identity) {
        refuseIf(identity?.hasScope(PW_Identity.SCOPE_SELF) != true, notAuthorized());
        List<PW_Waiver_Acceptance__c> signatures = PW_WaiverSigningSystem.signedBy(identity.contactId);
        Set<Id> fileIds = PW_WaiverSigningViews.pdfIdsOf(signatures);
        Map<Id, ContentVersion> files = fileIds.isEmpty()
            ? new Map<Id, ContentVersion>()
            : PW_WaiverSigningSystem.files(fileIds);
        return PW_WaiverSigningViews.views(signatures, files);
    }

    /**
     * Records signatures made outside the portal (DocGen, paper), from Flow. A bad row fails alone.
     * @param acceptances the outside signatures, at most 200
     * @return one result per row, in order
     */
    public List<PW_RecordResultDto> recordExternalAcceptances(List<PW_ExternalAcceptanceDto> acceptances) {
        refuseIf(acceptances == null, invalid());
        refuseIf(acceptances.size() > MAX_ITEMS, tooMany());
        return acceptances.isEmpty()
            ? new List<PW_RecordResultDto>()
            : PW_WaiverSigningSystem.recordExternal(acceptances);
    }

    /**
     * Marks up to 200 lapsed signatures Expired and emails reminders ahead of expiry. The nightly
     * PW_WaiverExpiryJob covers any number.
     * @param asOf the day of the run, or null for today
     * @return the number of signatures marked Expired
     */
    public Integer expireAcceptances(Date asOf) {
        Date day = asOf ?? Date.today();
        return PW_WaiverSigningSystem.expire(PW_WaiverSigningSystem.due(day, MAX_ITEMS), day);
    }

    // Shared helpers --------------------------------------------------------------------------

    private static PW_Exception invalid() {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The input failed a check');
    }

    private static PW_Exception tooMany() {
        return PW_Exception.validation(LABEL_TOO_MANY, 'More than 200 at once');
    }

    private static PW_Exception notAuthorized() {
        return PW_Exception.notAuthorized('No identity that may sign waivers');
    }

    private static void refuseIf(Boolean refused, PW_Exception refusal) {
        if (refused) {
            throw refusal;
        }
    }
}
