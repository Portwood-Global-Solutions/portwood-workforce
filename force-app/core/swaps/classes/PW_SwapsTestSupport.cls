/**
 * Shared setup for the swap service tests: records come from PW_TestDataFactory, and Eligibility
 * and Messaging are swapped for a double so each rule is tested alone.
 */
@IsTest
public class PW_SwapsTestSupport {
    /** The double every test shares. */
    public static Doubles doubles = new Doubles();

    /**
     * The running user, for System.runAs.
     * @return the user
     */
    public static User runner() {
        return new User(Id = UserInfo.getUserId());
    }

    /**
     * The service, with the doubles in place, a 12-hour cutoff, and approval by a coordinator.
     * @return the service
     */
    public static PW_ISwapsSwapsService service() {
        PW_ServiceRegistry.setOverride('PW_EligibilityChecksService', doubles);
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', doubles);
        PW_SwapRules.cutoffHoursOverride = 12;
        PW_SwapRules.autoApproveOverride = PW_SwapRules.autoApproveOverride ?? false;
        return PW_SwapsServices.swaps();
    }

    /**
     * A magic-link identity for a person.
     * @param person the person
     * @return the identity
     */
    public static PW_Identity me(Contact person) {
        return new PW_Identity(person.Id, PW_Identity.MODE_MAGIC_LINK, null);
    }

    /**
     * Saves a three-hour shift.
     * @param startsAt when it starts
     * @return the shift
     */
    public static PW_Shift__c shift(Datetime startsAt) {
        return PW_TestDataFactoryScheduling.shift().withStart(startsAt).withEnd(startsAt.addHours(3)).insertOne();
    }

