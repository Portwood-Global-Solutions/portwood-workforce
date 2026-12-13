/**
 * Checks the shape of an Hours roster request before anything is read (HRS-001): required
 * answers, lengths, formats, and list sizes. Touches no data.
 */
public inherited sharing class PW_HoursRosterChecks {
    private static final Integer NOTE_MAX = 2000;
    private static final Pattern EMAIL_FORMAT = Pattern.compile('[^@\\s]+@[^@\\s]+\\.[^@\\s]+');

    /**
     * Checks a walk-in: a shift, a first and last name, and lengths and email format.
     * @param request the walk-in's details
     * @throws PW_Exception.ValidationException when an answer needs a fix
     */
    public static void checkWalkIn(PW_WalkInRequestDto request) {
        if (request?.shiftId == null) {
            throw PW_HoursRosterRules.invalid('A walk-in needs a shift');
        }
        requireText(request.firstName, 40);
        requireText(request.lastName, 80);
        checkLength(request.email, 80);
        checkLength(request.phone, 40);
        checkLength(request.emergencyContactName, 120);
        checkLength(request.emergencyContactPhone, 40);
        String email = PW_HoursRosterRules.blankToNull(request.email);
        if (email != null && !EMAIL_FORMAT.matcher(email).matches()) {
            throw PW_HoursRosterRules.invalid('The email address is not valid');
        }
    }

    /**
     * Checks a close-out: a shift, at most 200 per list, a short note, and each person either came
     * or is a no-show.
     * @param request the Close out wizard's answers
     * @throws PW_Exception when an answer needs a fix or a list is too long
     */
    public static void checkCloseOut(PW_CloseOutRequestDto request) {
        if (request?.shiftId == null) {
            throw PW_HoursRosterRules.invalid('A close-out needs a shift');
        }
        List<Id> attended = orEmpty(request.attendedAssignmentIds);
        List<Id> missed = orEmpty(request.noShowAssignmentIds);
        List<PW_EarlyLeaveDto> early = orEmpty(request.leftEarly);
        if (Math.max(attended.size(), Math.max(missed.size(), early.size())) > PW_HoursRosterRules.MAX_ITEMS) {
            throw new PW_Exception('A close-out takes at most 200 people per list')
                .withLabelKey(PW_HoursRosterRules.LABEL_TOO_MANY);
        }
        checkLength(request.thankYouNote, NOTE_MAX);
        Set<Id> came = new Set<Id>(attended);
        came.addAll(leaveIds(early));
        Set<Id> overlap = new Set<Id>(missed);
        overlap.retainAll(came);
        if (came.contains(null) || missed.contains(null) || !overlap.isEmpty()) {
            throw PW_HoursRosterRules.invalid('Each person either came or is a no-show');
        }
    }

    /**
     * A list, or an empty one for null.
     * @param values the list
     * @return the list, never null
     */
    public static List<Id> orEmpty(List<Id> values) {
        return values == null ? new List<Id>() : values;
    }

    /**
     * A list, or an empty one for null.
     * @param values the list
     * @return the list, never null
     */
    public static List<PW_EarlyLeaveDto> orEmpty(List<PW_EarlyLeaveDto> values) {
        return values == null ? new List<PW_EarlyLeaveDto>() : values;
    }

    private static Set<Id> leaveIds(List<PW_EarlyLeaveDto> early) {
        Set<Id> ids = new Set<Id>();
        for (PW_EarlyLeaveDto leave : early) {
            if (leave?.assignmentId == null || leave.leftAt == null) {
                throw PW_HoursRosterRules.invalid('Each early leave needs an assignment and a time');
            }
            ids.add(leave.assignmentId);
        }
        return ids;
    }

    private static void requireText(String value, Integer maxLength) {
        if (String.isBlank(value)) {
            throw PW_HoursRosterRules.invalid('A required answer is blank');
        }
        checkLength(value, maxLength);
    }

    private static void checkLength(String value, Integer maxLength) {
        if (value != null && value.trim().length() > maxLength) {
            throw PW_HoursRosterRules.invalid('An answer is too long');
        }
    }
}
