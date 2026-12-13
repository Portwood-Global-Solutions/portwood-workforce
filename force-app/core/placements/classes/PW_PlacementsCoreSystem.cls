/**
 * The portal paths of the Core part of the Placements service (PLC-001): My Commitments and logging
 * hours against one's own placement, plus the one system-managed field Portwood sets for staff.
 *
 * Without sharing and in system mode because volunteers come from the portal as the site's guest
 * user (or a portal user), who has no access to Placements or Time Entries, and because Thanked On
 * is read-only for every user. It makes up for that itself: every portal call first requires the
 * self scope on the resolved identity, then reads and writes only that person's own placements.
 * Ids from the client are never trusted: a placement that is not the person's answers
 * PW_Error_Not_Found, the same as one that does not exist.
 */
public without sharing class PW_PlacementsCoreSystem {
    private static final String LABEL_TOO_HIGH = 'PW_Error_Hrs_Hours_Too_High';
    private static final String PENDING = 'Pending';
    private static final String SOURCE = 'Placement';
    private static final Decimal MAX_DAY_HOURS = 24;
    private static final Integer MAX_DESCRIPTION = 1000;

    private final PW_PlacementsCoreSelector selector = new PW_PlacementsCoreSelector(AccessLevel.SYSTEM_MODE);

    /**
     * Placements.listMyCommitments: the person's own placements, newest first.
     * @param identity the resolved portal identity, which needs the self scope
     * @return the placements at a glance
     */
    public List<PW_PlacementViewDto> listMyCommitments(PW_Identity identity) {
        requireSelf(identity);
        List<PW_Placement__c> records = selector.ofContact(identity.contactId);
        return PW_PlacementsCoreSelector.views(
            records,
            selector.hoursByPlacement(PW_PlacementsCoreSelector.idsOf(records))
        );
    }

    /**
     * Placements.logMyPlacementHours: a Pending Time Entry on the person's own open placement, for
     * its supervisor to approve.
     * @param identity the resolved portal identity, which needs the self scope
     * @param entry the placement, day, hours, and what was done
     * @return the hours line
     */
    public PW_TimeEntryViewDto logMyPlacementHours(PW_Identity identity, PW_PlacementHoursInputDto entry) {
        requireSelf(identity);
        checkEntry(entry);
        PW_Placement__c placement = isPlacement(entry.placementId) ? selector.byId(entry.placementId) : null;
        checkOpen(placement, identity, entry.entryDate);
        PW_Time_Entry__c line = new PW_Time_Entry__c(
            PW_Contact__c = identity.contactId,
            PW_Placement__c = placement.Id,
            PW_Program__c = placement.PW_Role__r?.PW_Program__c,
            PW_Chapter__c = placement.PW_Chapter__c ?? placement.PW_Role__r?.PW_Program__r?.PW_Chapter__c,
            PW_Date__c = entry.entryDate,
            PW_Hours__c = entry.hours,
            PW_Description__c = entry.description?.trim(),
            PW_Status__c = PENDING
        );
        Database.insert(line, AccessLevel.SYSTEM_MODE);
        return viewOf(line, placement);
    }

    /**
     * Records that the placement's thank-you went out, so it goes only once.
     * @param placementId the placement
     */
    public void markThanked(Id placementId) {
        Database.update(
            new PW_Placement__c(Id = placementId, PW_Thanked_On__c = System.now()),
            AccessLevel.SYSTEM_MODE
        );
    }

    private static void requireSelf(PW_Identity identity) {
        if (identity == null || identity.contactId == null || !identity.hasScope(PW_Identity.SCOPE_SELF)) {
            throw PW_Exception.notAuthorized('The session does not have the self scope');
        }
    }

    private static Boolean isPlacement(Id recordId) {
        return recordId != null && recordId.getSObjectType() == PW_Placement__c.SObjectType;
    }

    // Someone else's placement answers Not Found, the same as one that does not exist.
    private static void checkOpen(PW_Placement__c placement, PW_Identity identity, Date workDate) {
        if (placement == null || placement.PW_Contact__c != identity.contactId) {
            throw new PW_Exception('Not one of this person\'s placements')
                .withLabelKey(PW_PlacementsCoreService.LABEL_NOT_FOUND);
        }
        if (hasEnded(placement, workDate)) {
            throw new PW_Exception('The placement has ended').withLabelKey(PW_PlacementsCoreService.LABEL_ENDED);
        }
        if (workDate < placement.PW_Start_Date__c) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The day is before the placement starts');
        }
    }

    private static Boolean hasEnded(PW_Placement__c placement, Date workDate) {
        return PW_PlacementsCoreSelector.CLOSED.contains(placement.PW_Status__c) ||
            (placement.PW_End_Date__c != null &&
            placement.PW_End_Date__c < workDate);
    }

    private static void checkEntry(PW_PlacementHoursInputDto entry) {
        if (entry == null || entry.placementId == null) {
            throw new PW_Exception('No placement given').withLabelKey(PW_PlacementsCoreService.LABEL_NOT_FOUND);
        }
        if (entry.hours != null && entry.hours > MAX_DAY_HOURS) {
            throw PW_Exception.validation(LABEL_TOO_HIGH, 'More hours than fit in one day');
        }
        Boolean valid =
            entry.entryDate != null &&
            entry.entryDate <= Date.today() &&
            entry.hours != null &&
            entry.hours > 0 &&
            (entry.description == null ||
            entry.description.length() <= MAX_DESCRIPTION);
        if (!valid) {
            throw PW_Exception.validation(PW_Exception.LABEL_VALIDATION, 'The hours need a fix');
        }
    }

    private static PW_TimeEntryViewDto viewOf(PW_Time_Entry__c line, PW_Placement__c placement) {
        PW_TimeEntryViewDto view = new PW_TimeEntryViewDto();
        view.recordId = line.Id;
        view.source = SOURCE;
        view.contactId = line.PW_Contact__c;
        view.contactName = placement.PW_Contact__r?.Name;
        view.workDate = line.PW_Date__c;
        view.hours = line.PW_Hours__c;
        view.description = line.PW_Description__c;
        view.programName = placement.PW_Role__r?.PW_Program__r?.Name;
        view.status = line.PW_Status__c;
        return view;
    }
}
