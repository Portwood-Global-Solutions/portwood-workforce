/**
 * Test doubles for the Recognition Awards tests (REC-001): Hours totals, sends, and document
 * providers.
 */
@IsTest(testFor='ApexClass:PW_RecognitionAwardsService')
public class PW_RecognitionAwardsDoubles {
    /**
     * Puts a sender in place of the Messaging Sends service.
     * @return the sender, to read what was sent
     */
    public static Sender installSender() {
        Sender sender = new Sender();
        PW_ServiceRegistry.setOverride('PW_MessagingSendsService', sender);
        return sender;
    }

    /**
     * Puts hours totals in place of the Hours Entry service.
     * @param hours the totals to answer
     */
    public static void installHours(Hours hours) {
        PW_ServiceRegistry.setOverride('PW_HoursEntryService', hours);
    }

    /** Answers Hours.getHoursTotals from fixed totals; nothing else is used. */
    public class Hours implements PW_IHoursEntryService {
        private final Map<Id, PW_HoursTotalsDto> byContact = new Map<Id, PW_HoursTotalsDto>();

        /**
         * Sets the same totals for these people.
         * @param contactIds the people
         * @param hours lifetime hours
         * @param shifts shifts completed
         * @return this double
         */
        public Hours totals(List<Id> contactIds, Decimal hours, Integer shifts) {
            for (Id contactId : contactIds) {
                PW_HoursTotalsDto total = new PW_HoursTotalsDto();
                total.contactId = contactId;
                total.lifetimeHours = hours;
                total.shiftsCompleted = shifts;
                byContact.put(contactId, total);
            }
            return this;
        }

        /**
         * The totals for the people asked who have any.
         * @param contactIds the people
         * @return their totals
         */
        public List<PW_HoursTotalsDto> getHoursTotals(List<Id> contactIds) {
            List<PW_HoursTotalsDto> answer = new List<PW_HoursTotalsDto>();
            for (Id contactId : contactIds) {
                if (byContact.containsKey(contactId)) {
                    answer.add(byContact.get(contactId));
                }
            }
            return answer;
        }

        /**
         * Not used.
         * @param request unused
         * @return nothing
         */
        public List<PW_TimeEntryViewDto> logHours(PW_LogHoursRequestDto request) {
            return new List<PW_TimeEntryViewDto>();
        }

        /**
         * Not used.
         * @param identity unused
         * @param entry unused
         * @return nothing
         */
        public PW_TimeEntryViewDto submitTimeEntry(PW_Identity identity, PW_TimeEntryInputDto entry) {
            return null;
        }

        /**
         * Not used.
         * @param identity unused
         * @param range unused
         * @return nothing
         */
        public List<PW_TimeEntryViewDto> listMyHours(PW_Identity identity, PW_DateRangeDto range) {
            return new List<PW_TimeEntryViewDto>();
        }

        /**
         * Not used.
         * @param identity unused
         * @return nothing
         */
        public PW_HoursTotalsDto getMyHoursTotals(PW_Identity identity) {
            return null;
        }

        /**
         * Not used.
         * @param contactIds unused
         * @return zero
         */
        public Integer recalculateTotals(List<Id> contactIds) {
            return 0;
        }
    }

    /** Records sends and answers success for each. */
    public class Sender implements PW_IMessagingSendsService {
        /** Every send, in order. */
        public final List<PW_TemplatedSendDto> sent = new List<PW_TemplatedSendDto>();

        /**
         * Records the sends.
         * @param sends the sends
         * @return one success each
         */
        public List<PW_RecordResultDto> sendTemplated(List<PW_TemplatedSendDto> sends) {
            sent.addAll(sends);
            List<PW_RecordResultDto> results = new List<PW_RecordResultDto>();
            for (PW_TemplatedSendDto send : sends) {
                PW_RecordResultDto result = new PW_RecordResultDto();
                result.recordId = send.contactId;
                result.success = true;
                results.add(result);
            }
            return results;
        }

        /**
         * Releases nothing.
         * @param asOf unused
         * @return zero
         */
        public Integer releaseHeldSends(Datetime asOf) {
            return 0;
        }
    }

    /** A document provider that turns any certificate into a tiny PDF. */
    public class PdfProvider implements Callable {
        /**
         * Answers renderPdf with a small Blob.
         * @param action the action
         * @param args the arguments
         * @return the PDF, or null for any other action
         */
        public Object call(String action, Map<String, Object> args) {
            return action == 'renderPdf' ? Blob.valueOf('%PDF-1.4 ' + args.get('recordId')) : null;
        }
    }

    /** A document provider that makes nothing. */
    public class EmptyProvider implements Callable {
        /**
         * Answers nothing.
         * @param action the action
         * @param args the arguments
         * @return null
         */
        public Object call(String action, Map<String, Object> args) {
            return null;
        }
    }
}
