/**
 * One Hours.addWalkIn call on a shift that is on today (HRS-001): finds the person by email, else
 * by first name, last name, and phone, or makes a new Contact, then checks them in on their
 * booking on the shift or on a new Walk-In booking. Runs in user mode for staff;
 * PW_HoursRosterSystem runs it in system mode for a shift lead, after checking they lead the shift.
 */
public inherited sharing class PW_HoursRosterWalkIn {
    private AccessLevel mode = AccessLevel.USER_MODE;
    private static final String SOURCE_WALK_IN = 'Walk-In';

    private final PW_HoursRosterSelector selector;
    private final Id shiftId;

    /**
     * Starts a walk-in on a shift.
     * @param selector the roster reads
     * @param shiftId the Shift, already checked to be on today
     */
    public PW_HoursRosterWalkIn(PW_HoursRosterSelector selector, Id shiftId) {
        this.selector = selector;
        this.shiftId = shiftId;
    }

    /**
     * Adds the walk-in.
     * @param request the walk-in's details, already checked
     * @return the person, their assignment, and whether they still need to sign a waiver
     */
    public PW_WalkInResultDto add(PW_WalkInRequestDto request) {
        Contact match = findPerson(request);
        PW_WalkInResultDto result = new PW_WalkInResultDto();
        result.matchedExisting = match != null;
        if (match == null) {
            result.contactId = newPerson(request);
            result.waiverNeeded = true;
            result.assignmentId = newBooking(result.contactId);
            return result;
        }
        result.contactId = match.Id;
        result.waiverNeeded = !selector.hasCurrentWaiver(match.Id);
        List<PW_Assignment__c> booked = selector.selectOnShiftFor(shiftId, match.Id);
        result.assignmentId = booked.isEmpty() ? newBooking(match.Id) : checkInBooking(booked[0]);
        return result;
    }

    private Contact findPerson(PW_WalkInRequestDto request) {
        String email = PW_HoursRosterRules.blankToNull(request.email);
        String phone = PW_HoursRosterRules.blankToNull(request.phone);
        Contact match = email == null ? null : selector.selectContactByEmail(email);
        if (match == null && phone != null) {
            match = selector.selectContactByNameAndPhone(request.firstName.trim(), request.lastName.trim(), phone);
        }
        return match;
    }

    private Id newPerson(PW_WalkInRequestDto request) {
        Contact person = new Contact(
            FirstName = request.firstName.trim(),
            LastName = request.lastName.trim(),
            Email = PW_HoursRosterRules.blankToNull(request.email),
            Phone = PW_HoursRosterRules.blankToNull(request.phone),
            PW_Emergency_Contact_Name__c = PW_HoursRosterRules.blankToNull(request.emergencyContactName),
            PW_Emergency_Contact_Phone__c = PW_HoursRosterRules.blankToNull(request.emergencyContactPhone)
        );
        PW_HoursRosterRules.insertAll(new List<SObject>{ person }, mode);
        return person.Id;
    }

    private Id newBooking(Id contactId) {
        PW_Assignment__c booking = new PW_Assignment__c(
            PW_Shift__c = shiftId,
            PW_Contact__c = contactId,
            PW_Status__c = PW_HoursRosterRules.STATUS_CHECKED_IN,
            PW_Source__c = SOURCE_WALK_IN,
            PW_Check_In_Time__c = Datetime.now()
        );
        PW_HoursRosterRules.insertAll(new List<SObject>{ booking }, mode);
        return booking.Id;
    }

    private Id checkInBooking(PW_Assignment__c booking) {
        if (
            booking.PW_Status__c != PW_HoursRosterRules.STATUS_CHECKED_IN &&
            booking.PW_Status__c != PW_HoursRosterRules.STATUS_COMPLETED
        ) {
            PW_HoursRosterRules.updateAll(
                new List<SObject>{
                    new PW_Assignment__c(
                        Id = booking.Id,
                        PW_Status__c = PW_HoursRosterRules.STATUS_CHECKED_IN,
                        PW_Check_In_Time__c = Datetime.now()
                    )
                },
                mode
            );
        }
        return booking.Id;
    }

    /**
     * Saves with the given access level instead of user mode.
     * @param level SYSTEM_MODE only from PW_HoursRosterSystem, after its lead and scope checks
     * @return this, to chain
     */
    public PW_HoursRosterWalkIn inMode(AccessLevel level) {
        mode = level;
        return this;
    }
}
