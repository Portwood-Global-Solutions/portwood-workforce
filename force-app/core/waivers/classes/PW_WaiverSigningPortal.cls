/**
 * The portal side of the Signing part: who a call may act for (the signed-in volunteer and the
 * minors whose Guardian they are, or one person booked today at a kiosk's place), the checks on a
 * signing, and the waivers to sign. Reads through PW_WaiverSigningSystem, which serves the guest
 * user; every read is limited here to the people the identity may act for.
 */
public inherited sharing class PW_WaiverSigningPortal {
    private static final Datetime FAR_FUTURE = Datetime.newInstanceGmt(4000, 1, 1);

    /**
     * Says whether the identity is a kiosk; refuses one that is neither a kiosk nor a person.
     * @param identity the resolved identity
     * @return true for a kiosk
     */
    public static Boolean isKiosk(PW_Identity identity) {
        if (identity?.hasScope(PW_Identity.SCOPE_KIOSK) == true) {
            return true;
        }
        refuseIf(identity?.hasScope(PW_Identity.SCOPE_SELF) != true, notAuthorized());
        return false;
    }

    /**
     * The upcoming bookings of the volunteer and the minors they sign for, or of one of them.
     * @param selfId the signed-in volunteer
     * @param forContactId one of them, or null for all
     * @return the bookings
     */
    public static List<PW_Assignment__c> bookingsOf(Id selfId, Id forContactId) {
        Set<Id> mayList = new Set<Id>{ selfId };
        for (Contact person : PW_WaiverSigningSystem.selfAndMinors(selfId).values()) {
            if (person.PW_Guardian__c == selfId && PW_WaiverSigningViews.isMinor(person)) {
                mayList.add(person.Id);
            }
        }
        refuseIf(forContactId != null && !mayList.contains(forContactId), notFound());
        Set<Id> listed = forContactId == null ? mayList : new Set<Id>{ forContactId };
        return PW_WaiverSigningSystem.bookings(listed, PW_WaiverSigningViews.startOfToday(null), FAR_FUTURE);
    }

    /**
     * The bookings today at a kiosk's place of the one person it names.
     * @param identity the kiosk
     * @param forContactId the person
     * @return the bookings, never empty
     */
    public static List<PW_Assignment__c> kioskBookings(PW_Identity identity, Id forContactId) {
        PW_Kiosk_Device__c device = PW_WaiverSigningSystem.activeKiosk(identity.kioskDeviceId);
        refuseIf(device == null, notAuthorized());
        refuseIf(forContactId == null, kskNotHere());
        Set<Id> places = new Set<Id>{ device.PW_Location__c, device.PW_Event__c };
        places.remove(null);
        String zoneId = device.PW_Location__r?.PW_Time_Zone__c;
        Datetime starts = PW_WaiverSigningViews.startOfToday(
            String.isBlank(zoneId) ? null : TimeZone.getTimeZone(zoneId)
        );
        List<PW_Assignment__c> here = new List<PW_Assignment__c>();
        for (
            PW_Assignment__c booking : PW_WaiverSigningSystem.bookings(
                new Set<Id>{ forContactId },
                starts,
                starts.addDays(1)
            )
        ) {
            if (
                places.contains(booking.PW_Shift__r.PW_Location__c) || places.contains(booking.PW_Shift__r.PW_Event__c)
            ) {
                here.add(booking);
            }
        }
        refuseIf(here.isEmpty(), kskNotHere());
        return here;
    }

    /**
     * The person a kiosk signs for, who must be booked there today.
     * @param identity the kiosk
     * @param forContactId the person
     * @return the person, with Id, the name in LastName, and Birthdate
     */
    public static Contact kioskPerson(PW_Identity identity, Id forContactId) {
        PW_Assignment__c booking = kioskBookings(identity, forContactId)[0];
        return new Contact(
            Id = booking.PW_Contact__c,
            LastName = booking.PW_Contact__r?.Name,
            Birthdate = booking.PW_Contact__r?.Birthdate
        );
    }

    /**
     * The person covered first, then the guardian who signs for them when it is not themselves.
     * @param selfId the signed-in volunteer
     * @param forContactId the person covered, or null for themselves
     * @return the person covered, and the guardian if any
     */
    public static List<Contact> personSigner(Id selfId, Id forContactId) {
        Map<Id, Contact> people = PW_WaiverSigningSystem.selfAndMinors(selfId);
        Contact self = people.get(selfId);
        refuseIf(self == null, notAuthorized());
        if (forContactId == null || forContactId == selfId) {
            return new List<Contact>{ self };
        }
        Contact minor = people.get(forContactId);
        refuseIf(minor?.PW_Guardian__c != selfId || !PW_WaiverSigningViews.isMinor(minor), notFound());
        return new List<Contact>{ minor, self };
    }

    /**
     * The waivers still to sign, the volunteer's first.
     * @param needs who needs which waiver
     * @param selfId the signed-in volunteer, or null at a kiosk
     * @return one entry per person and waiver
     */
    public static List<PW_WaiverToSignDto> toSign(List<PW_WaiverSigningNeeds.Need> needs, Id selfId) {
        List<PW_WaiverToSignDto> selfFirst = new List<PW_WaiverToSignDto>();
        List<PW_WaiverToSignDto> others = new List<PW_WaiverToSignDto>();
        for (PW_WaiverSigningNeeds.Need need : needs) {
            if (need.isSigned()) {
                continue;
            }
            PW_WaiverToSignDto entry = new PW_WaiverToSignDto();
            entry.templateId = need.template.Id;
            entry.name = need.template.Name;
            entry.version = need.template.PW_Version__c?.intValue();
            entry.bodyHtml = need.template.PW_Body__c;
            entry.textDigest = PW_WaiverSigningViews.digestOf(need.template);
            entry.forContactId = need.person.Id;
            entry.forContactName = need.person.LastName;
            entry.guardianSigning = need.template.PW_Requires_Guardian__c && PW_WaiverSigningViews.isMinor(need.person);
            List<PW_WaiverToSignDto> target = need.person.Id == selfId ? selfFirst : others;
            target.add(entry);
        }
        selfFirst.addAll(others);
        return selfFirst;
    }

    private static PW_Exception kskNotHere() {
        return PW_Exception.validation(PW_WaiverSigningSystem.LABEL_KSK_NOT_HERE, 'Not booked here today');
    }

    /**
     * Checks a request's shape and the reader's answers.
     * @param request the request
     * @return the decoded drawn mark, or null
     */
    public static Blob checked(PW_SignWaiverRequestDto request) {
        refuseIf(request == null || request.templateId == null, invalid());
        String typedName = request.typedName?.trim();
        String digest = request.textDigestShown?.trim();
        List<Boolean> problems = new List<Boolean>{
            String.isBlank(typedName),
            typedName?.length() > 120,
            String.isBlank(digest),
            digest?.length() > 64,
            request.inkImage?.length() > 400000
        };
        refuseIf(new Set<Boolean>(problems).contains(true), invalid());
        refuseIf(
            request.consentGiven != true,
            PW_Exception.validation(PW_WaiverSigningService.LABEL_CONSENT_MISSING, 'No consent to sign online')
        );
        refuseIf(
            request.scrolledToEnd != true,
            PW_Exception.validation(PW_WaiverSigningService.LABEL_NOT_SCROLLED, 'The waiver was not read to the end')
        );
        return ink(request);
    }

    /**
     * Checks the waiver is Active, shows the text the reader saw, and has a guardian for a minor
     * when it must.
     * @param template the waiver version
     * @param request the request
     * @param signer the person covered, and the guardian if any
     */
    public static void checkTemplate(
        PW_Waiver_Template__c template,
        PW_SignWaiverRequestDto request,
        List<Contact> signer
    ) {
        refuseIf(template == null || template.PW_Status__c == 'Draft', notFound());
        Boolean sameText =
            template.PW_Status__c != 'Retired' &&
            PW_Digest.constantTimeEquals(
                PW_WaiverSigningViews.digestOf(template),
                request.textDigestShown.trim().toLowerCase()
            );
        refuseIf(
            !sameText,
            PW_Exception.validation(PW_WaiverSigningService.LABEL_TEXT_CHANGED, 'The waiver text changed')
        );
        Boolean minorAlone = signer.size() == 1 && PW_WaiverSigningViews.isMinor(signer[0]);
        refuseIf(
            minorAlone && template.PW_Requires_Guardian__c,
            PW_Exception.validation(PW_WaiverSigningService.LABEL_GUARDIAN_REQUIRED, 'A guardian must sign for a minor')
        );
    }

    private static Blob ink(PW_SignWaiverRequestDto request) {
        if (String.isBlank(request.inkImage)) {
            request.inkImage = null;
            return null;
        }
        request.inkImage = request.inkImage.trim().removeStart('data:image/png;base64,');
        refuseIf(!request.inkImage.startsWith('iVBORw0KGgo'), invalid());
        try {
            return EncodingUtil.base64Decode(request.inkImage);
        } catch (Exception error) {
            throw invalid();
        }
    }

    private static PW_Exception invalid() {
        return PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The input failed a check');
    }

    private static PW_Exception notFound() {
        return PW_Exception.validation(PW_WaiverSigningSystem.LABEL_NOT_FOUND, 'Not in the caller\'s scope');
    }

    private static void refuseIf(Boolean refused, PW_Exception refusal) {
        if (refused) {
            throw refusal;
        }
    }

    private static PW_Exception notAuthorized() {
        return PW_Exception.notAuthorized('No identity that may sign waivers');
    }
}