    /**
     * Saves people named Person 0, Person 1, and so on.
     * @param count how many
     * @return the people
     */
    public static List<Contact> people(Integer count) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < count; i++) {
            rows.add(new Map<SObjectField, Object>{ Contact.LastName => 'Person ' + i });
        }
        return PW_TestDataFactory.createContacts(rows);
    }

    /**
     * Books one person.
     * @param shiftId the shift
     * @param person the person
     * @param status the booking status
     * @return the booking
     */
    public static PW_Assignment__c book(Id shiftId, Contact person, String status) {
        return book(shiftId, new List<Contact>{ person }, status)[0];
    }

    /**
     * Books people on a shift as volunteers.
     * @param shiftId the shift
     * @param contacts the people
     * @param status the booking status
     * @return the bookings
     */
    public static List<PW_Assignment__c> book(Id shiftId, List<Contact> contacts, String status) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Contact person : contacts) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Assignment__c.PW_Shift__c => shiftId,
                    PW_Assignment__c.PW_Contact__c => person.Id,
                    PW_Assignment__c.PW_Status__c => status,
                    PW_Assignment__c.PW_Worker_Type__c => 'Volunteer'
                }
            );
        }
        return PW_TestDataFactoryScheduling.assignment().insertRows(rows);
    }

    /**
     * Saves one swap.
     * @param booking the offered booking
     * @param status the swap status
     * @param claimantId who claimed it, or null
     * @return the swap
     */
    public static PW_Shift_Swap__c swapOn(PW_Assignment__c booking, String status, Id claimantId) {
        return swapsOn(new List<PW_Assignment__c>{ booking }, status, new List<Id>{ claimantId })[0];
    }

    /**
     * Saves one swap per booking.
     * @param bookings the offered bookings
     * @param status the swap status
     * @param claimants who claimed each one, or nulls
     * @return the swaps
     */
    public static List<PW_Shift_Swap__c> swapsOn(List<PW_Assignment__c> bookings, String status, List<Id> claimants) {
        List<Map<SObjectField, Object>> rows = new List<Map<SObjectField, Object>>();
        for (Integer i = 0; i < bookings.size(); i++) {
            rows.add(
                new Map<SObjectField, Object>{
                    PW_Shift_Swap__c.PW_Offered_Booking__c => bookings[i].Id,
                    PW_Shift_Swap__c.PW_Status__c => status,
                    PW_Shift_Swap__c.PW_Claimant__c => claimants[i],
                    PW_Shift_Swap__c.PW_Offered_On__c => Datetime.now()
                }
            );
        }
        return PW_TestDataFactoryScheduling.shiftSwap().insertRows(rows);
    }

    /**
     * Reads a swap as saved.
     * @param swapId the swap
     * @return the swap
     */
    public static PW_Shift_Swap__c reread(Id swapId) {
        return [
            SELECT PW_Status__c, PW_Claimant__c, PW_Claimed_On__c, PW_Approved_By__c, PW_Note__c
            FROM PW_Shift_Swap__c
            WHERE Id = :swapId
            WITH SYSTEM_MODE
        ];
    }

    /**
     * Reads the bookings on a shift, oldest first.
     * @param shiftId the shift
     * @return the bookings
     */
    public static List<PW_Assignment__c> bookingsOn(Id shiftId) {
        return [
            SELECT PW_Contact__c, PW_Status__c, PW_Source__c, PW_Cancel_Reason__c, PW_Cancelled_On__c, PW_Worker_Type__c
            FROM PW_Assignment__c
            WHERE PW_Shift__c = :shiftId
            WITH SYSTEM_MODE
            ORDER BY CreatedDate, Id
        ];
    }

    /**
     * A well-formed Shift Swap Id that no record has.
     * @param n a number to make it unique
     * @return the Id
     */
    public static Id missingSwapId(Integer n) {
        String prefix = PW_Shift_Swap__c.SObjectType.getDescribe(SObjectDescribeOptions.DEFERRED).getKeyPrefix();
        return Id.valueOf(prefix + String.valueOf(n + 1).leftPad(12, '0'));
    }

    /**
     * A decision.
     * @param swapIds the swaps
     * @param outcome Approved or Declined
     * @param note the note, or null
     * @return the decision
     */
    public static PW_SwapDecisionDto decision(List<Id> swapIds, String outcome, String note) {
        PW_SwapDecisionDto dto = new PW_SwapDecisionDto();
        dto.swapIds = swapIds;
        dto.outcome = outcome;
        dto.note = note;
        return dto;
    }

    /**
     * Stands in for Eligibility and Messaging.
     */
    public class Doubles implements PW_IEligibilityChecksService, PW_IMessagingSendsService {
        /** The emails sent. */
        public final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();
        private final Map<Id, String> blockedShifts = new Map<Id, String>();
        private final Set<Id> blockedPeople = new Set<Id>();
        private Boolean failing = false;

        /**
         * Makes everyone not eligible for a shift.
         * @param shiftId the shift
         * @param code the reason code
         */
        public void blockShift(Id shiftId, String code) {
            blockedShifts.put(shiftId, code);
        }

        /**
         * Makes a person not eligible for any shift.
         * @param contactId the person
         */
        public void blockPerson(Id contactId) {
            blockedPeople.add(contactId);
        }

        /**
         * Makes sending fail.
         */
        public void failSends() {
            failing = true;
        }

        /**
         * Everyone is eligible for every shift unless blocked.
         * @param contactIds the people
         * @param shiftIds the shifts
         * @return one answer per person and shift
         */
        public List<PW_EligibilityResultDto> checkEligibility(List<Id> contactIds, List<Id> shiftIds) {
            List<PW_EligibilityResultDto> answers = new List<PW_EligibilityResultDto>();
            for (Id contactId : contactIds) {
                for (Id shiftId : shiftIds) {
                    answers.add(answer(contactId, shiftId));
                }
            }
            return answers;
        }

        private PW_EligibilityResultDto answer(Id contactId, Id shiftId) {
            String code = blockedPeople.contains(contactId) ? 'MissingWaiver' : blockedShifts.get(shiftId);
            PW_EligibilityResultDto result = new PW_EligibilityResultDto();
            result.contactId = contactId;
            result.shiftId = shiftId;
            result.eligible = code == null;
            result.reasons = new List<PW_EligibilityReasonDto>();
            if (code != null) {
                PW_EligibilityReasonDto reason = new PW_EligibilityReasonDto();
                reason.code = code;
                reason.blocking = true;
                result.reasons.add(reason);
            }
            return result;
        }

        /**
         * Not used.
         * @param contactIds not used
         * @param roleIds not used
         * @return null
         */
        public List<PW_EligibilityResultDto> checkRoleClearance(List<Id> contactIds, List<Id> roleIds) {
            return null;
        }

        /**
         * Not used.
         * @param identity not used
         * @param shiftIds not used
         * @return null
         */
        public List<PW_EligibilityResultDto> checkMyEligibility(PW_Identity identity, List<Id> shiftIds) {
            return null;
        }

        /**
         * Records the emails, or fails when asked to.
         * @param sends the emails
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            if (failing) {
                throw new PW_Exception('Messaging is down');
            }
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
        }

        /**
         * Not used.
         * @param asOf not used
         * @return null
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return null;
        }
    }
}
