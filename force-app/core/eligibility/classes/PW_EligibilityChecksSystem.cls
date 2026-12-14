/**
 * The portal's side of the eligibility checks: runs the named eligibility queries in system mode,
 * and says whether the signed-in person may see every shift they asked about.
 *
 * Why system mode and without sharing: `Eligibility.checkMyEligibility` runs as the site guest
 * user, who holds no object permissions and no sharing by design (see the guest-safe endpoint
 * standards), yet a volunteer must learn which shifts they can take and why not. The generated
 * `PW_GuestEligibilityResource` resolves the session through `PW_IdentityResolver` and checks the
 * `self` scope before the service runs. The same holds for `checkForContact`, the system-mode
 * route for other portal services that run as the guest (ASG-002 claims a shift with it): its
 * caller passes the Contact it resolved through `PW_IdentityResolver`, never an Id from the
 * client. `checkForContacts` is the same route for several resolved people at once (a group
 * sign-up checks each member), within the same query budget. Staff calls use it for one query only: a user who may not open Background Check records
 * (only safety officers may) still needs to know whether a person is cleared, so
 * `PW_EligibilityChecksSelector` reads each check's status and expiry here, for Contacts the user
 * can already see. Only `PW_EligibilityChecksService.checkMyEligibility`, `checkForContact`, `checkForContacts`, and
 * that one selector read use this class. It runs only the fixed, read-only queries `PW_EligibilityChecksSelector` names, each
 * filtered by the signed-in person's own Contact Id or by the shifts that person asked about, and
 * the service answers a shift the person may not see as an unknown shift and returns only result
 * DTOs, never records. It never writes.
 */
