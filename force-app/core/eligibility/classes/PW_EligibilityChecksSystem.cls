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
 * client. Staff calls use it for one query only: a user who may not open Background Check records
 * (only safety officers may) still needs to know whether a person is cleared, so
 * `PW_EligibilityChecksSelector` reads each check's status and expiry here, for Contacts the user
 * can already see. Only `PW_EligibilityChecksService.checkMyEligibility`, `checkForContact`, and
 * that one selector read use this class. It runs only the fixed, read-only queries `PW_EligibilityChecksSelector` names, each
 * filtered by the signed-in person's own Contact Id or by the shifts that person asked about, and
 * the service answers a shift the person may not see as an unknown shift and returns only result
 * DTOs, never records. It never writes.
 */
public without sharing class PW_EligibilityChecksSystem implements PW_EligibilityChecksSelector.Reader {
    private static final String INVITE_ONLY = 'Invite Only';
    private static final String SAME_AS_ROLE = 'Same as Role';
    private static final String SAME_AS_PROGRAM = 'Same as Program';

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
        if (contactId?.getSObjectType() != Contact.SObjectType) {
            throw PW_Exception.notAuthorized('No resolved person');
        }
        return PW_EligibilityChecksService.checkForContact(new PW_EligibilityChecksSystem(), contactId, shiftIds);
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
     * Whether a person may see every one of these shifts. An Invite Only shift (on its own, or
     * through its role or program) needs an Invite for that person to the shift, role, or program.
     * @param contactId the signed-in person
     * @param shifts the shifts, read with their role's and program's visibility
     * @return true when the person may see them all
     */
    public Boolean canSeeAll(Id contactId, List<PW_Shift__c> shifts) {
        List<PW_Shift__c> inviteOnly = new List<PW_Shift__c>();
        for (PW_Shift__c shift : shifts) {
            if (visibilityOf(shift) == INVITE_ONLY) {
                inviteOnly.add(shift);
            }
        }
        if (inviteOnly.isEmpty()) {
            return true;
        }
        Set<Id> invitedTo = invitedTo(contactId, inviteOnly);
        for (PW_Shift__c shift : inviteOnly) {
            Set<Id> ways = new Set<Id>{ shift.Id, shift.PW_Role__c, shift.PW_Role__r?.PW_Program__c };
            ways.retainAll(invitedTo);
            if (ways.isEmpty()) {
                return false;
            }
        }
        return true;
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

    private Set<Id> invitedTo(Id contactId, List<PW_Shift__c> shifts) {
        Set<Id> shiftIds = new Set<Id>();
        Set<Id> roleIds = new Set<Id>();
        Set<Id> programIds = new Set<Id>();
        for (PW_Shift__c shift : shifts) {
            shiftIds.add(shift.Id);
            roleIds.add(shift.PW_Role__c);
            programIds.add(shift.PW_Role__r?.PW_Program__c);
        }
        Map<String, Object> binds = new Map<String, Object>{
            'contactId' => contactId,
            'shiftIds' => shiftIds,
            'roleIds' => roleIds,
            'programIds' => programIds
        };
        Set<Id> invited = new Set<Id>();
        for (SObject row : read(PW_EligibilityChecksSelector.Query.INVITES, binds)) {
            PW_Invite__c invite = (PW_Invite__c) row;
            invited.addAll(new List<Id>{ invite.PW_Shift__c, invite.PW_Role__c, invite.PW_Program__c });
        }
        invited.remove(null);
        return invited;
    }
}
