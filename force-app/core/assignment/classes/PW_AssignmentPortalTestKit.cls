/**
 * Shared setup for the portal Assignment tests: the service with its doubles, a user with no object
 * access (as the site guest user has), a signed-in identity, and records from the factory.
 */
@IsTest
public class PW_AssignmentPortalTestKit {
    /** The double every portal Assignment test uses for Eligibility, Messaging, and Waitlist. */
    public static Fake fake = new Fake();

    /**
     * The portal service with Eligibility, Messaging, and Waitlist swapped for the double.
     * @return the service
     */
    public static PW_IAssignmentPortalService service() {
        PW_ServiceRegistry.setOverride('PW_EligibilityChecksService', fake);
        PW_AssignmentPortalSystem.checks = fake;
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', fake);
        PW_ServiceRegistry.setOverride('PW_WaitlistCoreService', fake);
        return PW_AssignmentServices.portal();
    }

    /**
     * The running admin.
     * @return the user
     */
    public static User admin() {
        return new User(Id = UserInfo.getUserId());
    }

    /**
     * A user with no object access, like the site guest user.
     * @return the user
     */
    public static User guestLike() {
        return PW_TestDataFactory.createUser('Minimum Access - Salesforce', new List<String>());
    }

    /**
     * A magic link identity for one person.
     * @param contactId the person
     * @return the identity
     */
    public static PW_Identity signedIn(Id contactId) {
        return new PW_Identity(contactId, PW_Identity.MODE_MAGIC_LINK, null);
    }

    /**
     * An open shift some days ahead, three hours long.
     * @param capacity the people needed
     * @param daysAhead how many days from now it starts
     * @return the shift
     */
    public static PW_Shift__c openShift(Integer capacity, Integer daysAhead) {
        Datetime startsAt = Datetime.now().addDays(daysAhead);
        return PW_TestDataFactoryScheduling.shift()
            .withCapacity(capacity)
            .withStart(startsAt)
            .withEnd(startsAt.addHours(3))
            .insertOne();
    }

    /**
     * A person.
     * @param lastName the last name
     * @return the Contact
     */
    public static Contact person(String lastName) {
        return PW_TestDataFactory.contact().put('LastName', lastName).insertOne();
    }

    /**
     * A Confirmed booking.
     * @param shiftId the shift
     * @param contactId the person
     */
    public static void bookOn(Id shiftId, Id contactId) {
        PW_TestDataFactoryScheduling.assignment()
            .withShift(shiftId)
            .withContact(contactId)
            .withStatus('Confirmed')
            .insertOne();
    }

    /**
     * Stands in for Eligibility, Messaging, and Waitlist: everyone may go unless blocked; emails
     * and waitlist fills are kept.
     */
    public class Fake implements PW_IEligibilityChecksService, PW_IMessagingSendsService, PW_IWaitlistCoreService, PW_AssignmentPortalSystem.Checks {
        public final Map<Id, String> blocked = new Map<Id, String>();
        public final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();
        public final List<Id> promoted = new List<Id>();
        public Integer promoteCalls = 0;

        /**
         * Keeps the shifts to fill.
         * @param shiftIds the shifts
         * @return no promotions
         */
        public List<PW_PromotionResultDto> promoteNext(List<Id> shiftIds) {
            promoted.addAll(shiftIds);
            promoteCalls++;
            return new List<PW_PromotionResultDto>();
        }

        /**
         * Not used.
         * @param shiftId not used
         * @return null
         */
        public List<PW_WaitlistEntryDto> listWaitlist(Id shiftId) {
            return null;
        }

        /**
         * Not used.
         * @param assignmentIds not used
         * @return null
         */
        public List<PW_PromotionResultDto> promoteManually(List<Id> assignmentIds) {
            return null;
        }

        /**
         * Not used.
         * @param shiftId not used
         * @param orderedAssignmentIds not used
         * @return null
         */
        public List<PW_WaitlistEntryDto> reorderWaitlist(Id shiftId, List<Id> orderedAssignmentIds) {
            return null;
        }

        /**
         * Not used.
         * @param identity not used
         * @param shiftId not used
         * @return null
         */
        public PW_MyWaitlistPlaceDto getMyWaitlistPlace(PW_Identity identity, Id shiftId) {
            return null;
        }

        /**
         * Answers each person on the first shift.
         * @param contactIds the people
         * @param shiftIds the shifts
         * @return each person's answer by Contact Id
         */
        public Map<Id, List<PW_EligibilityResultDto>> forContacts(Set<Id> contactIds, Set<Id> shiftIds) {
            Map<Id, List<PW_EligibilityResultDto>> answers = new Map<Id, List<PW_EligibilityResultDto>>();
            for (PW_EligibilityResultDto answer : checkEligibility(new List<Id>(contactIds), new List<Id>(shiftIds))) {
                answers.put(answer.contactId, new List<PW_EligibilityResultDto>{ answer });
            }
            return answers;
        }

        /**
         * Answers for each person on the first shift.
         * @param contactIds the people
         * @param shiftIds the shifts
         * @return one answer per person
         */
        public List<PW_EligibilityResultDto> checkEligibility(List<Id> contactIds, List<Id> shiftIds) {
            List<PW_EligibilityResultDto> answers = new List<PW_EligibilityResultDto>();
            for (Id who : contactIds) {
                PW_EligibilityReasonDto why = new PW_EligibilityReasonDto();
                why.code = blocked.get(who);
                why.blocking = true;
                PW_EligibilityResultDto answer = new PW_EligibilityResultDto();
                answer.contactId = who;
                answer.shiftId = shiftIds[0];
                answer.eligible = why.code == null;
                answer.reasons = answer.eligible
                    ? new List<PW_EligibilityReasonDto>()
                    : new List<PW_EligibilityReasonDto>{ why };
                answers.add(answer);
            }
            return answers;
        }

        /**
         * Keeps the emails.
         * @param sends the emails
         * @return no results
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            return new List<PW_RecordResultDto>();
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
         * Not used.
         * @param asOf not used
         * @return null
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return null;
        }
    }
}