public without sharing class PW_EligibilityChecksSystem implements PW_EligibilityChecksSelector.Reader {
    private static final String INVITE_ONLY = 'Invite Only';
    private static final String SAME_AS_ROLE = 'Same as Role';
    private static final String SAME_AS_PROGRAM = 'Same as Program';
    private static final String LABEL_UNKNOWN_SHIFT = 'PW_Error_Elg_Unknown_Shift';

    // How many results closeHidden closed, so a one-person portal call can refuse instead.
    private Integer hiddenCount = 0;

    /**
     * Checks one person, already resolved through `PW_IdentityResolver`, against shifts, in system
     * mode: the portal route for services that run as the site guest user (for example claiming a
     * shift). Reads only that person's records and the shifts passed in; a shift the person may not
     * see is refused as an unknown shift.
     * @param contactId the resolved person; never an Id the client sent
     * @param shiftIds the shifts, at most 50
     * @return one result per shift, all about that person
     */
    public static List<PW_EligibilityResultDto> checkForContact(Id contactId, List<Id> shiftIds) {
        requireContacts(new Set<Id>{ contactId });
        PW_EligibilityChecksSystem reader = new PW_EligibilityChecksSystem();
        List<PW_EligibilityResultDto> results = PW_EligibilityChecksService.checkForContacts(
            reader,
            new List<Id>{ contactId },
            shiftIds
        );
        if (reader.hiddenCount > 0) {
            throw new PW_Exception('A shift is not open to this person').withLabelKey(LABEL_UNKNOWN_SHIFT);
        }
        return results;
    }

    /**
     * Checks several resolved people against shifts at once, in system mode, within the same query
     * budget as one person (a group sign-up checks each member). A shift a person may not see is
     * answered for that person as closed and not eligible, without failing the others.
     * @param contactIds the resolved people, at most 200; never Ids the client sent
     * @param shiftIds the shifts, at most 50
     * @return each person's results, one per shift, by Contact Id
     */
    public static Map<Id, List<PW_EligibilityResultDto>> checkForContacts(Set<Id> contactIds, Set<Id> shiftIds) {
        requireContacts(contactIds);
        Map<Id, List<PW_EligibilityResultDto>> byContact = new Map<Id, List<PW_EligibilityResultDto>>();
        for (Id contactId : contactIds) {
            byContact.put(contactId, new List<PW_EligibilityResultDto>());
        }
        List<Id> shifts = shiftIds == null ? null : new List<Id>(shiftIds);
        for (
            PW_EligibilityResultDto result : PW_EligibilityChecksService.checkForContacts(
                new PW_EligibilityChecksSystem(),
                new List<Id>(contactIds),
                shifts
            )
        ) {
            byContact.get(result.contactId).add(result);
        }
        return byContact;
    }

    private static void requireContacts(Set<Id> contactIds) {
        if (contactIds == null || contactIds.isEmpty()) {
            throw PW_Exception.notAuthorized('No resolved person');
        }
        for (Id contactId : contactIds) {
            if (contactId?.getSObjectType() != Contact.SObjectType) {
                throw PW_Exception.notAuthorized('No resolved person');
            }
        }
    }

    /**
     * Runs a named query in system mode.
     * @param name the query
     * @param binds the values the query binds, by name
     * @return the records
     */
    public List<SObject> read(PW_EligibilityChecksSelector.Query name, Map<String, Object> binds) {
        return Database.queryWithBinds(PW_EligibilityChecksSelector.soql(name), binds, AccessLevel.SYSTEM_MODE);
    }

    /**
     * Closes, for each person, the shifts they may not see: an Invite Only shift (on its own, or
     * through its role or program) needs an Invite for that person to the shift, role, or program.
     * Such a result is not eligible, with only a ShiftClosed reason, so nothing else about the
     * shift shows.
     * @param results the results, one per person and shift
     * @param shifts the shifts, read with their role's and program's visibility
     */
    public void closeHidden(List<PW_EligibilityResultDto> results, List<PW_Shift__c> shifts) {
        Map<Id, PW_Shift__c> inviteOnly = new Map<Id, PW_Shift__c>();
        for (PW_Shift__c shift : shifts) {
            if (visibilityOf(shift) == INVITE_ONLY) {
                inviteOnly.put(shift.Id, shift);
            }
        }
        if (inviteOnly.isEmpty()) {
            return;
        }
        Set<String> invited = invitations(results, inviteOnly.values());
        for (PW_EligibilityResultDto result : results) {
            PW_Shift__c shift = inviteOnly.get(result.shiftId);
            if (shift != null && !isInvited(invited, result.contactId, shift)) {
                result.eligible = false;
                result.reasons = new List<PW_EligibilityReasonDto>{ PW_EligibilityFacts.reasonOf('ShiftClosed') };
                hiddenCount++;
            }
        }
    }

    private static Boolean isInvited(Set<String> invited, Id contactId, PW_Shift__c shift) {
        for (Id way : new List<Id>{ shift.Id, shift.PW_Role__c, shift.PW_Role__r?.PW_Program__c }) {
            if (invited.contains(contactId + '|' + way)) {
                return true;
            }
        }
        return false;
    }

    private static String visibilityOf(PW_Shift__c shift) {
        String visibility = shift.PW_Visibility__c;
        if (String.isBlank(visibility) || visibility == SAME_AS_ROLE) {
            visibility = shift.PW_Role__r?.PW_Visibility__c;
        }
        if (String.isBlank(visibility) || visibility == SAME_AS_PROGRAM) {
            visibility = shift.PW_Role__r?.PW_Program__r?.PW_Visibility__c;
        }
        return visibility;
    }

    // Each Invite as 'contactId|invitedToId', for the people and shifts (and their roles and
    // programs) in one query.
    private Set<String> invitations(List<PW_EligibilityResultDto> results, List<PW_Shift__c> shifts) {
        Set<Id> contactIds = new Set<Id>();
        for (PW_EligibilityResultDto result : results) {
            contactIds.add(result.contactId);
        }
        Set<Id> shiftIds = new Set<Id>();
        Set<Id> roleIds = new Set<Id>();
        Set<Id> programIds = new Set<Id>();
        for (PW_Shift__c shift : shifts) {
            shiftIds.add(shift.Id);
            roleIds.add(shift.PW_Role__c);
            programIds.add(shift.PW_Role__r?.PW_Program__c);
        }
        Map<String, Object> binds = new Map<String, Object>{
            'contactIds' => contactIds,
            'shiftIds' => shiftIds,
            'roleIds' => roleIds,
            'programIds' => programIds
        };
        Set<String> invited = new Set<String>();
        for (SObject row : read(PW_EligibilityChecksSelector.Query.INVITES, binds)) {
            PW_Invite__c invite = (PW_Invite__c) row;
            for (Id way : new List<Id>{ invite.PW_Shift__c, invite.PW_Role__c, invite.PW_Program__c }) {
                invited.add(invite.PW_Contact__c + '|' + way);
            }
        }
        return invited;
    }
}
